package delta

import (
	"bytes"
	"math/rand"
	"testing"
)

func TestReorderedAndShifted(t *testing.T) {
	src := make([]byte, 8<<20)
	rand.New(rand.NewSource(3)).Read(src)
	for _, n := range []int{1, 8192, 65535, 65536, 65537, len(src)} {
		old, err := Scan(bytes.NewReader(src[:n]))
		if err != nil {
			t.Fatal(err)
		}
		idx, err := Decode(old.Encode())
		if err != nil || idx.Digest != old.Digest || idx.Compare(old).Missing != 0 {
			t.Fatal(n, err)
		}
	}
	target := bytes.Join([][]byte{src[2<<20:], src[:2<<20], src[3<<20 : 4<<20]}, []byte("APEX"))
	local, _ := Scan(bytes.NewReader(src))
	idx, _ := Scan(bytes.NewReader(target))
	plan := idx.Compare(local)
	var out bytes.Buffer
	for _, r := range plan.Runs {
		if r.To != int64(out.Len()) {
			t.Fatal("gap")
		}
		if r.From < 0 {
			out.Write(target[r.To : r.To+r.Size])
		} else {
			out.Write(src[r.From : r.From+r.Size])
		}
	}
	if !bytes.Equal(out.Bytes(), target) || plan.Missing > 500000 {
		t.Fatal(plan.Missing)
	}
}
func TestRejectBadIndex(t *testing.T) {
	idx, _ := Scan(bytes.NewReader(make([]byte, 100000)))
	encoded := idx.Encode()
	for _, n := range []int{0, 1, headerSize, headerSize + 1, len(encoded) - 1} {
		if _, err := Decode(encoded[:n]); err == nil {
			t.Fatal("accepted truncated index")
		}
	}
	for _, offset := range []int{0, 8, headerSize, headerSize + 3} {
		b := bytes.Clone(encoded)
		b[offset] ^= 1
		if _, err := Decode(b); err == nil {
			t.Fatal("accepted invalid index", offset)
		}
	}
}
