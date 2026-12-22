//go:build windows

package main

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"sync"
	"time"

	"github.com/kirvin0/Apex-Universe/tools/windows-update/internal/delta"
)

const block = 4 << 20

type span struct{ At, Size int64 }
type plan struct {
	local   []delta.Run
	remote  []span
	patch   bool
	network int64
}

// Merge small gaps left by content-defined boundaries. Don't pay a full RTT
// for two nearby runs or redownload a large unchanged stretch.
func splitPlan(p *delta.Plan, r release) plan {
	var result plan
	result.patch = p.MatchesBase && r.PatchSize > 0 && r.PatchSize < p.Missing
	var ranges []span
	for _, run := range p.Runs {
		if run.From >= 0 {
			result.local = append(result.local, run)
			continue
		}
		if n := len(ranges); n > 0 && !result.patch {
			prev := &ranges[n-1]
			if run.To-prev.At-prev.Size <= 16<<10 {
				prev.Size = run.To + run.Size - prev.At
				continue
			}
		}
		ranges = append(ranges, span{run.To, run.Size})
	}
	if result.patch {
		ranges = []span{{0, r.PatchSize}}
	}
	for _, piece := range ranges {
		result.network += piece.Size
		for piece.Size > 0 {
			n := min(piece.Size, int64(block))
			result.remote = append(result.remote, span{piece.At, n})
			piece.At += n
			piece.Size -= n
		}
	}
	return result
}
func (c channel) piece(ctx context.Context, url string, s span, total int64, src *source) ([]byte, error) {
	for i := 0; i < 4; i++ {
		if i > 0 {
			select {
			case <-ctx.Done():
				return nil, ctx.Err()
			case <-time.After(time.Duration(i*i) * 250 * time.Millisecond):
			}
		}
		attempt, cancel := context.WithTimeout(ctx, 90*time.Second)
		data, err := src.read(attempt, c, url, s.At, s.Size, total, s.Size, "")
		cancel()
		if err != offline {
			return data, err
		}
	}
	return nil, offline
}
func key(s span) string { return fmt.Sprintf("%d-%d", s.At, s.Size) }

