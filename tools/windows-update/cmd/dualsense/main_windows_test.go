package main

import (
	"bytes"
	"encoding/binary"
	"hash/crc32"
	"io"
	"os"
	"syscall"
	"testing"
	"time"
)

func TestReports(t *testing.T) {
	usb := report(48, 0, command{2, 5, 0, 19})
	if usb[0] != 2 || usb[1] != 12 || usb[11] != 0x21 || usb[22] != 0x26 || usb[31] != 19 || usb[12] != 0xfc || usb[13] != 3 || usb[17] != 0x08 {
		t.Fatalf("USB zones %x", usb)
	}
	bt := report(78, 3, command{2, 5, 0, 19})
	if bt[0] != 0x31 || bt[1] != 0x30 || bt[2] != 0x10 || !bytes.Equal(bt[3:50], usb[1:]) || binary.LittleEndian.Uint32(bt[74:]) != crc32.ChecksumIEEE(append([]byte{0xa2}, bt[:74]...)) {
		t.Fatal("BT framing")
	}
	off := report(48, 0, command{})
	if off[11] != 5 || off[22] != 5 || off[1] != 12 {
		t.Fatal("reset")
	}
}
func TestReset(t *testing.T) {
	for _, stalled := range []bool{false, true} {
		r, w := io.Pipe()
		go func() {
			w.Write([]byte{2, 4, 0, 0, 2, 4, 0, 0})
			if !stalled {
				w.Close()
			}
		}()
		var writes []command
		var status bytes.Buffer
		serve(r, func(c command) bool { writes = append(writes, c); return true }, &status, 100*time.Millisecond)
		r.Close()
		w.Close()
		if len(writes) != 2 || writes[0] != (command{2, 4, 0, 0}) || writes[1] != (command{}) || status.Len() != 1 {
			t.Fatal(stalled, writes)
		}
	}
}
func TestHardware(t *testing.T) {
	if os.Getenv("MOTERRAIN_TEST_DUALSENSE") != "1" {
		t.Skip("requires one connected DualSense")
	}
	p := connect()
	if p == nil {
		t.Fatal("no unique controller")
	}
	defer syscall.CloseHandle(p.h)
	defer func() {
		if !p.write(command{}) {
			t.Fatal("reset failed")
		}
		t.Log("reset OK")
	}()
	t.Log("report length", p.length)
	for i, c := range []command{{2, 0, 0, 0}, {0, 3, 0, 0}, {2, 2, 14, 19}, {}} {
		if !p.write(c) {
			t.Fatal(c)
		}
		t.Log("accepted", c)
		time.Sleep(180 * time.Millisecond)
		if p.length == 48 {
			// Only the two trigger mode nibbles of a fresh USB report.
			hid.NewProc("HidD_FlushQueue").Call(uintptr(p.h))
			result := make(chan int, 1)
			go func() {
				var b [64]byte
				var n uint32
				if syscall.ReadFile(p.h, b[:], &n, nil) != nil || n < 49 || b[0] != 1 {
					result <- -1
					return
				}
				result <- int(b[48])
			}()
			select {
			case mode := <-result:
				t.Logf("USB reported trigger modes %#02x", mode)
				if mode != []int{0x01, 0x10, 0x33, 0x00}[i] {
					t.Errorf("mode mismatch for %v", c)
				}
			case <-time.After(300 * time.Millisecond):
				t.Fatal("USB trigger readback timeout")
			}
		}
	}
}
