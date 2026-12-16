package main

import (
	"fmt"
	"os"

	"github.com/kirvin0/Apex-Universe/tools/windows-update/internal/delta"
)

func must(err error) {
	if err != nil {
		panic(err)
	}
}

func main() {
	if len(os.Args) != 3 && len(os.Args) != 5 {
		panic("usage: apex-index EXE OUTPUT.blocks [PREVIOUS.blocks OUTPUT.delta]")
	}
	file, err := os.Open(os.Args[1])
	must(err)
	defer file.Close()
	idx, err := delta.Scan(file)
	must(err)
	if len(os.Args) == 5 {
		buf, err := os.ReadFile(os.Args[3])
		must(err)
		old, err := delta.Decode(buf)
		must(err)
		idx.Base = old.Digest
		p := idx.Compare(old)
		patch, err := os.Create(os.Args[4])
		must(err)
		must(p.Pack(file, patch))
		must(patch.Close())
		info, err := os.Stat(os.Args[4])
		must(err)
		ranges := 0
		for _, r := range p.Runs {
			if r.From < 0 {
				ranges++
			}
		}
		fmt.Printf("From %x: reuse %d, missing %d (%d ranges), compressed %d bytes\n", idx.Base, idx.Size-p.Missing, p.Missing, ranges, info.Size())
	}
	data := idx.Encode()
	must(os.WriteFile(os.Args[2], data, 0644))
	fmt.Printf("Game %d bytes, SHA256 %x, index %d bytes\n", idx.Size, idx.Digest, len(data))
}
