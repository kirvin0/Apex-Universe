package main

import (
	"os"
	"path/filepath"
	"testing"
)

func TestExplicitRendererRestart(t *testing.T) {
	folder := t.TempDir()
	path := filepath.Join(folder, "renderer-restart")
	if renderRestart(folder, 75) {
		t.Fatal("exit alone is not consent to restart")
	}
	for _, request := range []string{"renderer", "other", "", "renderer --bad-argument"} {
		if err := os.WriteFile(path, []byte(request), 0600); err != nil {
			t.Fatal(err)
		}
		for _, code := range []int{0, 1, 75, 78, -1} {
			want := request == "renderer" && code == 75
			if renderRestart(folder, code) != want {
				t.Fatalf("request %q and code %d", request, code)
			}
		}
	}
}
