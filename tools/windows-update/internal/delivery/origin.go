// Package delivery keeps existing installations online during the domain transition.
package delivery

import (
	"context"
	"net"
	"net/http"
	"sync/atomic"
	"time"
)

const Host = "moterrain.ru"
const Origin = "https://" + Host
const legacy = "apex.138-124-99-171.sslip.io"

// Transport retries only failed, anonymous release reads on our original HTTPS
// server. Responses, including redirects and corrupt signatures, never trigger
// failover. Both clients still verify the same signed channel and file hashes.
type Transport struct {
	Primary     http.RoundTripper
	lookup      func(context.Context, string) ([]string, error)
	timeout     time.Duration
	recheck     atomic.Int64
	backupUntil atomic.Int64
}

func New(primary http.RoundTripper) *Transport {
	return &Transport{Primary: primary, lookup: net.DefaultResolver.LookupHost, timeout: 1200 * time.Millisecond}
}

// A Windows DNS lookup can take longer than the entire signed-feed deadline.
// Bound only the hostname probe, never the download of a valid response.
// Remember the decision across all range requests within this transfer.
func (t *Transport) reachable(ctx context.Context) bool {
	now := time.Now()
	if now.UnixNano() < t.backupUntil.Load() {
		return false
	}
	if t.lookup == nil || now.UnixNano() < t.recheck.Load() {
		return true
	}
	probe, cancel := context.WithTimeout(ctx, t.timeout)
	defer cancel()
	ok := make(chan bool, 1)
	go func() {
		ips, err := t.lookup(probe, Host)
		ok <- err == nil && len(ips) > 0
	}()
	select {
	case success := <-ok:
		if success {
			t.recheck.Store(now.Add(5 * time.Minute).UnixNano())
			return true
		}
	case <-probe.Done():
	}
	return false
}

func (t *Transport) RoundTrip(req *http.Request) (*http.Response, error) {
	if req.URL.Host != Host || req.URL.Scheme != "https" ||
		req.Method != http.MethodGet || req.Body != nil || req.URL.User != nil ||
		req.Header.Get("Authorization") != "" || req.Header.Get("Cookie") != "" {
		return t.Primary.RoundTrip(req)
	}
	if err := req.Context().Err(); err != nil {
		return nil, err
	}
	if t.reachable(req.Context()) {
		res, err := t.Primary.RoundTrip(req)
		if err == nil || res != nil || req.Context().Err() != nil {
			return res, err
		}
	}
	if err := req.Context().Err(); err != nil {
		return nil, err
	}
	if time.Now().UnixNano() >= t.backupUntil.Load() {
		t.backupUntil.Store(time.Now().Add(90 * time.Second).UnixNano())
		t.recheck.Store(0)
	}
	backup := req.Clone(req.Context())
	backup.URL.Host, backup.Host = legacy, legacy
	return t.Primary.RoundTrip(backup)
}
