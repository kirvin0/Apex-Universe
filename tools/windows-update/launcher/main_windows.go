package main

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
	"syscall"
	"time"
	"unsafe"
)

var (
	kernel      = syscall.NewLazyDLL("kernel32.dll")
	createMutex = kernel.NewProc("CreateMutexW")
	freeBytes   = kernel.NewProc("GetDiskFreeSpaceExW")
	stagingRE   = regexp.MustCompile("^[.]apex-[0-9a-f]{64}[.]part([.]patch)?([.]resume)?$")
)

func decodeDigest(s string) (v [32]byte) { d, _ := hex.DecodeString(s); copy(v[:], d); return }
func diskFree(dir string) (uint64, error) {
	path, e := syscall.UTF16PtrFromString(dir)
	if e != nil {
		return 0, e
	}
	var n uint64
	ok, _, err := freeBytes.Call(uintptr(unsafe.Pointer(path)), uintptr(unsafe.Pointer(&n)), 0, 0)
	if ok == 0 {
		return 0, err
	}
	return n, nil
}
func linked(path string) bool {
	h, err := os.Open(path)
	if err != nil {
		return true
	}
	defer h.Close()
	var info syscall.ByHandleFileInformation
	return syscall.GetFileInformationByHandle(syscall.Handle(h.Fd()), &info) != nil || info.NumberOfLinks > 1
}
func lock(game string) (func(), error) {
	// Share the exclusion with the worker embedded in older Windows games.
	name, _ := syscall.UTF16PtrFromString(fmt.Sprintf("Local\\APEXMain-%x", sha256.Sum256([]byte(strings.ToLower(game)))))
	h, _, err := createMutex.Call(0, 0, uintptr(unsafe.Pointer(name)))
	closeHandle := func() { syscall.CloseHandle(syscall.Handle(h)) }
	if h == 0 {
		return nil, err
	}
	if err == syscall.ERROR_ALREADY_EXISTS {
		closeHandle()
		return nil, busy
	}
	return closeHandle, nil
}
func message(err error) string {
	switch {
	case errors.Is(err, invalid):
		return "invalid"
	case errors.Is(err, offline):
		return "offline"
	case errors.Is(err, space), errors.Is(err, syscall.Errno(112)):
		return "space"
	case errors.Is(err, busy), errors.Is(err, syscall.Errno(32)), errors.Is(err, changed):
		return "busy"
	case errors.Is(err, os.ErrPermission):
		return "readonly"
	case errors.Is(err, context.Canceled):
		return "paused"
	}
	return "failed"
}

