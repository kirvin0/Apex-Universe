package main

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

const (
	oldID   = "1111111111111111111111111111111111111111"
	newID   = "2222222222222222222222222222222222222222"
	otherID = "3333333333333333333333333333333333333333"
)

type fixture struct {
	head, label, hash string
	binary            []byte
	downloads, status int
	offline           bool
}

func setup(t *testing.T) (*session, *fixture) {
	t.Helper()
	body := append([]byte("MZ"), bytes.Repeat([]byte("APEX"), 300000)...)
	f := &fixture{newID, "main " + newID + " 1.5.16", fmt.Sprintf("sha256:%x", sha256.Sum256(body)), body, 0, 200, false}
	root := t.TempDir()
	s := &session{current: oldID, game: filepath.Join(root, "APEXGrandPrix.exe"), folder: filepath.Join(root, "session"),
		feed: feed{client: &http.Client{Transport: f}}}
	if err := os.Mkdir(s.folder, 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(s.game, []byte("original"), 0600); err != nil {
		t.Fatal(err)
	}
	return s, f
}

func (f *fixture) RoundTrip(r *http.Request) (*http.Response, error) {
	if f.offline {
		return nil, errors.New("offline")
	}
	var data []byte
	switch r.URL.String() {
	case api + "/git/ref/heads/main":
		data = []byte(fmt.Sprintf(`{"object":{"sha":%q}}`, f.head))
	case api + "/releases/tags/windows-main":
		data = []byte(fmt.Sprintf(`{"prerelease":true,"assets":[{"state":"uploaded","label":%q,"name":"APEXGrandPrix.exe","digest":%q,"size":%d}]}`, f.label, f.hash, len(f.binary)))
	case assetURL:
		f.downloads++
		data = f.binary
	default:
		return nil, errors.New("unapproved endpoint")
	}
	return &http.Response{StatusCode: f.status, Header: http.Header{}, Body: io.NopCloser(bytes.NewReader(data)), ContentLength: int64(len(data))}, nil
}

func expect(t *testing.T, s *session, state string) {
	t.Helper()
	if s.state != state {
		t.Fatalf("got %s, want %s", s.state, state)
	}
	data, err := os.ReadFile(s.game)
	if err != nil || string(data) != "original" {
		t.Fatal("changed the running executable")
	}
}

func TestCheckNeverInstalls(t *testing.T) {
	s, f := setup(t)
	ctx := context.Background()
	f.head = oldID
	s.refresh(ctx, false)
	expect(t, s, "current")
	f.head = newID
	s.refresh(ctx, false)
	expect(t, s, "available")
	f.head = otherID
	s.refresh(ctx, true)
	expect(t, s, "pending")
	f.label = "main " + otherID + " 1.5.16"
	s.refresh(ctx, false)
	f.label = "main " + newID + " 1.5.16"
	f.head = newID
	s.refresh(ctx, true)
	expect(t, s, "available")
	if f.downloads != 0 {
		t.Fatal("downloaded without consent to these bytes")
	}
}

func TestRejectBrokenUpdate(t *testing.T) {
	for _, problem := range []string{"changed bytes", "missing checksum", "bad size", "not PE", "offline", "limited", "no build"} {
		t.Run(problem, func(t *testing.T) {
			s, f := setup(t)
			ctx := context.Background()
			want := "invalid"
			switch problem {
			case "changed bytes":
				f.binary[45]++
			case "missing checksum":
				f.hash = ""
			case "bad size":
				f.binary = f.binary[:500]
			case "not PE":
				f.binary[0] = 'X'
				f.hash = fmt.Sprintf("sha256:%x", sha256.Sum256(f.binary))
			case "offline":
				f.offline = true
				want = "offline"
			case "limited":
				f.status = 403
				want = "limited"
			case "no build":
				f.status = 404
				want = "pending"
			}
			s.refresh(ctx, false)
			if s.state == "available" {
				s.refresh(ctx, true)
			}
			expect(t, s, want)
			if s.candidate != "" {
				t.Fatal("unverified update staged")
			}
			files, _ := filepath.Glob(filepath.Join(filepath.Dir(s.game), ".apex-update*"))
			if len(files) != 0 {
				t.Fatal("partial file left behind")
			}
		})
	}
}

func replacement(game, next, backup string) error {
	if err := os.Rename(game, backup); err != nil {
		return err
	}
	return os.Rename(next, game)
}

func TestVerifyAgainAndRollback(t *testing.T) {
	for _, problem := range []string{"modified on disk", "failed launch", "locked target", "interrupted replacement", "success"} {
		t.Run(problem, func(t *testing.T) {
			s, f := setup(t)
			ctx := context.Background()
			s.refresh(ctx, false)
			s.refresh(ctx, true)
			expect(t, s, "ready")
			if problem == "modified on disk" {
				if err := os.WriteFile(s.candidate, []byte("tampered"), 0600); err != nil {
					t.Fatal(err)
				}
			}
			swapFn := func(game, next, backup string) error {
				if problem == "locked target" {
					return os.ErrPermission
				}
				if problem == "interrupted replacement" {
					os.Rename(game, backup)
					return errors.New("interrupted")
				}
				return replacement(game, next, backup)
			}
			err := s.activate(true, swapFn, func(path string) error {
				if problem == "failed launch" {
					return errors.New("test start failure")
				}
				if path != s.game {
					t.Fatal("wrong launch path")
				}
				return nil
			})
			data, _ := os.ReadFile(s.game)
			if problem == "success" {
				if err != nil || !bytes.Equal(data, f.binary) {
					t.Fatal("failed to switch", err)
				}
			} else if err == nil || string(data) != "original" {
				t.Fatal("lost the previous game", err)
			}
		})
	}
}

func TestMenuProtocol(t *testing.T) {
	for _, restart := range []bool{false, true} {
		s, _ := setup(t)
		ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		result := make(chan bool, 1)
		go func() {
			again, err := s.run(ctx)
			if err != nil {
				t.Error(err)
			}
			result <- again
		}()
		wait := func(phase string) {
			t.Helper()
			for ctx.Err() == nil {
				data, _ := os.ReadFile(filepath.Join(s.folder, "state.json"))
				var r report
				if json.Unmarshal(data, &r) == nil && r.State == phase && r.Running == oldID[:8] {
					return
				}
				time.Sleep(20 * time.Millisecond)
			}
			t.Fatal("timeout waiting for", phase)
		}
		wait("available")
		if err := os.WriteFile(filepath.Join(s.folder, "request.txt"), []byte("install"), 0600); err != nil {
			t.Fatal(err)
		}
		wait("ready")
		if restart {
			if err := os.WriteFile(filepath.Join(s.folder, "restart"), []byte("restart"), 0600); err != nil {
				t.Fatal(err)
			}
		}
		cancel()
		if <-result != restart {
			t.Fatal("incorrect relaunch choice")
		}
		expect(t, s, "ready")
	}
}

func TestRestrictRedirects(t *testing.T) {
	for _, url := range []string{"https://github.com.evil.invalid/file", "http://github.com/file", "https://user@github.com/file", "https://release-assets.githubusercontent.com/file"} {
		req, _ := http.NewRequest("GET", url, nil)
		if (allowedRedirect(req, nil) == nil) != strings.HasPrefix(url, "https://release-assets.") {
			t.Error(url)
		}
	}
}
