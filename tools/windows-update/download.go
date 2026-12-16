package main

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"io"
	"os"
	"sync"
	"time"

	"github.com/kirvin0/Apex-Universe/tools/windows-update/internal/delta"
)

// Never accept a whole asset in response to a range request. In particular,
// a CDN or proxy ignoring Range must not turn a small patch into a full download.
func (f feed) piece(ctx context.Context, url string, run delta.Run, total int64, dst *os.File) (string, error) {
	for attempt := 0; ; attempt++ {
		location, err := f.readRange(ctx, url, run, total, dst)
		if err != errNetwork || attempt >= 2 {
			return location, err
		}
		select {
		case <-ctx.Done():
			return "", ctx.Err()
		case <-time.After(time.Duration(attempt+1) * 500 * time.Millisecond):
		}
	}
}

func (f feed) readRange(ctx context.Context, url string, run delta.Run, total int64, dst *os.File) (string, error) {
	ctx, cancel := context.WithTimeout(ctx, 2*time.Minute)
	defer cancel()
	bounds := fmt.Sprintf("%d-%d", run.To, run.To+run.Size-1)
	r, err := f.get(ctx, url, "bytes="+bounds)
	if err != nil {
		return "", err
	}
	defer r.Body.Close()
	if r.Header.Get("Content-Range") != fmt.Sprintf("bytes %s/%d", bounds, total) ||
		(r.ContentLength >= 0 && r.ContentLength != run.Size) {
		return "", errIntegrity
	}
	data, err := io.ReadAll(io.LimitReader(r.Body, run.Size+1))
	if err != nil {
		return "", errNetwork
	}
	if int64(len(data)) != run.Size {
		return "", errIntegrity
	}
	if _, err = dst.WriteAt(data, run.To); err != nil {
		return "", err
	}
	// Reuse GitHub's temporary redirect only inside this download. Never log
	// or persist the signed URL or accept a URL from the index.
	if r.Request != nil && allowedRedirect(r.Request, nil) == nil {
		url = r.Request.URL.String()
	}
	return url, nil
}

func (s *session) assemble(ctx context.Context, dst *os.File) error {
	ctx, cancel := context.WithTimeout(ctx, 45*time.Minute)
	defer cancel()
	local, err := os.Open(s.game)
	if err != nil {
		return err
	}
	defer local.Close()
	if err = dst.Truncate(s.offered.Size); err != nil {
		return err
	}
	var remote []delta.Run
	buf := make([]byte, 256<<10)
	for _, run := range s.plan.Runs {
		if ctx.Err() != nil {
			return ctx.Err()
		}
		if run.From >= 0 {
			src := io.NewSectionReader(local, run.From, run.Size)
			n, err := io.CopyBuffer(io.NewOffsetWriter(dst, run.To), src, buf)
			if err != nil {
				return err
			}
			if n != run.Size {
				return errIntegrity
			}
			continue
		}
		for run.Size > 0 {
			n := min(run.Size, 2<<20)
			remote = append(remote, delta.Run{To: run.To, From: -1, Size: n})
			run.To += n
			run.Size -= n
		}
	}
	if len(remote) > 0 {
		s.publish("downloading", 0)
		if s.usePatch() {
			err = s.fetchPatch(ctx, dst)
		} else {
			err = s.fetchPieces(ctx, dst, remote)
		}
		if err != nil {
			return err
		}
	}
	return dst.Sync()
}

func (s *session) fetchPieces(ctx context.Context, dst *os.File, runs []delta.Run) error {
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	total := s.offered.Size
	url, err := s.feed.piece(ctx, assetURL, runs[0], total, dst)
	if err != nil {
		return err
	}
	done := runs[0].Size
	percent := int(done * 100 / s.plan.Missing)
	s.publish("downloading", percent)
	queue := make(chan delta.Run)
	var wg sync.WaitGroup
	var mu sync.Mutex
	var firstErr error
	for i := 0; i < min(4, len(runs)-1); i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for run := range queue {
				if ctx.Err() != nil {
					return
				}
				_, err := s.feed.piece(ctx, url, run, total, dst)
				mu.Lock()
				if err != nil {
					if firstErr == nil {
						firstErr = err
						cancel()
					}
					mu.Unlock()
					return
				}
				done += run.Size
				if next := int(done * 100 / s.plan.Missing); next > percent {
					percent = next
					s.publish("downloading", percent)
				}
				mu.Unlock()
			}
		}()
	}
send:
	for _, run := range runs[1:] {
		select {
		case queue <- run:
		case <-ctx.Done():
			break send
		}
	}
	close(queue)
	wg.Wait()
	if firstErr != nil {
		return firstErr
	}
	return ctx.Err()
}

func (s *session) usePatch() bool {
	return s.plan.MatchesBase && s.offered.PatchSize > 0 && s.offered.PatchSize < s.plan.Missing
}

func (s *session) downloadSize() int64 {
	if s.usePatch() {
		return s.offered.PatchSize
	}
	return s.plan.Missing
}

type countWriter struct {
	n       int64
	advance func(int64)
}

func (c *countWriter) Write(b []byte) (int, error) {
	c.n += int64(len(b))
	c.advance(c.n)
	return len(b), nil
}

func (s *session) fetchPatch(ctx context.Context, dst *os.File) error {
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	idle := time.AfterFunc(90*time.Second, cancel)
	defer idle.Stop()
	r, err := s.feed.get(ctx, channel+patchName, "")
	if err != nil {
		return err
	}
	defer r.Body.Close()
	size := s.offered.PatchSize
	if r.ContentLength >= 0 && r.ContentLength != size {
		return errIntegrity
	}
	hash := sha256.New()
	percent := 0
	progress := &countWriter{advance: func(n int64) {
		idle.Reset(90 * time.Second)
		if next := int(n * 100 / size); next > percent && next <= 100 {
			percent = next
			s.publish("downloading", percent)
		}
	}}
	src := io.TeeReader(io.LimitReader(r.Body, size+1), io.MultiWriter(hash, progress))
	if err = s.plan.Apply(src, dst); err != nil {
		if ctx.Err() != nil {
			return errNetwork
		}
		return errIntegrity
	}
	if progress.n != size || hex.EncodeToString(hash.Sum(nil)) != s.offered.PatchDigest {
		return errIntegrity
	}
	return nil
}
