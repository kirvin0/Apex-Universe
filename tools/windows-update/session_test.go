package main

import (
	"bytes"
	"context"
	"crypto/ed25519"
	"crypto/sha256"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"math/rand"
	"net/http"
	"os"
	"path/filepath"
	"sync"
	"testing"
	"time"

	"github.com/kirvin0/Apex-Universe/tools/windows-update/internal/delta"
)

const (
	oldID   = "1111111111111111111111111111111111111111"
	newID   = "2222222222222222222222222222222222222222"
	otherID = "3333333333333333333333333333333333333333"
)

type fixture struct {
	head, hash        string
	key               ed25519.PrivateKey
	version           string
	issued            int64
	checks            int
	binary            []byte
	downloads, status int
	offline           bool
	mu                sync.Mutex
	index, patch      []byte
	patchRequests     int
	behavior          string
	received          int64
	indexRequests     int
}

func setup(t *testing.T) (*session, *fixture) {
	t.Helper()
	body := append([]byte("MZ"), bytes.Repeat([]byte("APEX"), 300000)...)
	pub, key, err := ed25519.GenerateKey(nil)
	if err != nil {
		t.Fatal(err)
	}
	f := &fixture{head: newID, key: key, version: "1.5.16", status: 200, issued: 1700000000}
	f.setBuild(t, body)
	root := t.TempDir()
	s := &session{current: oldID, game: filepath.Join(root, "APEXGrandPrix.exe"), folder: filepath.Join(root, "session"),
		feed: feed{pub: pub, client: &http.Client{Transport: f, CheckRedirect: rejectRedirect}}}
	if err := os.Mkdir(s.folder, 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(s.game, []byte("original"), 0600); err != nil {
		t.Fatal(err)
	}
	return s, f
}

func (f *fixture) setBuild(t *testing.T, body []byte) {
	t.Helper()
	idx, err := delta.Scan(bytes.NewReader(body))
	if err != nil {
		t.Fatal(err)
	}
	f.index = idx.Encode()
	f.binary = body
	f.hash = fmt.Sprintf("%x", idx.Digest)
}

func (f *fixture) asset(name string) string {
	return "https://apex.138-124-99-171.sslip.io/windows/" + f.hash + "/" + name
}

func (f *fixture) RoundTrip(r *http.Request) (*http.Response, error) {
	if f.offline {
		return nil, errors.New("offline")
	}
	f.mu.Lock()
	defer f.mu.Unlock()
	var data []byte
	headers := http.Header{}
	status := f.status
	switch r.URL.String() {
	case "https://apex.138-124-99-171.sslip.io/windows/channel.json":
		f.checks++
		info := map[string]any{"revision": f.head, "sha": f.hash, "version": f.version, "index": fmt.Sprintf("%x", sha256.Sum256(f.index)), "size": len(f.binary), "issued": f.issued}
		if len(f.patch) > 0 {
			info["patch"] = fmt.Sprintf("%x", sha256.Sum256(f.patch))
			info["patchSize"] = len(f.patch)
		}
		switch f.behavior {
		case "bad index name":
			info["index"] = "../file"
		case "bad patch":
			info["patchSize"] = 200
		case "bad version":
			info["version"] = "1.5.15/other"
		case "bad revision":
			info["revision"] = "not-hex"
		}
		raw, _ := json.Marshal(info)
		sig := ed25519.Sign(f.key, raw)
		if f.behavior == "forged" {
			sig[0] ^= 1
		}
		data, _ = json.Marshal(map[string][]byte{"payload": raw, "signature": sig})
		switch f.behavior {
		case "oversize":
			data = append(data, bytes.Repeat([]byte(" "), 8192)...)
		case "trailing":
			data = append(data, '{', '}')
		case "unsigned":
			data = raw
		}
	case f.asset(patchName):
		f.patchRequests++
		data = bytes.Clone(f.patch)
		if f.behavior == "corrupt patch" {
			data[len(data)-1]++
		}
	case f.asset(indexName):
		f.indexRequests++
		data = bytes.Clone(f.index)
		if f.behavior == "bad index" {
			data[8]++
		}
	case f.asset(assetName):
		f.downloads++
		if f.behavior == "transient" && f.downloads == 2 {
			return nil, errors.New("connection interrupted")
		}
		var start, end int
		if n, err := fmt.Sscanf(r.Header.Get("Range"), "bytes=%d-%d", &start, &end); err != nil || n != 2 || start < 0 || end < start || end >= len(f.binary) {
			return nil, errors.New("invalid range")
		}
		status = 206
		headers.Set("Content-Range", fmt.Sprintf("bytes %d-%d/%d", start, end, len(f.binary)))
		data = f.binary[start : end+1]
		switch f.behavior {
		case "wrong range":
			headers.Set("Content-Range", "bytes 0-1/2")
		case "ignored range":
			status = 200
			data = f.binary
		case "truncated":
			data = data[:len(data)-1]
		}
		f.received += int64(len(data))
	default:
		return nil, errors.New("unapproved endpoint")
	}
	return &http.Response{Request: r, StatusCode: status, Header: headers, Body: io.NopCloser(bytes.NewReader(data)), ContentLength: int64(len(data))}, nil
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
	expect(t, s, "available")
	if s.offered.Revision != otherID {
		t.Fatal("old offer kept after channel changed")
	}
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
				f.setBuild(t, f.binary)
			case "offline":
				f.offline = true
				want = "offline"
			case "limited":
				f.status = 429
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

func TestSignedAPEXChannel(t *testing.T) {
	for _, fault := range []string{"forged", "unsigned", "oversize", "trailing", "bad index name", "bad patch", "bad revision", "bad version", "bad timestamp"} {
		t.Run(fault, func(t *testing.T) {
			s, f := setup(t)
			f.behavior = fault
			if fault == "bad timestamp" {
				f.issued = 0
			}
			s.refresh(context.Background(), false)
			expect(t, s, "invalid")
			if f.indexRequests != 0 || f.downloads != 0 || f.checks != 1 {
				t.Fatal("untrusted manifest triggered a download or a second check")
			}
		})
	}
}

func TestChannelCurrentAndOlder(t *testing.T) {
	s, f := setup(t)
	s.runningVersion = "2.0.10"
	f.head = oldID
	f.version = "2.0.10"
	s.refresh(context.Background(), false)
	expect(t, s, "current")
	if f.checks != 1 || f.indexRequests != 0 {
		t.Fatal("an up-to-date player only needs the signed manifest")
	}
	f.head = newID
	f.version = "2.0.9"
	s.refresh(context.Background(), true)
	expect(t, s, "pending")
	if f.indexRequests != 0 || f.downloads != 0 {
		t.Fatal("offered a downgrade while the mirror catches up")
	}
	f.version = "2.0.10"
	s.refresh(context.Background(), true)
	expect(t, s, "available")
	if s.candidate != "" {
		t.Fatal("installed a changed revision without approval")
	}
}

func TestRestrictRedirects(t *testing.T) {
	for _, url := range []string{"https://github.com/file", channelURL, "https://release-assets.githubusercontent.com/file"} {
		req, _ := http.NewRequest("GET", url, nil)
		if !errors.Is(rejectRedirect(req, nil), errIntegrity) {
			t.Error(url)
		}
	}
}

func TestOnlyMissingBytes(t *testing.T) {
	for _, behavior := range []string{"success", "transient", "wrong range", "ignored range", "truncated", "bad index", "modified local", "no changes", "cancel"} {
		t.Run(behavior, func(t *testing.T) {
			s, f := setup(t)
			f.behavior = behavior
			local := make([]byte, 7<<20)
			rand.New(rand.NewSource(14)).Read(local)
			copy(local, "MZ")
			if err := os.WriteFile(s.game, local, 0600); err != nil {
				t.Fatal(err)
			}
			target := bytes.Clone(local)
			if behavior != "no changes" {
				for i := 500000; i < len(target); i += 1200000 {
					target[i] ^= 7
				}
				target = append(append(target[:80000:80000], []byte("new scene")...), target[80000:]...)
			}
			f.setBuild(t, target)
			ctx, cancel := context.WithCancel(context.Background())
			defer cancel()
			s.refresh(ctx, false)
			if behavior == "bad index" {
				if s.state != "invalid" || f.downloads != 0 {
					t.Fatal(s.state)
				}
				return
			}
			data, _ := os.ReadFile(filepath.Join(s.folder, "state.json"))
			var r report
			if json.Unmarshal(data, &r) != nil || r.State != "available" || r.FullBytes != int64(len(target)) || r.Bytes > 1<<20 || f.downloads != 0 {
				t.Fatal(string(data))
			}
			if behavior == "modified local" {
				os.WriteFile(s.game, []byte("edited"), 0600)
			}
			if behavior == "cancel" {
				cancel()
			}
			s.refresh(ctx, true)
			if f.indexRequests != 1 {
				t.Fatal("repeated index request")
			}
			if behavior == "success" || behavior == "no changes" || behavior == "transient" {
				if s.state != "ready" || f.received != r.Bytes || (behavior == "no changes" && r.Bytes != 0) || (behavior == "success" && f.downloads < 2) {
					t.Fatal(s.state, r.Bytes, f.received)
				}
				assembled, err := os.ReadFile(s.candidate)
				if err != nil || !bytes.Equal(assembled, target) {
					t.Fatal("wrong result", err)
				}
			} else if s.candidate != "" || s.state == "ready" {
				t.Fatal("invalid candidate accepted")
			}
			if files, _ := filepath.Glob(filepath.Join(filepath.Dir(s.game), ".apex-update*")); s.candidate == "" && len(files) > 0 {
				t.Fatal("partial file left")
			}
		})
	}
}
func TestPatchFromPreviousBuild(t *testing.T) {
	for _, behavior := range []string{"packed", "corrupt patch", "skipped build", "oversized patch"} {
		t.Run(behavior, func(t *testing.T) {
			s, f := setup(t)
			f.behavior = behavior
			src := bytes.Clone(f.binary)
			clear(f.binary[256000:356000])
			clear(f.binary[600000:900000])
			f.setBuild(t, f.binary)
			if err := os.WriteFile(s.game, src, 0600); err != nil {
				t.Fatal(err)
			}
			old, _ := delta.Scan(bytes.NewReader(src))
			idx, _ := delta.Decode(f.index)
			idx.Base = old.Digest
			if behavior == "skipped build" {
				idx.Base[0]++
			}
			f.index = idx.Encode()
			var packed bytes.Buffer
			if err := idx.Compare(old).Pack(bytes.NewReader(f.binary), &packed); err != nil {
				t.Fatal(err)
			}
			f.patch = packed.Bytes()
			if behavior == "oversized patch" {
				f.patch = append(f.patch, packed.Bytes()...)
			}
			ctx := context.Background()
			s.refresh(ctx, false)
			if s.state != "available" || f.patchRequests != 0 || f.downloads != 0 {
				t.Fatal(s.state)
			}
			if behavior != "skipped build" && s.downloadSize() != int64(len(f.patch)) {
				t.Fatal("wrong download size")
			}
			s.refresh(ctx, true)
			if behavior == "skipped build" {
				if f.patchRequests != 0 || f.downloads == 0 {
					t.Fatal("expected only ranges")
				}
			} else if f.patchRequests != 1 || f.downloads != 0 {
				t.Fatal("unexpected requests")
			}
			if behavior == "corrupt patch" || behavior == "oversized patch" {
				if s.state != "invalid" || s.candidate != "" {
					t.Fatal(s.state)
				}
			} else if s.state != "ready" {
				t.Fatal(s.state)
			}
			data, _ := os.ReadFile(s.game)
			if !bytes.Equal(data, src) {
				t.Fatal("modified running game")
			}
		})
	}
}

type stopOnce struct {
	http.RoundTripper
	target   string
	failures int
	hits     int
	status   int
}

func (rt *stopOnce) RoundTrip(req *http.Request) (*http.Response, error) {
	if req.URL.String() == rt.target {
		rt.hits++
		if rt.hits <= rt.failures {
			if rt.status != 0 {
				return &http.Response{StatusCode: rt.status, Body: http.NoBody}, nil
			}
			return nil, context.DeadlineExceeded
		}
	}
	return rt.RoundTripper.RoundTrip(req)
}

func TestRecoverFeedBeforeDownload(t *testing.T) {
	for _, path := range []string{channelURL, "index"} {
		s, f := setup(t)
		if path == "index" {
			path = f.asset(indexName)
		}
		rt := &stopOnce{RoundTripper: f, target: path, failures: 1}
		s.feed.client.Transport = rt
		s.refresh(context.Background(), false)
		expect(t, s, "available")
		if rt.hits != 2 || f.downloads != 0 || s.candidate != "" {
			t.Fatal("retried outside feed check")
		}
	}
}

func TestLimitFeedRetries(t *testing.T) {
	for _, test := range []struct {
		status int
		want   string
		calls  int
	}{{404, "pending", 1}, {403, "offline", 1}, {429, "limited", 1}, {503, "offline", 3}} {
		s, f := setup(t)
		rt := &stopOnce{RoundTripper: f, target: channelURL, failures: 5, status: test.status}
		s.feed.client.Transport = rt
		s.refresh(context.Background(), false)
		expect(t, s, test.want)
		if rt.hits != test.calls {
			t.Fatalf("status %d made %d attempts", test.status, rt.hits)
		}
	}
	s, f := setup(t)
	rt := &stopOnce{RoundTripper: f, target: f.asset(indexName), failures: 5}
	s.feed.client.Transport = rt
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if r, e := s.feed.get(ctx, f.asset(indexName), ""); e == nil || r != nil || rt.hits > 1 {
		t.Fatal("retried after cancellation")
	}
}

// A large compressed patch has to be decoded in order, even when CDN ranges
// finish in the opposite order. The installed executable must stay untouched.
type partialCDN struct {
	*fixture
	fault  string
	ranges map[int]int
}

func (cdn *partialCDN) RoundTrip(req *http.Request) (*http.Response, error) {
	if req.URL.String() != cdn.asset(patchName) || req.Header.Get("Range") == "" {
		resp, err := cdn.fixture.RoundTrip(req)
		if err == nil && req.URL.String() == cdn.asset(patchName) && cdn.fault != "legacy" {
			resp.Header.Set("Accept-Ranges", "bytes")
		}
		return resp, err
	}
	var start, end int
	total := len(cdn.patch)
	if n, err := fmt.Sscanf(req.Header.Get("Range"), "bytes=%d-%d", &start, &end); err != nil || n != 2 || start < 0 || end < start || end >= total {
		return nil, errors.New("bad patch range")
	}
	cdn.mu.Lock()
	cdn.ranges[start]++
	attempt := cdn.ranges[start]
	cdn.mu.Unlock()
	src := bytes.Clone(cdn.patch[start : end+1])
	h := http.Header{}
	h.Set("Content-Range", fmt.Sprintf("bytes %d-%d/%d", start, end, total))
	if start == 0 {
		switch cdn.fault {
		case "disconnect":
			if attempt == 1 {
				return nil, io.ErrUnexpectedEOF
			}
		case "wrong offset":
			h.Set("Content-Range", "bytes 0-7/8")
		case "corrupt":
			src[0]++
		}
	}
	return &http.Response{Request: req, StatusCode: 206, Header: h, ContentLength: int64(len(src)), Body: io.NopCloser(bytes.NewReader(src))}, nil
}

func TestLargePatchTransport(t *testing.T) {
	src := make([]byte, 13<<20)
	rand.New(rand.NewSource(42)).Read(src)
	copy(src, "MZ")
	target := bytes.Clone(src)
	clear(target[100 : 5<<20])
	rand.New(rand.NewSource(99)).Read(target[5<<20 : 12<<20])
	old, _ := delta.Scan(bytes.NewReader(src))
	idx, _ := delta.Scan(bytes.NewReader(target))
	idx.Base = old.Digest
	var packed bytes.Buffer
	if err := idx.Compare(old).Pack(bytes.NewReader(target), &packed); err != nil {
		t.Fatal(err)
	}
	for _, fault := range []string{"disconnect", "wrong offset", "corrupt", "legacy"} {
		t.Run(fault, func(t *testing.T) {
			s, f := setup(t)
			f.binary = target
			f.hash = fmt.Sprintf("%x", idx.Digest)
			f.index = idx.Encode()
			f.patch = packed.Bytes()
			if err := os.WriteFile(s.game, src, 0600); err != nil {
				t.Fatal(err)
			}
			cdn := &partialCDN{fixture: f, fault: fault, ranges: map[int]int{}}
			s.feed.client.Transport = cdn
			ctx := context.Background()
			s.refresh(ctx, false)
			if s.state != "available" || !s.usePatch() {
				t.Fatal("missing update")
			}
			s.refresh(ctx, true)
			if fault == "wrong offset" || fault == "corrupt" {
				if s.state != "invalid" || s.candidate != "" {
					t.Fatal("accepted invalid patch")
				}
			} else {
				if s.state != "ready" || verify(s.candidate, s.offered) != nil {
					t.Fatal(s.state)
				}
				if fault == "disconnect" {
					if len(cdn.ranges) < 3 || cdn.ranges[0] != 2 {
						t.Fatal("expected a retry for the failed range only")
					}
					for i, n := range cdn.ranges {
						if i != 0 && n != 1 {
							t.Fatal("re-downloaded a successful range")
						}
					}
				}
				if fault == "legacy" && len(cdn.ranges) > 0 {
					t.Fatal("ranges on unsupported server")
				}
			}
			if data, e := os.ReadFile(s.game); e != nil || !bytes.Equal(data, src) {
				t.Fatal("installed file changed")
			}
		})
	}
}