// Use the existing Godot session protocol so launching here never wakes a second
// updater. The native menu may check and stage while playing, but activation waits
// until the process has exited. A request never contains paths or command lines.
func (a *app) play(args ...string) error {
	for {
		dir := filepath.Dir(a.game)
		if !exists(a.game) {
			return os.ErrNotExist
		}
		id := make([]byte, 16)
		if _, err := rand.Read(id); err != nil {
			return err
		}
		name := "apex-session-" + hex.EncodeToString(id)
		folder := filepath.Join(dir, name)
		if err := os.Mkdir(folder, 0700); err != nil {
			return err
		}
		restart, err := a.playOnce(dir, folder, name, args)
		// Recovery is one initial launch only. A deliberate restart from the
		// settings page must be free to select Vulkan or Direct3D again.
		if len(args) > 0 && args[0] == "--rendering-method" {
			args = nil
		}
		for _, f := range []string{"state.json", "request.txt", "request.txt.tmp", "restart", "restart.tmp", "renderer-restart", "renderer-restart.tmp"} {
			_ = os.Remove(filepath.Join(folder, f))
		}
		_ = os.Remove(folder)
		if !restart || err != nil {
			return err
		}
	}
}
func (a *app) playOnce(dir, folder, name string, args []string) (bool, error) {
	prev := a.notify
	defer func() { a.notify = prev }()
	var lastErr error
	a.notify = func(s status) {
		raw, _ := json.Marshal(s)
		lastErr = atomicWrite(filepath.Join(folder, "state.json"), raw)
	}
	rec := a.cached()
	a.running = rec.Revision
	a.emit("checking", 0, 0)
	if lastErr != nil {
		return false, lastErr
	}
	cmd := exec.Command(a.game, append(args, "--", "--apex-session="+name, "--render-launcher=transfer")...)
	cmd.Dir = dir
	if err := cmd.Start(); err != nil {
		return false, err
	}
	prev(status{State: "playing"})
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	go func() { _ = cmd.Wait(); cancel() }()
	attempt := func(action string) bool {
		raw, p, err := a.plan(ctx, false)
		if err != nil {
			a.emit(message(err), 0, 0)
			return false
		}
		if raw == nil {
			return false
		}
		if action != "install" {
			a.emit("available", 0, p.network)
			return false
		}
		if err = a.prepare(ctx, raw, p); err != nil {
			a.emit(message(err), 0, 0)
			return false
		}
		a.emit("ready", p.network, p.network)
		return true
	}
	ready := attempt("check")
	ticker := time.NewTicker(450 * time.Millisecond)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			// A crash or unsupported driver must never cause a restart loop.
			switchAPI := cmd.ProcessState != nil && renderRestart(folder, cmd.ProcessState.ExitCode())
			if !ready {
				return switchAPI, nil
			}
			// Don't trust a staged file left writable throughout a long running race.
			h, err := fileHash(a.part())
			if err != nil || h != a.rel.SHA {
				return false, invalid
			}
			restart := switchAPI || exists(filepath.Join(folder, "restart"))
			if err = a.activate(); err != nil {
				return false, err
			}
			return restart, nil
		case <-ticker.C:
			if ready {
				continue
			}
			path := filepath.Join(folder, "request.txt")
			if data, e := os.ReadFile(path); e == nil && os.Remove(path) == nil {
				ready = attempt(string(data))
			}
		}
	}
}
func renderRestart(dir string, code int) bool {
	if code != 75 {
		return false
	}
	data, err := os.ReadFile(filepath.Join(dir, "renderer-restart"))
	return err == nil && string(data) == "renderer"
}

func execute() int {
	if len(os.Args) != 3 {
		return 2
	}
	action := os.Args[1]
	dir, err := filepath.Abs(os.Args[2])
	if err != nil || !filepath.IsAbs(os.Args[2]) || filepath.Dir(dir) == dir {
		return 2
	}
	game := filepath.Join(dir, gameName)
	home := os.Getenv("LOCALAPPDATA")
	if !filepath.IsAbs(home) {
		return 2
	}
	cache := filepath.Join(home, "APEX Launcher", "cache", sum([]byte(strings.ToLower(game)))[:20])
	a := app{game: game, cache: cache, channel: production(), notify: func(s status) { _ = json.NewEncoder(os.Stdout).Encode(s) }}
	if err = os.MkdirAll(cache, 0700); err != nil {
		a.emit(message(err), 0, 0)
		return 1
	}
	if action == "self-check" || action == "self-update" {
		n, err := a.channel.updater(context.Background(), filepath.Dir(cache), action == "self-update")
		if err != nil {
			a.emit(message(err), 0, 0)
			return 1
		}
		if n > appBuild {
			a.emit("upgrade", 0, 0)
		} else {
			a.emit("current", 0, 0)
		}
		return 0
	}
	release, err := lock(game)
	if err == nil {
		defer release()
		switch action {
		case "check", "sync", "repair":
			ctx, cancel := context.WithCancel(context.Background())
			defer cancel()
			// A single byte requests pause. Closing a parent pipe stops staging safely.
			if st, e := os.Stdin.Stat(); e == nil && st.Mode()&os.ModeNamedPipe != 0 {
				go func() { _, _ = io.ReadFull(os.Stdin, make([]byte, 1)); cancel() }()
			}
			err = a.run(ctx, action)
		case "play":
			err = a.play()
		case "play-gl":
			err = a.play("--rendering-method", "gl_compatibility", "--rendering-driver", "opengl3")
		default:
			return 2
		}
	}
	if err != nil {
		a.emit(message(err), 0, 0)
		return 1
	}
	return 0
}
func main() { os.Exit(execute()) }