// Persist just completed extents. A stopped process or a power cut can only
// leave an unverified staging file. Resume rehashes each saved extent.
func (a *app) download(ctx context.Context, dst *os.File, p plan, r release) error {
	path := dst.Name() + ".resume"
	saved := map[string]string{}
	if st, e := os.Stat(path); e == nil && st.Size() <= 12<<20 {
		raw, _ := os.ReadFile(path)
		_ = json.Unmarshal(raw, &saved)
	}
	verified := make(map[string]string)
	var left []span
	var done int64
	if len(saved) > 0 {
		a.emit("resuming", 0, p.network)
		buf := make([]byte, block)
		for _, s := range p.remote {
			if ctx.Err() != nil {
				return ctx.Err()
			}
			k := key(s)
			if hash := saved[k]; hash != "" {
				if _, err := dst.ReadAt(buf[:s.Size], s.At); err == nil && sum(buf[:s.Size]) == hash {
					verified[k] = hash
					done += s.Size
					continue
				}
			}
			left = append(left, s)
		}
	} else {
		left = p.remote
	}
	a.emit("downloading", done, p.network)
	url, total, digest := r.url("exe"), r.Size, r.SHA
	if p.patch {
		url, total, digest = r.url("delta"), r.PatchSize, r.Patch
	}
	src := new(source)
	if len(left) > 0 && !a.originOnly {
		src = a.channel.source(ctx, url, digest, total)
	}
	a.usedEdge = src.edge != ""
	group, stop := context.WithCancel(ctx)
	defer stop()
	var workers sync.WaitGroup
	var guard sync.Mutex
	var first error
	var last time.Time
	next := 0
	checkpoint := func() { raw, _ := json.Marshal(verified); _ = atomicWrite(path, raw) }
	for i := 0; i < min(6, len(left)); i++ {
		workers.Add(1)
		go func() {
			defer workers.Done()
			for {
				guard.Lock()
				if next >= len(left) || group.Err() != nil {
					guard.Unlock()
					return
				}
				s := left[next]
				next++
				guard.Unlock()
				data, err := a.channel.piece(group, url, s, total, src)
				if err == nil {
					_, err = dst.WriteAt(data, s.At)
				}
				hash := sum(data)
				guard.Lock()
				if err != nil {
					if first == nil {
						first = err
						stop()
					}
					guard.Unlock()
					return
				}
				verified[key(s)] = hash
				done += s.Size
				if time.Since(last) > 350*time.Millisecond || done == p.network {
					checkpoint()
					a.emit("downloading", done, p.network)
					last = time.Now()
				}
				guard.Unlock()
			}
		}()
	}
	workers.Wait()
	checkpoint()
	if first != nil {
		return first
	}
	if ctx.Err() != nil {
		return ctx.Err()
	}
	return dst.Sync()
}
func copyLocal(ctx context.Context, game string, out *os.File, runs []delta.Run) error {
	if len(runs) == 0 {
		return nil
	}
	local, err := os.Open(game)
	if err != nil {
		return err
	}
	defer local.Close()
	buf := make([]byte, 512<<10)
	for _, run := range runs {
		if ctx.Err() != nil {
			return ctx.Err()
		}
		n, err := io.CopyBuffer(io.NewOffsetWriter(out, run.To), io.NewSectionReader(local, run.From, run.Size), buf)
		if err != nil {
			return err
		}
		if n != run.Size {
			return changed
		}
	}
	return nil
}
func stageFile(path string, size int64) (*os.File, error) {
	if st, e := os.Lstat(path); e == nil && (!st.Mode().IsRegular() || linked(path)) {
		return nil, invalid
	}
	f, err := os.OpenFile(path, os.O_CREATE|os.O_RDWR, 0600)
	if err != nil {
		return nil, err
	}
	if err = f.Truncate(size); err != nil {
		f.Close()
		return nil, err
	}
	return f, nil
}
func (a *app) assemble(ctx context.Context, raw *delta.Plan, p plan, part string) error {
	a.usedEdge = false
	err := a.assembleOnce(ctx, raw, p, part)
	if err == invalid && a.usedEdge && ctx.Err() == nil {
		a.originOnly = true
		defer func() { a.originOnly = false }()
		return a.assembleOnce(ctx, raw, p, part)
	}
	return err
}
func (a *app) assembleOnce(ctx context.Context, raw *delta.Plan, p plan, part string) error {
	r := a.rel
	out, err := stageFile(part, r.Size)
	if err != nil {
		return err
	}
	defer out.Close()
	if len(p.local) > 0 {
		a.emit("building", 0, p.network)
		if err = copyLocal(ctx, a.game, out, p.local); err != nil {
			return err
		}
	}
	if p.patch {
		path := part + ".patch"
		file, err := stageFile(path, r.PatchSize)
		if err != nil {
			return err
		}
		defer file.Close()
		if err = a.download(ctx, file, p, r); err != nil {
			return err
		}
		h, err := fileHash(path)
		if err != nil {
			return err
		}
		if h != r.Patch {
			os.Remove(path + ".resume")
			return invalid
		}
		a.emit("building", p.network, p.network)
		if err = raw.Apply(file, out); err != nil {
			return invalid
		}
	} else if p.network > 0 {
		if err = a.download(ctx, out, p, r); err != nil {
			return err
		}
	}
	if err = out.Sync(); err != nil {
		return err
	}
	if err = out.Close(); err != nil {
		return err
	}
	a.emit("verifying", p.network, p.network)
	h, err := fileHash(part)
	if err != nil {
		return err
	}
	if h != r.SHA {
		os.Remove(part + ".resume")
		os.Remove(part + ".patch.resume")
		os.Remove(filepath.Join(a.cache, "local.blocks"))
		return invalid
	}
	return ctx.Err()
}
