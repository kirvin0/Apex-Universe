// A short-lived native worker embedded in the Windows export. There is no
// command interpreter, elevated installer, scheduled task or resident service.
package main

import (
	"context"
	"crypto/sha256"
	"fmt"
	"net/http"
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
	imagePath   = kernel.NewProc("QueryFullProcessImageNameW")
	replaceFile = kernel.NewProc("ReplaceFileW")
	mutex       = kernel.NewProc("CreateMutexW")
	sessionID   = regexp.MustCompile("^apex-session-[a-f0-9]{32}$")
)

// The target is always the image of the live parent, never a path passed
// in a command line, an update manifest or a local request.
func parent() (syscall.Handle, string) {
	const synchronizeAndQuery = 0x100000 | 0x1000
	pid := os.Getppid()
	if pid <= 0 {
		return 0, ""
	}
	h, err := syscall.OpenProcess(synchronizeAndQuery, false, uint32(pid))
	if err != nil {
		return 0, ""
	}
	buf := make([]uint16, 32768)
	n := uint32(len(buf))
	ok, _, _ := imagePath.Call(uintptr(h), 0, uintptr(unsafe.Pointer(&buf[0])), uintptr(unsafe.Pointer(&n)))
	name := syscall.UTF16ToString(buf[:n])
	if ok == 0 || !filepath.IsAbs(name) || !strings.EqualFold(filepath.Ext(name), ".exe") ||
		!strings.HasPrefix(strings.ToLower(filepath.Base(name)), "apexgrandprix") {
		syscall.CloseHandle(h)
		return 0, ""
	}
	return h, name
}

func swap(game, next, backup string) error {
	a, err := syscall.UTF16PtrFromString(game)
	if err != nil {
		return err
	}
	b, err := syscall.UTF16PtrFromString(next)
	if err != nil {
		return err
	}
	c, err := syscall.UTF16PtrFromString(backup)
	if err != nil {
		return err
	}
	for i := 0; i < 15; i++ {
		ok, _, e := replaceFile.Call(uintptr(unsafe.Pointer(a)), uintptr(unsafe.Pointer(b)), uintptr(unsafe.Pointer(c)), 0, 0, 0)
		if ok != 0 {
			return nil
		}
		err = e
		if e != syscall.Errno(32) && e != syscall.Errno(33) {
			break
		}
		time.Sleep(150 * time.Millisecond)
	}
	return err
}

func launch(game string) error {
	cmd := exec.Command(game)
	cmd.Dir = filepath.Dir(game)
	if err := cmd.Start(); err != nil {
		return err
	}
	cmd.Process.Release()
	return nil
}

func updateFeed() feed {
	transport := http.DefaultTransport.(*http.Transport).Clone()
	transport.ResponseHeaderTimeout = 25 * time.Second
	return feed{client: &http.Client{Transport: transport, CheckRedirect: allowedRedirect}}
}

func lockGame(game string) syscall.Handle {
	name, _ := syscall.UTF16PtrFromString(fmt.Sprintf("Local\\APEXMain-%x", sha256.Sum256([]byte(strings.ToLower(game)))))
	lock, _, why := mutex.Call(0, 0, uintptr(unsafe.Pointer(name)))
	if lock != 0 && why == syscall.ERROR_ALREADY_EXISTS {
		syscall.CloseHandle(syscall.Handle(lock))
		return 0
	}
	return syscall.Handle(lock)
}

func runWorker() {
	if len(os.Args) != 3 || !sessionID.MatchString(os.Args[1]) || !revisionID.MatchString(os.Args[2]) {
		return
	}
	exe, err := os.Executable()
	if err != nil {
		return
	}
	s := &session{folder: filepath.Join(filepath.Dir(exe), os.Args[1]), current: os.Args[2],
		feed: updateFeed()}
	h, game := parent()
	if h == 0 {
		s.publish("failed", 0)
		return
	}
	defer syscall.CloseHandle(h)
	s.game = game
	identity, err := os.Stat(game)
	if err != nil {
		s.publish("failed", 0)
		return
	}
	lock := lockGame(game)
	if lock == 0 {
		s.publish("busy", 0)
		return
	}
	defer syscall.CloseHandle(lock)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	exited := make(chan bool, 1)
	go func() {
		state, err := syscall.WaitForSingleObject(h, syscall.INFINITE)
		exited <- err == nil && state == syscall.WAIT_OBJECT_0
		cancel()
	}()
	restart, err := s.run(ctx)
	if err != nil {
		return
	}
	defer os.RemoveAll(s.folder)
	if s.candidate == "" {
		return
	}
	defer os.Remove(s.candidate)
	if !<-exited {
		return
	}
	now, err := os.Stat(game)
	if err != nil || !os.SameFile(identity, now) {
		return
	}
	if err = s.activate(restart, swap, launch); err != nil {
		os.WriteFile(s.failureMarker(), []byte("failed"), 0600)
		if restart {
			launch(game)
		}
	}
}
