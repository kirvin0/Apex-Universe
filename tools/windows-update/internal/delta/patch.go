package delta

import (
	"compress/gzip"
	"io"
)

// The usual one-version update uses one compressed stream, in target order.
// The stream has no filenames, offsets or lengths of its own. The verified
// index and the local scan determine exactly how many bytes may be written.
func (p *Plan) Pack(game io.ReaderAt, out io.Writer) error {
	z := gzip.NewWriter(out)
	for _, r := range p.Runs {
		if r.From >= 0 {
			continue
		}
		if _, err := io.CopyN(z, io.NewSectionReader(game, r.To, r.Size), r.Size); err != nil {
			return err
		}
	}
	return z.Close()
}

func (p *Plan) Apply(patch io.Reader, dst io.WriterAt) error {
	z, err := gzip.NewReader(patch)
	if err != nil {
		return err
	}
	defer z.Close()
	for _, r := range p.Runs {
		if r.From >= 0 {
			continue
		}
		if _, err = io.CopyN(io.NewOffsetWriter(dst, r.To), z, r.Size); err != nil {
			return err
		}
	}
	var extra [1]byte
	if n, err := z.Read(extra[:]); n != 0 || err != io.EOF {
		return invalid
	}
	return nil
}
