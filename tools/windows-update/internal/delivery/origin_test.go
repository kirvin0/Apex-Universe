package delivery

import (
	"errors"
	"net/http"
	"testing"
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
