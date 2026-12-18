package main

import "testing"

func TestVersionGuard(t *testing.T) {
	for _, c := range []struct {
		offer, local string
		want         bool
	}{
		{"2.0.10", "2.0.10.8", true}, {"2.0.11", "2.0.10.8", false}, {"2.0.11", "2.0.11.0", false},
		{"2.0.11", "2.1.0", true}, {"2.0.11", "2.0.11", false}, {"2.0.11", "", false},
	} {
		if older(c.offer, c.local) != c.want {
			t.Error(c)
		}
	}
}
