// The game never executes a command or a URL supplied by the feed. Both
// endpoints and the Windows asset name belong to the compiled application.
package main

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"regexp"
	"strings"
	"time"
)

const (
	repo      = "kirvin0/Apex-Universe"
	api       = "https://api.github.com/repos/" + repo
	assetName = "APEXGrandPrix.exe"
	assetURL  = "https://github.com/" + repo + "/releases/download/windows-main/" + assetName
	maxSize   = 2 << 30
)

var (
	revisionID   = regexp.MustCompile("^[a-f0-9]{40}$")
	digestID     = regexp.MustCompile("^[a-f0-9]{64}$")
	label        = regexp.MustCompile("^main ([a-f0-9]{40}) ([0-9]{1,5}[.][0-9]{1,5}[.][0-9]{1,5})$")
	errNetwork   = errors.New("github unavailable")
	errPending   = errors.New("windows build not published")
	errIntegrity = errors.New("unexpected build or digest")
	errLimited   = errors.New("github rate limit")
)

type build struct {
	Revision, Version, Digest string
	Size                      int64
}

func allowedRedirect(req *http.Request, via []*http.Request) error {
	host := req.URL.Hostname()
	if len(via) > 6 || req.URL.Scheme != "https" || req.URL.User != nil ||
		!(host == "github.com" || host == "api.github.com" || strings.HasSuffix(host, ".githubusercontent.com")) {
		return errIntegrity
	}
	return nil
}

type feed struct{ client *http.Client }

func (f feed) get(ctx context.Context, url string) (*http.Response, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", "APEX-Grand-Prix-Windows")
	req.Header.Set("Cache-Control", "no-cache")
	req.Header.Set("Accept-Encoding", "identity")
	response, err := f.client.Do(req)
	if err != nil {
		return nil, fmt.Errorf("%w: %v", errNetwork, err)
	}
	if response.StatusCode == http.StatusOK {
		return response, nil
	}
	response.Body.Close()
	switch response.StatusCode {
	case http.StatusNotFound:
		return nil, errPending
	case http.StatusForbidden, http.StatusTooManyRequests:
		return nil, errLimited
	default:
		return nil, errNetwork
	}
}

func (f feed) metadata(ctx context.Context, endpoint string, out any) error {
	ctx, cancel := context.WithTimeout(ctx, 15*time.Second)
	defer cancel()
	r, err := f.get(ctx, api+endpoint)
	if err != nil {
		return err
	}
	defer r.Body.Close()
	if json.NewDecoder(io.LimitReader(r.Body, 1<<20)).Decode(out) != nil {
		return errIntegrity
	}
	return nil
}

func (f feed) check(ctx context.Context, current string) (build, error) {
	var ref struct{ Object struct{ SHA string } }
	if err := f.metadata(ctx, "/git/ref/heads/main", &ref); err != nil {
		return build{}, err
	}
	head := ref.Object.SHA
	if !revisionID.MatchString(head) {
		return build{}, errIntegrity
	}
	b := build{Revision: head}
	if current == head {
		return b, nil
	}
	// Only a successful CI export for the exact main tip is eligible.
	// A prerelease left over from the previous push must never be installed.
	var release struct {
		Draft, Prerelease bool
		Assets            []struct {
			Name, Label, State, Digest string
			Size                       int64
		}
	}
	if err := f.metadata(ctx, "/releases/tags/windows-main", &release); err != nil {
		return b, err
	}
	if release.Draft || !release.Prerelease {
		return b, errIntegrity
	}
	for _, a := range release.Assets {
		if a.Name != assetName || a.State != "uploaded" {
			continue
		}
		parts := label.FindStringSubmatch(a.Label)
		if parts == nil {
			return b, errIntegrity
		}
		if parts[1] != head {
			return b, errPending
		}
		hash, ok := strings.CutPrefix(a.Digest, "sha256:")
		if !ok || !digestID.MatchString(hash) || a.Size < 1_000_000 || a.Size > maxSize {
			return b, errIntegrity
		}
		b.Version, b.Size, b.Digest = parts[2], a.Size, hash
		return b, nil
	}
	return b, errPending
}

// Stage on the volume of the running EXE. Hash the stream while writing
// and reject partial responses, oversized responses and HTML error pages.
func (f feed) download(ctx context.Context, b build, file *os.File, progress func(int)) error {
	ctx, cancel := context.WithTimeout(ctx, 45*time.Minute)
	defer cancel()
	r, err := f.get(ctx, assetURL)
	if err != nil {
		return err
	}
	defer r.Body.Close()
	if r.ContentLength >= 0 && r.ContentLength != b.Size {
		return errIntegrity
	}
	hash := sha256.New()
	output := io.MultiWriter(file, hash)
	var header [2]byte
	if _, err = io.ReadFull(r.Body, header[:]); err != nil || string(header[:]) != "MZ" {
		return errIntegrity
	}
	if _, err = output.Write(header[:]); err != nil {
		return err
	}
	buf := make([]byte, 256*1024)
	count, percent := int64(2), 0
	idle := time.AfterFunc(55*time.Second, cancel)
	defer idle.Stop()
	for {
		n, readErr := r.Body.Read(buf)
		if n > 0 {
			idle.Reset(55 * time.Second)
			count += int64(n)
			if count > b.Size {
				return errIntegrity
			}
			if _, err = output.Write(buf[:n]); err != nil {
				return err
			}
			next := int(count * 100 / b.Size)
			if next > percent && next < 100 {
				progress(next)
				percent = next
			}
		}
		if readErr == io.EOF {
			break
		}
		if readErr != nil {
			return errNetwork
		}
	}
	if count != b.Size || hex.EncodeToString(hash.Sum(nil)) != b.Digest {
		return errIntegrity
	}
	return file.Sync()
}

func verify(path string, b build) error {
	file, err := os.Open(path)
	if err != nil {
		return err
	}
	defer file.Close()
	hash := sha256.New()
	n, err := io.Copy(hash, io.LimitReader(file, b.Size+1))
	if err != nil || n != b.Size || hex.EncodeToString(hash.Sum(nil)) != b.Digest {
		return errIntegrity
	}
	return nil
}
