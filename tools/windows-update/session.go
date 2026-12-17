package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"time"

	"github.com/kirvin0/Apex-Universe/tools/windows-update/internal/delta"
)

type report struct {
	State     string `json:"state"`
	Running   string `json:"running"`
	Revision  string `json:"revision"`
	Version   string `json:"version"`
	Timestamp int64  `json:"timestamp"`
	Percent   int    `json:"percent"`
	Bytes     int64  `json:"bytes"`
	FullBytes int64  `json:"full_bytes"`
}

type session struct {
	feed                  feed
	folder, game, current string
	runningVersion        string
	offered               build
	plan                  *delta.Plan
	candidate             string
	state                 string
	notify                func(report)
}

func (s *session) publish(phase string, percent int) error {
	msg := report{State: phase, Running: s.current[:8], Revision: s.offered.Revision, Version: s.offered.Version, Timestamp: time.Now().Unix(), Percent: percent, FullBytes: s.offered.Size}
	if s.plan != nil {
		msg.Bytes = s.downloadSize()
	}
	data, err := json.Marshal(msg)
	if err != nil {
		return err
	}
	tmp := filepath.Join(s.folder, "state.tmp")
	if err = os.WriteFile(tmp, data, 0600); err != nil {
		return err
	}
	// Godot may briefly have the previous status open on Windows.
	for i := 0; i < 12; i++ {
		err = os.Rename(tmp, filepath.Join(s.folder, "state.json"))
		if err == nil {
			s.state = phase
			if s.notify != nil {
				s.notify(msg)
			}
			return nil
		}
		time.Sleep(25 * time.Millisecond)
	}
	return err
}

func failure(err error) string {
	switch {
	case errors.Is(err, errPending):
		return "pending"
	case errors.Is(err, errLimited):
		return "limited"
	case errors.Is(err, errNetwork):
		return "offline"
	case errors.Is(err, errIntegrity):
		return "invalid"
	case errors.Is(err, os.ErrPermission):
		return "readonly"
	default:
		return "failed"
	}
}

func (s *session) stage(ctx context.Context) error {
	file, err := os.CreateTemp(filepath.Dir(s.game), ".apex-update-*.tmp")
	if err != nil {
		return err
	}
	path := file.Name()
	defer func() {
		if s.candidate != path {
			os.Remove(path)
		}
	}()
	s.publish("building", 0)
	err = s.assemble(ctx, file)
	closeErr := file.Close()
	if err != nil {
		return err
	}
	if closeErr != nil {
		return closeErr
	}
	if err = ctx.Err(); err != nil {
		return err
	}
	s.publish("verifying", 100)
	if err = verify(path, s.offered); err != nil {
		return err
	}
	s.candidate = path
	return nil
}

func (s *session) refresh(ctx context.Context, install bool) {
	previous := s.offered
	next, err := s.feed.check(ctx)
	if err == nil && next.olderThan(s.runningVersion) {
		err = errPending
	}
	if previous != next || err != nil {
		s.plan = nil
	}
	s.offered = next
	if err != nil {
		s.publish(failure(err), 0)
		return
	}
	if next.Revision == s.current {
		s.publish("current", 0)
		return
	}
	if s.plan == nil {
		s.publish("scanning", 0)
		s.plan, err = s.feed.plan(ctx, next, s.game)
		if err != nil {
			s.plan = nil
			s.publish(failure(err), 0)
			return
		}
		install = false
	}
	// If the channel changed between the check and the click, request a new
	// confirmation for the new bytes instead of silently changing builds.
	if !install || previous != next {
		s.publish("available", 0)
		return
	}
	if err = s.stage(ctx); err != nil {
		s.publish(failure(err), 0)
		return
	}
	s.publish("ready", 100)
}

// An idle game makes no periodic network requests. The UI sends only check,
// install and a final restart marker. No path or program is read from the UI.
func (s *session) run(ctx context.Context) (bool, error) {
	if err := s.publish("checking", 0); err != nil {
		return false, err
	}
	if os.Remove(s.failureMarker()) == nil {
		s.publish("activation_failed", 0)
	} else {
		s.refresh(ctx, false)
	}
	request := filepath.Join(s.folder, "request.txt")
	tick := time.NewTicker(350 * time.Millisecond)
	defer tick.Stop()
	for {
		select {
		case <-ctx.Done():
			_, err := os.Stat(filepath.Join(s.folder, "restart"))
			return s.state == "ready" && err == nil, nil
		case <-tick.C:
			if s.candidate != "" {
				continue
			}
			data, err := os.ReadFile(request)
			if err != nil {
				continue
			}
			install := string(data) == "install" && s.state == "available"
			if err = s.publish("checking", 0); err != nil {
				return false, err
			}
			if os.Remove(request) != nil {
				continue
			}
			if !install && string(data) != "check" {
				s.publish("failed", 0)
				continue
			}
			s.refresh(ctx, install)
		}
	}
}

// Replace only after the original process has exited. Keep the previous
// file until Windows has accepted the new process on an explicit restart.
func (s *session) activate(restart bool, swap func(string, string, string) error, start func(string) error) error {
	backup := s.candidate + ".previous"
	err := verify(s.candidate, s.offered)
	if err == nil {
		err = swap(s.game, s.candidate, backup)
	}
	if err != nil {
		// ReplaceFileW can leave the original under its backup name.
		if _, statErr := os.Stat(s.game); os.IsNotExist(statErr) {
			os.Rename(backup, s.game)
		}
		return err
	}
	if restart {
		if err = start(s.game); err != nil {
			if restore := swap(s.game, backup, s.candidate); restore != nil {
				return fmt.Errorf("relaunch: %w, rollback: %v", err, restore)
			}
			return err
		}
	}
	os.Remove(backup)
	return nil
}

func (s *session) failureMarker() string {
	return filepath.Join(filepath.Dir(s.folder), "update-failed-"+s.current)
}
