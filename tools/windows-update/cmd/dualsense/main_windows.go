// Standalone trigger output for the Windows game. Only accepts four bounded
// values over its parent's stdin. No input polling, device pairing or settings.
package main

import (
	"encoding/binary"
	"hash/crc32"
	"io"
	"os"
	"strings"
	"syscall"
	"time"
	"unsafe"
)

var (
	hid   = syscall.NewLazyDLL("hid.dll")
	setup = syscall.NewLazyDLL("setupapi.dll")
)

type devInterface struct {
	size     uint32
	class    syscall.GUID
	flags    uint32
	reserved uintptr
}

type attributes struct {
	size                     uint32
	vendor, product, version uint16
}

type pad struct {
	h        syscall.Handle
	length   int
	sequence byte
}

func inspect(h syscall.Handle) int {
	var a attributes
	a.size = uint32(unsafe.Sizeof(a))
	ok, _, _ := hid.NewProc("HidD_GetAttributes").Call(uintptr(h), uintptr(unsafe.Pointer(&a)))
	if ok == 0 || a.vendor != 0x054c || (a.product != 0x0ce6 && a.product != 0x0df2) {
		return 0
	}
	var data uintptr
	ok, _, _ = hid.NewProc("HidD_GetPreparsedData").Call(uintptr(h), uintptr(unsafe.Pointer(&data)))
	if ok == 0 {
		return 0
	}
	defer hid.NewProc("HidD_FreePreparsedData").Call(data)
	var caps [64]uint16
	status, _, _ := hid.NewProc("HidP_GetCaps").Call(data, uintptr(unsafe.Pointer(&caps[0])))
	if status != 0x110000 || caps[0] != 5 || caps[1] != 1 {
		return 0
	}
	switch caps[3] {
	case 48, 63, 64, 78:
		return int(caps[3])
	}
	return 0
}

func connect() *pad {
	var guid syscall.GUID
	hid.NewProc("HidD_GetHidGuid").Call(uintptr(unsafe.Pointer(&guid)))
	set, _, _ := setup.NewProc("SetupDiGetClassDevsW").Call(uintptr(unsafe.Pointer(&guid)), 0, 0, 0x12)
	if set == uintptr(syscall.InvalidHandle) {
		return nil
	}
	defer setup.NewProc("SetupDiDestroyDeviceInfoList").Call(set)
	enum := setup.NewProc("SetupDiEnumDeviceInterfaces")
	detail := setup.NewProc("SetupDiGetDeviceInterfaceDetailW")
	var found *pad
	for index := uintptr(0); ; index++ {
		var item devInterface
		item.size = uint32(unsafe.Sizeof(item))
		ok, _, _ := enum.Call(set, 0, uintptr(unsafe.Pointer(&guid)), index, uintptr(unsafe.Pointer(&item)))
		if ok == 0 {
			break
		}
		var buf [2048]uint16
		buf[0] = 8
		if unsafe.Sizeof(index) == 4 {
			buf[0] = 6
		}
		ok, _, _ = detail.Call(set, uintptr(unsafe.Pointer(&item)), uintptr(unsafe.Pointer(&buf[0])), unsafe.Sizeof(buf), 0, 0)
		if ok == 0 {
			continue
		}
		path := strings.ToLower(syscall.UTF16ToString(buf[2:]))
		if !strings.Contains(path, "vid_054c&pid_0ce6") && !strings.Contains(path, "vid_054c&pid_0df2") && !strings.Contains(path, "vid&0002054c_pid&0ce6") && !strings.Contains(path, "vid&0002054c_pid&0df2") {
			continue
		}
		h, err := syscall.CreateFile(&buf[2], syscall.GENERIC_WRITE|syscall.GENERIC_READ, syscall.FILE_SHARE_READ|syscall.FILE_SHARE_WRITE, nil, syscall.OPEN_EXISTING, 0, 0)
		if err != nil {
			continue
		}
		n := inspect(h)
		if n == 0 {
			syscall.CloseHandle(h)
			continue
		}
		if found != nil { // Do not guess which physical controller owns the active SDL slot.
			syscall.CloseHandle(h)
			syscall.CloseHandle(found.h)
			return nil
		}
		found = &pad{h: h, length: n}
	}
	return found
}

// DualSense ten-zone Feedback / Vibration. Leave initial travel free.
// See https://github.com/MysteriousJ/Joystick-Input-Examples#playstation-5-controllers
func effect(out []byte, force, hz byte) {
	if force == 0 {
		out[0] = 0x05
		return
	}
	force = min(force, byte(5))
	out[0] = 0x21
	if hz != 0 {
		out[0] = 0x26
		out[9] = min(hz, byte(32))
	}
	var profile uint32
	for i := 2; i < 10; i++ {
		level := 1 + (int(force)-1)*(i-2)/7
		if hz != 0 {
			level = int(force)
		}
		profile |= uint32(level-1) << (3 * i)
	}
	binary.LittleEndian.PutUint16(out[1:], 0x3fc)
	binary.LittleEndian.PutUint32(out[3:], profile)
}

type command [4]byte // throttle strength, brake strength, throttle Hz, brake Hz

func report(length int, seq byte, c command) []byte {
	b := make([]byte, length)
	offset := 1
	b[0] = 0x02
	if length == 78 {
		b[0], b[1], b[2] = 0x31, seq<<4, 0x10
		offset = 3
	}
	b[offset] = 0x0c // only right and left trigger effects, never audio/LEDs/rumble
	effect(b[offset+10:], c[0], c[2])
	effect(b[offset+21:], c[1], c[3])
	if length == 78 {
		binary.LittleEndian.PutUint32(b[74:], crc32.ChecksumIEEE(append([]byte{0xa2}, b[:74]...)))
	}
	return b
}

func (p *pad) write(c command) bool {
	b := report(p.length, p.sequence, c)
	p.sequence++
	var n uint32
	return syscall.WriteFile(p.h, b, &n, nil) == nil && int(n) == len(b)
}

func serve(in io.Reader, output func(command) bool, status io.Writer, timeout time.Duration) {
	defer output(command{})
	incoming := make(chan command)
	done := make(chan struct{})
	defer close(done)
	go func() {
		defer close(incoming)
		for {
			var c command
			if _, err := io.ReadFull(in, c[:]); err != nil {
				return
			}
			select {
			case incoming <- c:
			case <-done:
				return
			}
		}
	}()
	var last command
	active := false
	watchdog := time.NewTimer(timeout)
	defer watchdog.Stop()
	for {
		select {
		case c, ok := <-incoming:
			if !ok {
				return
			}
			if !watchdog.Stop() {
				<-watchdog.C
			}
			watchdog.Reset(timeout)
			if !active || last != c {
				if !output(c) {
					return
				}
				if !active {
					status.Write([]byte{1})
				}
				last = c
				active = true
			}
		case <-watchdog.C:
			return
		}
	}
}

func main() {
	p := connect()
	if p == nil {
		return
	}
	defer syscall.CloseHandle(p.h)
	serve(os.Stdin, p.write, os.Stdout, 900*time.Millisecond)
}
