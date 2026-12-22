//go:build windows

package main

import (
	"context"
	"encoding/json"
	"net/http"
	"net/url"
	"regexp"
	"strings"
	"sync/atomic"
	"time"
)

// The signed release and installer channels remain authoritative. An optional
// short-lived directory can only route one exact, already verified digest.
type edgeFile struct {
	SHA  string
	Size int64
	URL  string
}
type directory struct {
	Expires int64
	Files   map[string]edgeFile
}

var r2Host = regexp.MustCompile("^[0-9a-f]{32}[.]r2[.]cloudflarestorage[.]com$")

func (d directory) selectURL(path, digest string, size int64, now time.Time) string {
	f, ok := d.Files[path]
	if !ok || pathSuffix(path) == "" || d.Expires <= now.Unix()+60 || d.Expires > now.Unix()+86400 ||
		f.SHA != digest || f.Size != size || !hashRE.MatchString(digest) {
		return ""
	}
	u, err := url.Parse(f.URL)
	if err != nil || u.Scheme != "https" || u.User != nil || !r2Host.MatchString(u.Host) ||
		u.EscapedPath() != "/moterrain-releases/windows/"+digest+"/"+pathSuffix(path) ||
		u.Fragment != "" || u.Query().Get("X-Amz-Signature") == "" {
		return ""
	}
	return f.URL
}

// Public release assets are an optional second origin. Resolve one existing
// asset, without GitHub API calls, credentials, or arbitrary HTTP redirects.
func (c channel) releaseAsset(ctx context.Context, path string) string {
	name := pathSuffix(path)
	if name != "APEXGrandPrix.exe" && name != "APEXGrandPrix.delta" {
		return ""
	}
	const base = "https://github.com/kirvin0/Apex-Universe/releases/download/windows-main/"
	req, err := http.NewRequestWithContext(ctx, "GET", base+name, nil)
	if err != nil {
		return ""
	}
	req.Header.Set("Range", "bytes=0-0")
	resp, err := c.client.Do(req)
	if err != nil {
		return ""
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusFound {
		return ""
	}
	u, err := resp.Location()
	if err != nil || u.Scheme != "https" || u.User != nil || u.Host != "release-assets.githubusercontent.com" ||
		!strings.HasPrefix(u.EscapedPath(), "/github-production-release-asset/1448170913/") {
		return ""
	}
	return u.String()
}
func pathSuffix(path string) string {
	if path == "/APEX-Launcher.exe" {
		return "APEX-Launcher.exe"
	}
	for _, ext := range []string{"exe", "blocks", "delta"} {
		suffix := "/APEXGrandPrix." + ext
		if len(path) > len(suffix) && path[len(path)-len(suffix):] == suffix {
			return suffix[1:]
		}
	}
	return ""
}

// One lookup per transfer, never per block, and never during a version check.
// One bad range, expired URL or timeout switches the whole batch to origin.
type source struct {
	edge   string
	failed atomic.Bool
}

func (c channel) source(ctx context.Context, path, digest string, size int64) *source {
	s := new(source)
	if c.base != site {
		return s
	}
	probe, cancel := context.WithTimeout(ctx, 2*time.Second)
	defer cancel()
	b, err := c.read(probe, "/windows/r2.json", 0, 0, 0, 16384)
	var d directory
	if err == nil && json.Unmarshal(b, &d) == nil {
		s.edge = d.selectURL(path, digest, size, time.Now())
	}
	if s.edge == "" && size >= 1<<20 && ctx.Err() == nil {
		gh, stop := context.WithTimeout(ctx, 2500*time.Millisecond)
		defer stop()
		s.edge = c.releaseAsset(gh, path)
	}
	return s
}
func (s *source) read(ctx context.Context, c channel, path string, offset, length, total, limit int64, wholeSHA string) ([]byte, error) {
	if s.edge != "" && !s.failed.Load() {
		attempt, cancel := context.WithTimeout(ctx, 18*time.Second)
		b, err := c.fetchURL(attempt, s.edge, offset, length, total, limit)
		cancel()
		if err == nil && (wholeSHA == "" || sum(b) == wholeSHA) {
			return b, nil
		}
		s.failed.Store(true)
	}
	if ctx.Err() != nil {
		return nil, ctx.Err()
	}
	return c.read(ctx, path, offset, length, total, limit)
}
