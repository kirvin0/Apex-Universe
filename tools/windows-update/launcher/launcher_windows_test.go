package main

import (
	"bytes"
	"context"
	"crypto/ed25519"
	"crypto/rand"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"github.com/kirvin0/Apex-Universe/tools/windows-update/internal/delta"
)

func ok(t *testing.T, err error) {
	t.Helper()
	if err != nil {
		t.Fatal(err)
	}
}

type mock struct {
	*app
	r                release
	original, target []byte
	calls            atomic.Int32
	sent             atomic.Int64
	mode             atomic.Int32
}

func fixture(t *testing.T) *mock {
	pub, key, err := ed25519.GenerateKey(rand.Reader)
	ok(t, err)
	b := make([]byte, 9<<20)
	_, err = rand.Read(b)
	ok(t, err)
	old := bytes.Clone(b)
	clear(b[1<<20 : 2<<20])
	before, err := delta.Scan(bytes.NewReader(old))
	ok(t, err)
	after, err := delta.Scan(bytes.NewReader(b))
	ok(t, err)
	after.Base = before.Digest
	patch := new(bytes.Buffer)
	ok(t, after.Compare(before).Pack(bytes.NewReader(b), patch))
	idx := after.Encode()
	r := release{Version: "2.0.5", Revision: strings.Repeat("a", 40), SHA: sum(b), Index: sum(idx), Patch: sum(patch.Bytes()), PatchSize: int64(patch.Len()), Size: int64(len(b)), Issued: 123456}
	a := &app{game: filepath.Join(t.TempDir(), gameName), cache: t.TempDir()}
	m := &mock{app: a, r: r, original: old, target: b}
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, q *http.Request) {
		mode := m.mode.Load()
		if q.URL.Path == "/windows/channel.json" {
			raw, _ := json.Marshal(r)
			sig := ed25519.Sign(key, raw)
			if mode == 1 {
				sig[0] ^= 1
			}
			json.NewEncoder(w).Encode(map[string][]byte{"payload": raw, "signature": sig})
			return
		}
		var data []byte
		switch q.URL.Path {
		case r.url("blocks"):
			if mode == 3 {
				w.Write([]byte("bad index"))
			} else {
				w.Write(idx)
			}
			return
		case r.url("exe"):
			data = b
		case r.url("delta"):
			data = patch.Bytes()
		default:
			http.NotFound(w, q)
			return
		}
		if mode == 2 {
			w.Write([]byte("wrong range"))
			return
		}
		if mode == 4 {
			data = bytes.Clone(data)
			data[0] ^= 1
		}
		m.calls.Add(1)
		var start, end int64
		fmt.Sscanf(q.Header.Get("Range"), "bytes=%d-%d", &start, &end)
		m.sent.Add(end - start + 1)
		http.ServeContent(w, q, "data.exe", time.Time{}, bytes.NewReader(data))
	}))
	t.Cleanup(server.Close)
	a.channel = channel{server.URL, pub, server.Client()}
	return m
}
func TestInstallCheckRepair(t *testing.T) {
	m := fixture(t)
	ctx := context.Background()
	ok(t, m.run(ctx, "sync"))
	h, e := fileHash(m.game)
	ok(t, e)
	if h != m.r.SHA || m.calls.Load() != 3 {
		t.Fatal("unexpected install")
	}
	ok(t, m.run(ctx, "check"))
	if m.calls.Load() != 3 {
		t.Fatal("re-downloaded current build")
	}
	f, e := os.OpenFile(m.game, os.O_WRONLY, 0)
	ok(t, e)
	_, e = f.WriteAt([]byte("damage"), 500)
	ok(t, e)
	ok(t, f.Close())
	ok(t, m.run(ctx, "repair"))
	h, e = fileHash(m.game)
	ok(t, e)
	if h != m.r.SHA || m.sent.Load()-m.r.Size > 128<<10 {
		t.Fatal("repair missed or fetched too much")
	}
}
func TestPreviousReleaseUsesCompressedPatch(t *testing.T) {
	m := fixture(t)
	ok(t, os.WriteFile(m.game, m.original, 0600))
	ok(t, m.run(context.Background(), "sync"))
	h, e := fileHash(m.game)
	ok(t, e)
	if h != m.r.SHA || m.sent.Load() != m.r.PatchSize {
		t.Fatal("invalid compressed update")
	}
}
func TestResumeValidatesSavedExtents(t *testing.T) {
	for _, damage := range []bool{false, true} {
		m := fixture(t)
		m.rel = m.r
		part, err := stageFile(m.part(), m.r.Size)
		ok(t, err)
		_, err = part.WriteAt(m.target[:block], 0)
		ok(t, err)
		if damage {
			_, err = part.WriteAt([]byte("damage"), 100)
			ok(t, err)
		}
		ok(t, part.Close())
		raw, _ := json.Marshal(map[string]string{key(span{0, block}): sum(m.target[:block])})
		ok(t, os.WriteFile(m.part()+".resume", raw, 0600))
		ok(t, m.run(context.Background(), "sync"))
		expect := int32(2)
		if damage {
			expect = 3
		}
		if m.calls.Load() != expect {
			t.Fatalf("resume requests: %d", m.calls.Load())
		}
	}
}
func TestRejectDamagedUpdates(t *testing.T) {
	for _, mode := range []int32{1, 2, 3, 4} {
		m := fixture(t)
		m.mode.Store(mode)
		ok(t, os.WriteFile(m.game, m.original, 0600))
		if m.run(context.Background(), "sync") != invalid {
			t.Fatal("accepted invalid response", mode)
		}
		h, e := fileHash(m.game)
		ok(t, e)
		if h != sum(m.original) {
			t.Fatal("replaced installed game")
		}
	}
}
func TestGuardAndCancel(t *testing.T) {
	m := fixture(t)
	unlock, e := lock(m.game)
	ok(t, e)
	if _, e = lock(m.game); e != busy {
		t.Fatal("second worker obtained lock")
	}
	unlock()
	ctx, cancel := context.WithCancel(context.Background())
	m.notify = func(s status) {
		if s.State == "downloading" {
			cancel()
		}
	}
	if m.run(ctx, "sync") == nil || exists(m.game) {
		t.Fatal("activated cancelled install")
	}
	m.notify = nil
	ok(t, m.run(context.Background(), "sync"))
}
func TestRejectReplacedBase(t *testing.T) {
	m := fixture(t)
	ctx := context.Background()
	raw, p, e := m.plan(ctx, false)
	ok(t, e)
	ok(t, m.prepare(ctx, raw, p))
	ok(t, os.WriteFile(m.game, []byte("newer"), 0600))
	if m.activate() != changed {
		t.Fatal("overwrote concurrent change")
	}
}
func TestPackagedGame(t *testing.T) {
	dir := os.Getenv("APEX_ISOLATED_GAME")
	if dir == "" {
		t.Skip("requires a disposable Windows game copy")
	}
	if filepath.Base(dir) != "patch-test" {
		t.Fatal("use isolated copy")
	}
	t.Setenv("APPDATA", t.TempDir())
	t.Setenv("LOCALAPPDATA", t.TempDir())
	log := filepath.Join(dir, "smoke.log")
	a := &app{game: filepath.Join(dir, gameName), cache: t.TempDir(), channel: production(), notify: func(s status) { t.Log(s.State) }}
	ok(t, a.run(context.Background(), "check"))
	ok(t, a.play("--headless", "--audio-driver", "Dummy", "--max-fps", "30", "--quit-after", "210", "--log-file", log))
	data, e := os.ReadFile(log)
	ok(t, e)
	if !bytes.Contains(data, []byte("Godot Engine")) || bytes.Contains(data, []byte("SCRIPT ERROR")) {
		t.Fatal(string(data))
	}
	files, _ := filepath.Glob(filepath.Join(dir, "apex-session-*"))
	if len(files) != 0 {
		t.Fatal("session was not cleaned up")
	}
}
