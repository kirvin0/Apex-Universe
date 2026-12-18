package main

import "testing"

func TestLocalDeveloperVersion(t *testing.T) {
	if !(build{Version: "2.0.10"}).olderThan("2.0.10.8") || (build{Version: "2.0.11"}).olderThan("2.0.10.8") || (build{Version: "2.0.11"}).olderThan("2.0.11.0") {
		t.Fatal("version precedence")
	}
}
