package main

import (
	"os"
	"path/filepath"
	"testing"
)

func TestWindowsReplaceAndRecover(t *testing.T) {
	folder := filepath.Join(t.TempDir(), "APEX Grand Prix — тест")
	if err := os.Mkdir(folder, 0700); err != nil {
		t.Fatal(err)
	}
	game, next, previous := filepath.Join(folder, assetName), filepath.Join(folder, "new.tmp"), filepath.Join(folder, "old.tmp")
	if err := os.WriteFile(game, []byte("v1"), 0600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(next, []byte("v2"), 0600); err != nil {
		t.Fatal(err)
	}
	if err := swap(game, next, previous); err != nil {
		t.Fatal(err)
	}
	now, _ := os.ReadFile(game)
	old, _ := os.ReadFile(previous)
	if string(now) != "v2" || string(old) != "v1" {
		t.Fatal("incorrect Windows replacement")
	}
	if err := swap(game, previous, next); err != nil {
		t.Fatal(err)
	}
	restored, _ := os.ReadFile(game)
	if string(restored) != "v1" {
		t.Fatal("rollback failed")
	}
}
