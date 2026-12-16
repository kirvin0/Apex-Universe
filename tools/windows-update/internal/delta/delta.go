// Package delta describes a release with content-defined chunks. Both the
// build job and client use the same boundaries, independent of file offsets.
package delta

import (
	"bufio"
	"bytes"
	"crypto/sha256"
	"encoding/binary"
	"errors"
	"io"
)

const (
	magic      = "APXBLK01"
	minChunk   = 8 << 10
	maxChunk   = 64 << 10
	MaxSize    = 2 << 30
	headerSize = len(magic) + 8 + 2*sha256.Size
	recordSize = 4 + sha256.Size
	MaxIndex   = headerSize + recordSize*(MaxSize/minChunk)
)

type chunk struct {
	Size uint32
	Sum  [sha256.Size]byte
}

type Index struct {
	Size   int64
	Digest [sha256.Size]byte
	Base   [sha256.Size]byte // Optional prepacked patch source.
	chunks []chunk
}

var invalid = errors.New("invalid block index")

// A deterministic Gear hash selects boundaries only. SHA-256 identifies data.
// Changes to the table or boundaries require a new magic/version.
var gear = func() (t [256]uint64) {
	var x uint64
	for i := range t {
		x += 0x9e3779b97f4a7c15
		z := (x ^ (x >> 30)) * 0xbf58476d1ce4e5b9
		z = (z ^ (z >> 27)) * 0x94d049bb133111eb
		t[i] = z ^ (z >> 31)
	}
	return
}()

func boundary(data []byte) int {
	var h uint64
	for i := minChunk; i < len(data); i++ {
		h = h<<1 + gear[data[i]]
		if h&0x3fff == 0 {
			return i + 1
		}
	}
	return len(data)
}

func Scan(r io.Reader) (*Index, error) {
	idx := new(Index)
	hash := sha256.New()
	input := bufio.NewReaderSize(r, maxChunk)
	for {
		data, err := input.Peek(maxChunk)
		if err != nil && err != io.EOF {
			return nil, err
		}
		if len(data) == 0 {
			break
		}
		n := boundary(data)
		idx.Size += int64(n)
		if idx.Size > MaxSize {
			return nil, invalid
		}
		hash.Write(data[:n])
		idx.chunks = append(idx.chunks, chunk{uint32(n), sha256.Sum256(data[:n])})
		input.Discard(n)
	}
	if idx.Size == 0 {
		return nil, invalid
	}
	copy(idx.Digest[:], hash.Sum(nil))
	return idx, nil
}

func (idx *Index) Encode() []byte {
	data := make([]byte, headerSize+recordSize*len(idx.chunks))
	copy(data, magic)
	binary.LittleEndian.PutUint64(data[len(magic):], uint64(idx.Size))
	copy(data[headerSize-2*sha256.Size:], idx.Base[:])
	copy(data[headerSize-sha256.Size:], idx.Digest[:])
	p := data[headerSize:]
	for _, c := range idx.chunks {
		binary.LittleEndian.PutUint32(p, c.Size)
		copy(p[4:], c.Sum[:])
		p = p[recordSize:]
	}
	return data
}

func Decode(data []byte) (*Index, error) {
	if len(data) <= headerSize || len(data) > MaxIndex || (len(data)-headerSize)%recordSize != 0 || !bytes.HasPrefix(data, []byte(magic)) {
		return nil, invalid
	}
	idx := &Index{Size: int64(binary.LittleEndian.Uint64(data[len(magic):]))}
	if idx.Size <= 0 || idx.Size > MaxSize {
		return nil, invalid
	}
	copy(idx.Base[:], data[headerSize-2*sha256.Size:headerSize-sha256.Size])
	copy(idx.Digest[:], data[headerSize-sha256.Size:headerSize])
	var size int64
	for p := data[headerSize:]; len(p) > 0; p = p[recordSize:] {
		c := chunk{Size: binary.LittleEndian.Uint32(p)}
		if c.Size == 0 || c.Size > maxChunk || (c.Size < minChunk && len(p) > recordSize) {
			return nil, invalid
		}
		copy(c.Sum[:], p[4:recordSize])
		idx.chunks = append(idx.chunks, c)
		size += int64(c.Size)
	}
	if size != idx.Size {
		return nil, invalid
	}
	return idx, nil
}

// A negative From means the exact target interval must come from GitHub.
type Run struct{ To, From, Size int64 }
type Plan struct {
	Missing     int64
	MatchesBase bool
	Runs        []Run
}

func (target *Index) Compare(local *Index) *Plan {
	offsets := make(map[chunk]int64, len(local.chunks))
	var from, to int64
	for _, c := range local.chunks {
		offsets[c] = from
		from += int64(c.Size)
	}
	p := &Plan{MatchesBase: local.Digest == target.Base}
	for _, c := range target.chunks {
		n := int64(c.Size)
		pos, ok := offsets[c]
		if !ok {
			pos = -1
			p.Missing += n
		}
		if k := len(p.Runs); k > 0 {
			prev := &p.Runs[k-1]
			if (pos < 0 && prev.From < 0) || (prev.From >= 0 && prev.From+prev.Size == pos) {
				prev.Size += n
				to += n
				continue
			}
		}
		p.Runs = append(p.Runs, Run{to, pos, n})
		to += n
	}
	return p
}
