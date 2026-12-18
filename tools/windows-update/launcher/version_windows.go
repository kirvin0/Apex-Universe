package main

import (
	"fmt"
	"strconv"
	"strings"
	"syscall"
	"unsafe"
)

// The EXE can be a newer local export even if the cached release is older.
// Ask Windows for the fixed numeric file version, without executing the file.
func fileVersion(path string) string {
	p, err := syscall.UTF16PtrFromString(path)
	if err != nil {
		return ""
	}
	dll := syscall.NewLazyDLL("version.dll")
	n, _, _ := dll.NewProc("GetFileVersionInfoSizeW").Call(uintptr(unsafe.Pointer(p)), 0)
	if n == 0 || n > 1<<20 {
		return ""
	}
	blob := make([]byte, n)
	ptr := unsafe.Pointer(&blob[0])
	ok, _, _ := dll.NewProc("GetFileVersionInfoW").Call(uintptr(unsafe.Pointer(p)), 0, n, uintptr(ptr))
	if ok == 0 {
		return ""
	}
	var fixed *[4]uint32
	var size uint32
	root, _ := syscall.UTF16PtrFromString("\\")
	ok, _, _ = dll.NewProc("VerQueryValueW").Call(uintptr(ptr), uintptr(unsafe.Pointer(root)), uintptr(unsafe.Pointer(&fixed)), uintptr(unsafe.Pointer(&size)))
	if ok == 0 || size < 16 || fixed == nil || fixed[0] != 0xFEEF04BD {
		return ""
	}
	return fmt.Sprintf("%d.%d.%d.%d", fixed[2]>>16, fixed[2]&65535, fixed[3]>>16, fixed[3]&65535)
}

func older(offer, local string) bool {
	parse := func(s string) (v [4]int, ok bool) {
		parts := strings.Split(s, ".")
		if len(parts) < 3 || len(parts) > 4 {
			return
		}
		for i, s := range parts {
			n, err := strconv.Atoi(s)
			if err != nil || n < 0 || n > 99999 {
				return
			}
			v[i] = n
		}
		return v, true
	}
	a, ok := parse(offer)
	b, valid := parse(local)
	if !ok || !valid {
		return false
	}
	for i, n := range a {
		if n != b[i] {
			return n < b[i]
		}
	}
	return false
}
