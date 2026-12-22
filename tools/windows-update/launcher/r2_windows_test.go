//go:build windows

package main

import (
	"bytes"
	"context"
	"encoding/json"
	"io"
	"net/http"
	"net/url"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

type edgeRoundTrip func(*http.Request) (*http.Response, error)

func (f edgeRoundTrip) RoundTrip(r *http.Request) (*http.Response, error) { return f(r) }

const testHost = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.r2.cloudflarestorage.com"
const publicAsset = "https://release-assets.githubusercontent.com/github-production-release-asset/1448170913/example"

func TestOptionalDelivery(t *testing.T) {
	for _, mode := range []string{"r2", "github", "expired", "wrong-origin", "bad-range", "bad-hash", "bad-redirect", "unavailable"} {
		t.Run(mode, func(t *testing.T) {
			m := fixture(t)
			origin, _ := url.Parse(m.channel.base)
			date := time.Now().Unix() + 3600
			host := testHost
			if mode == "expired" {
				date -= 3600
			}
			if mode == "wrong-origin" {
				host = "untrusted.example"
			}
			dir := directory{date, map[string]edgeFile{m.r.url("exe"): {m.r.SHA, m.r.Size, "https://" + host + "/moterrain-releases/windows/" + m.r.SHA + "/APEXGrandPrix.exe?X-Amz-Signature=example"}}}
			var edge, primary atomic.Int32
			m.channel.base = site
			m.channel.client = &http.Client{CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }, Transport: edgeRoundTrip(func(req *http.Request) (*http.Response, error) {
				r := req.Clone(req.Context())
				reply := func(code int, b []byte) *http.Response {
					return &http.Response{StatusCode: code, Header: make(http.Header), Body: io.NopCloser(bytes.NewReader(b)), ContentLength: int64(len(b)), Request: req}
				}
				switch r.URL.Host {
				case "moterrain.ru":
					if r.URL.Path == "/windows/r2.json" {
						if mode == "github" || mode == "bad-redirect" || mode == "unavailable" {
							return reply(404, nil), nil
						}
						b, _ := json.Marshal(dir)
						return reply(200, b), nil
					}
					if r.URL.Path == m.r.url("exe") {
						primary.Add(1)
					}
				case "github.com":
					if mode != "github" && mode != "bad-redirect" {
						return reply(503, nil), nil
					}
					link := publicAsset
					if mode == "bad-redirect" {
						link = "https://untrusted.example/payload"
					}
					res := reply(302, nil)
					res.Header.Set("Location", link)
					return res, nil
				case testHost, "release-assets.githubusercontent.com":
					edge.Add(1)
					if !strings.HasPrefix(r.Header.Get("Range"), "bytes=") {
						t.Error("missing range")
					}
					if mode == "bad-range" {
						return reply(200, []byte("no ranges")), nil
					}
					r.URL.Path = m.r.url("exe")
					r.URL.RawQuery = ""
				default:
					t.Error("untrusted destination")
					return reply(403, nil), nil
				}
				corrupt := mode == "bad-hash" && r.URL.Host == testHost
				r.URL.Scheme = origin.Scheme
				r.URL.Host = origin.Host
				r.Host = origin.Host
				resp, err := http.DefaultTransport.RoundTrip(r)
				if corrupt && err == nil {
					b, _ := io.ReadAll(resp.Body)
					resp.Body.Close()
					b[0] ^= 1
					resp.Body = io.NopCloser(bytes.NewReader(b))
				}
				return resp, err
			})}
			ok(t, m.run(context.Background(), "sync"))
			h, err := fileHash(m.game)
			ok(t, err)
			use := mode == "github" || mode == "r2"
			want := use || mode == "bad-range" || mode == "bad-hash"
			if h != m.r.SHA || (edge.Load() > 0) != want || (primary.Load() == 0) != use {
				t.Fatalf("edge=%d origin=%d", edge.Load(), primary.Load())
			}
		})
	}
}
