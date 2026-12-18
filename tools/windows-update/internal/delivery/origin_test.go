package delivery

import (
	"context"
	"errors"
	"net/http"
	"testing"
	"time"
)

type attempt func(*http.Request) (*http.Response, error)

func (a attempt) RoundTrip(r *http.Request) (*http.Response, error) { return a(r) }

func TestTransition(t *testing.T) {
	for _, kind := range []string{"unreachable", "redirect", "authentication", "other", "response"} {
		count := 0
		r, _ := http.NewRequest("GET", Origin+"/windows/channel.json", nil)
		r.Header.Set("Range", "bytes=10-14")
		if kind == "authentication" {
			r.Header.Set("Authorization", "private")
		}
		if kind == "other" {
			r.URL.Host = "example.org"
		}
		tr := Transport{Primary: attempt(func(request *http.Request) (*http.Response, error) {
			count++
			if kind == "redirect" {
				return &http.Response{StatusCode: 302}, nil
			}
			if kind == "response" {
				return &http.Response{StatusCode: 200}, nil
			}
			if count == 1 {
				return nil, errors.New("offline")
			}
			if request.URL.String() != "https://"+legacy+"/windows/channel.json" || request.Header.Get("Range") != "bytes=10-14" {
				t.Fatal(request.URL)
			}
			return &http.Response{StatusCode: 206}, nil
		})}
		res, err := tr.RoundTrip(r)
		if kind == "unreachable" {
			if count != 2 || err != nil || res.StatusCode != 206 || r.URL.Host != Host {
				t.Fatal(kind)
			}
		} else if count != 1 {
			t.Fatal(kind)
		}
	}
}

func TestSlowDNSDoesNotConsumeSignedDeadline(t *testing.T) {
	lookups, calls := 0, 0
	tr := New(attempt(func(r *http.Request) (*http.Response, error) {
		calls++
		if r.URL.Host != legacy || r.Host != legacy || r.Context().Err() != nil {
			t.Fatal("wrong fallback or expired request")
		}
		return &http.Response{StatusCode: 200}, nil
	}))
	tr.timeout = 20 * time.Millisecond
	done := make(chan struct{})
	tr.lookup = func(ctx context.Context, _ string) ([]string, error) {
		lookups++
		defer close(done)
		<-ctx.Done()
		return nil, ctx.Err()
	}
	ctx, cancel := context.WithTimeout(context.Background(), time.Second)
	defer cancel()
	for _, path := range []string{"/launcher.json", "/windows/channel.json", "/windows/chunk"} {
		r, _ := http.NewRequestWithContext(ctx, "GET", Origin+path, nil)
		if _, err := tr.RoundTrip(r); err != nil {
			t.Fatal(err)
		}
	}
	<-done
	if lookups != 1 || calls != 3 {
		t.Fatal(lookups, calls)
	}
	cancel()
	r, _ := http.NewRequestWithContext(ctx, "GET", Origin+"/launcher.json", nil)
	if _, err := tr.RoundTrip(r); err == nil || calls != 3 {
		t.Fatal("cancelled request retried")
	}
}
func TestReachablePrimaryKeepsOrigin(t *testing.T) {
	tr := New(attempt(func(r *http.Request) (*http.Response, error) {
		if r.URL.Host != Host {
			t.Fatal("unexpected fallback")
		}
		return &http.Response{StatusCode: 404}, nil
	}))
	tr.lookup = func(context.Context, string) ([]string, error) { return []string{"127.0.0.1"}, nil }
	r, _ := http.NewRequest("GET", Origin+"/launcher.json", nil)
	if res, err := tr.RoundTrip(r); err != nil || res.StatusCode != 404 {
		t.Fatal("unexpected response")
	}
}
