//go:build windows

// A Windows client of the public, signed APEX channel. No GitHub token, git or shell.
package main

import (
	"context"
	"crypto/ed25519"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"time"

	"github.com/kirvin0/Apex-Universe/tools/windows-update/internal/delivery"
	"github.com/kirvin0/Apex-Universe/tools/windows-update/internal/delta"
)

const gameName = "APEXGrandPrix.exe"
const publicKey = "LY6VkppHelaSWZb8T3zFemXq7U9tN82AEM5zQal6Vak="
const site = delivery.Origin

var (
	invalid   = errors.New("invalid")
	offline   = errors.New("offline")
	busy      = errors.New("busy")
	space     = errors.New("space")
	changed   = errors.New("changed")
	hashRE    = regexp.MustCompile("^[0-9a-f]{64}$")
	revRE     = regexp.MustCompile("^[0-9a-f]{40}$")
	versionRE = regexp.MustCompile("^[0-9]{1,5}[.][0-9]{1,5}[.][0-9]{1,5}$")
)

type release struct {
	Revision, Version, SHA, Index, Patch string
	Size, PatchSize, Issued              int64
}
type channel struct {
	base   string
	pub    ed25519.PublicKey
	client *http.Client
}

func production() channel {
	key, _ := base64.StdEncoding.DecodeString(publicKey)
	t := http.DefaultTransport.(*http.Transport).Clone()
	t.MaxIdleConnsPerHost = 8
	t.DisableCompression = true
	t.ResponseHeaderTimeout = 12 * time.Second
	return channel{site, key, &http.Client{Transport: delivery.New(t), CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}}
}
func sum(b []byte) string { return fmt.Sprintf("%x", sha256.Sum256(b)) }
func (c channel) signed(ctx context.Context, path string, out any) error {
	ctx, cancel := context.WithTimeout(ctx, 6*time.Second)
	defer cancel()
	raw, err := c.read(ctx, path, 0, 0, 0, 8192)
	if err != nil {
		return err
	}
	var wrap struct{ Payload, Signature []byte }
	if json.Unmarshal(raw, &wrap) != nil || !ed25519.Verify(c.pub, wrap.Payload, wrap.Signature) || json.Unmarshal(wrap.Payload, out) != nil {
		return invalid
	}
	return nil
}
func (c channel) latest(ctx context.Context) (release, error) {
	var r release
	if err := c.signed(ctx, "/windows/channel.json", &r); err != nil {
		return r, err
	}
	if !revRE.MatchString(r.Revision) || !versionRE.MatchString(r.Version) || !hashRE.MatchString(r.SHA) || !hashRE.MatchString(r.Index) ||
		r.Size <= 0 || r.Size > delta.MaxSize || r.Issued <= 0 || r.PatchSize < 0 || r.PatchSize > delta.MaxSize ||
		(r.PatchSize > 0 && !hashRE.MatchString(r.Patch)) || (r.PatchSize == 0 && r.Patch != "") {
		return release{}, invalid
	}
	return r, nil
}
func (r release) url(ext string) string { return "/windows/" + r.SHA + "/APEXGrandPrix." + ext }
func (c channel) read(ctx context.Context, path string, offset, length, total, limit int64) ([]byte, error) {
	return c.fetchURL(ctx, c.base+path, offset, length, total, limit)
}
func (c channel) fetchURL(ctx context.Context, target string, offset, length, total, limit int64) ([]byte, error) {
	req, err := http.NewRequestWithContext(ctx, "GET", target, nil)
	if err != nil {
		return nil, invalid
	}
	req.Header.Set("User-Agent", "MOTERRAIN-Launcher/1.0.7")
	if length > 0 {
		req.Header.Set("Range", fmt.Sprintf("bytes=%d-%d", offset, offset+length-1))
	}
	resp, err := c.client.Do(req)
	if err != nil {
		return nil, offline
	}
	defer resp.Body.Close()
	if resp.StatusCode >= 400 {
		return nil, offline
	}
	if length > 0 {
		if resp.StatusCode != 206 || resp.Header.Get("Content-Range") != fmt.Sprintf("bytes %d-%d/%d", offset, offset+length-1, total) {
			return nil, invalid
		}
	} else if resp.StatusCode != 200 {
		return nil, invalid
	}
	if resp.ContentLength > limit {
		return nil, invalid
	}
	b, err := io.ReadAll(io.LimitReader(resp.Body, limit+1))
	if err != nil {
		return nil, offline
	}
	if int64(len(b)) > limit || (length > 0 && int64(len(b)) != length) {
		return nil, invalid
	}
	return b, nil
}
func (c channel) index(ctx context.Context, r release, cache string) (*delta.Index, error) {
	path := filepath.Join(cache, r.Index+".blocks")
	raw, _ := os.ReadFile(path)
	if sum(raw) != r.Index {
		ctx, stop := context.WithTimeout(ctx, 60*time.Second)
		defer stop()
		data, err := c.read(ctx, r.url("blocks"), 0, 0, 0, int64(delta.MaxIndex))
		if err != nil {
			return nil, err
		}
		if sum(data) != r.Index {
			return nil, invalid
		}
		raw = data
		_ = atomicWrite(path, data)
	}
	idx, err := delta.Decode(raw)
	if err != nil || idx.Size != r.Size || fmt.Sprintf("%x", idx.Digest) != r.SHA {
		return nil, invalid
	}
	return idx, nil
}
func atomicWrite(path string, data []byte) error {
	f, err := os.CreateTemp(filepath.Dir(path), ".write-*")
	if err != nil {
		return err
	}
	defer os.Remove(f.Name())
	_, err = f.Write(data)
	e := f.Close()
	if err != nil {
		return err
	}
	if e != nil {
		return e
	}
	return os.Rename(f.Name(), path)
}
func fileHash(path string) (string, error) {
	file, err := os.Open(path)
	if err != nil {
		return "", err
	}
	defer file.Close()
	h := sha256.New()
	if _, err = io.Copy(h, file); err != nil {
		return "", err
	}
	return fmt.Sprintf("%x", h.Sum(nil)), nil
}

// A lightweight, separate update of the launcher itself. This endpoint cannot
// direct a client to an arbitrary program, command line or installation path.
type setup struct {
	Build int
	SHA   string
	Size  int64
}

func (c channel) updater(ctx context.Context, cache string, fetch bool) (int, error) {
	var s setup
	if err := c.signed(ctx, "/launcher.json", &s); err != nil {
		return 0, err
	}
	if !hashRE.MatchString(s.SHA) || s.Size <= 0 || s.Size > 32<<20 || s.Build < 1 {
		return 0, invalid
	}
	if fetch && s.Build > appBuild {
		ctx, stop := context.WithTimeout(ctx, 90*time.Second)
		defer stop()
		const path = "/APEX-Launcher.exe"
		raw, err := c.source(ctx, path, s.SHA, s.Size).read(ctx, c, path, 0, 0, 0, s.Size, s.SHA)
		if err != nil {
			return 0, err
		}
		if int64(len(raw)) != s.Size || sum(raw) != s.SHA {
			return 0, invalid
		}
		if err = atomicWrite(filepath.Join(cache, "APEX-Launcher.exe"), raw); err != nil {
			return 0, err
		}
	}
	return s.Build, nil
}
