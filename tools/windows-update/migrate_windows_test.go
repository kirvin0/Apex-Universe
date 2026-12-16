//go:build migration

package main

import (
	"crypto/sha256"
	"fmt"
	"os"
	"path/filepath"
	"syscall"
	"testing"
)

func TestMigrationOnlyMatchesKnownGameAndHonorsLock(t *testing.T) {
	path := filepath.Join(t.TempDir(), assetName)
	game := make([]byte, 1<<20)
	if err := os.WriteFile(path, game, 0600); err != nil {
		t.Fatal(err)
	}
	if oldRevision(path) != "" {
		t.Fatal("unknown file accepted")
	}
	sum := fmt.Sprintf("%x", sha256.Sum256(game))
	previous[sum] = oldID
	defer delete(previous, sum)
	if oldRevision(path) != oldID {
		t.Fatal("known game rejected")
	}
	lock := lockGame(path)
	if lock == 0 {
		t.Fatal("lock unavailable")
	}
	defer syscall.CloseHandle(lock)
	if lockGame(path) != 0 {
		t.Fatal("allowed simultaneous upgrade")
	}
}
