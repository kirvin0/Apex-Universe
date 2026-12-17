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

	"github.com/kirvin0/Apex-Universe/tools/windows-update/internal/delta"
)

const (
	repo      = "kirvin0/Apex-Universe"
	api       = "https://api.github.com/repos/" + repo
	assetName = "APEXGrandPrix.exe"
	indexName = "APEXGrandPrix.blocks"
	patchName = "APEXGrandPrix.delta"
	channel   = "https://github.com/" + repo + "/releases/download/windows-main/"
	assetURL  = channel + assetName
	indexURL  = channel + indexName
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
	Size, IndexSize           int64
	IndexDigest, PatchDigest  string
	PatchSize                 int64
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

func (f feed) get(ctx context.Context, url, interval string) (*http.Response, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", "APEX-Grand-Prix-Windows")
	req.Header.Set("Cache-Control", "no-cache")
	req.Header.Set("Accept-Encoding", "identity")
	status := http.StatusOK
	if interval != "" {
		req.Header.Set("Range", interval)
		status = http.StatusPartialContent
	}
	// The first TLS exchange can time out on either GitHub or its asset
	// redirect. Retry idempotent opens within the caller's deadline. Ranged
	// pieces already have their own budget, and no response bytes have been
	// applied yet. Never retry denied redirects, rate limits or invalid data.
	var response *http.Response
	for attempt := 0; ; attempt++ {
		if ctx.Err() != nil {
			return nil, errNetwork
		}
		response, err = f.client.Do(req.Clone(ctx))
		if errors.Is(err, errIntegrity) {
			return nil, errIntegrity
		}
		if err == nil && response.StatusCode != http.StatusBadGateway &&
			response.StatusCode != http.StatusServiceUnavailable && response.StatusCode != http.StatusGatewayTimeout {
			break
		}
		if err == nil {
			response.Body.Close()
		}
		if interval != "" || attempt >= 2 {
			return nil, errNetwork
		}
		select {
		case <-ctx.Done():
			return nil, errNetwork
		case <-time.After(time.Duration(attempt+1) * 350 * time.Millisecond):
		}
	}
	if response.StatusCode == status {
		return response, nil
	}
	response.Body.Close()
	switch response.StatusCode {
	case http.StatusOK, http.StatusPartialContent, http.StatusRequestedRangeNotSatisfiable:
		return nil, errIntegrity
	case http.StatusNotFound:
		return nil, errPending
	case http.StatusForbidden, http.StatusTooManyRequests:
		return nil, errLimited
	default:
		return nil, errNetwork
	}
}

func (f feed) metadata(ctx context.Context, endpoint string, out any) error {
	ctx, cancel := context.WithTimeout(ctx, 40*time.Second)
	defer cancel()
	r, err := f.get(ctx, api+endpoint, "")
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
		if (a.Name != assetName && a.Name != indexName && a.Name != patchName) || a.State != "uploaded" {
			continue
		}
		parts := label.FindStringSubmatch(a.Label)
		if parts == nil {
			return b, errIntegrity
		}
		if parts[1] != head && a.Name == patchName {
			continue
		}
		if parts[1] != head {
			return b, errPending
		}
		hash, ok := strings.CutPrefix(a.Digest, "sha256:")
		if !ok || !digestID.MatchString(hash) || (b.Version != "" && b.Version != parts[2]) {
			return b, errIntegrity
		}
		b.Version = parts[2]
		if a.Name == patchName {
			if a.Size <= 0 || a.Size > delta.MaxSize || b.PatchSize != 0 {
				return b, errIntegrity
			}
			b.PatchSize, b.PatchDigest = a.Size, hash
		} else if a.Name == assetName {
			if a.Size < 1_000_000 || a.Size > delta.MaxSize || b.Size != 0 {
				return b, errIntegrity
			}
			b.Size, b.Digest = a.Size, hash
		} else {
			if a.Size < 1 || a.Size > int64(delta.MaxIndex) || b.IndexSize != 0 {
				return b, errIntegrity
			}
			b.IndexSize, b.IndexDigest = a.Size, hash
		}
	}
	if b.Size == 0 || b.IndexSize == 0 {
		return b, errPending
	}
	return b, nil
}

func (f feed) plan(ctx context.Context, b build, game string) (*delta.Plan, error) {
	ctx, cancel := context.WithTimeout(ctx, 90*time.Second)
	defer cancel()
	r, err := f.get(ctx, indexURL, "")
	if err != nil {
		return nil, err
	}
	data, err := io.ReadAll(io.LimitReader(r.Body, b.IndexSize+1))
	r.Body.Close()
	if err != nil {
		return nil, errNetwork
	}
	if int64(len(data)) != b.IndexSize || fmt.Sprintf("%x", sha256.Sum256(data)) != b.IndexDigest {
		return nil, errIntegrity
	}
	target, err := delta.Decode(data)
	if err != nil || target.Size != b.Size || fmt.Sprintf("%x", target.Digest) != b.Digest {
		return nil, errIntegrity
	}
	file, err := os.Open(game)
	if err != nil {
		return nil, err
	}
	defer file.Close()
	local, err := delta.Scan(file)
	if err != nil {
		return nil, err
	}
	return target.Compare(local), ctx.Err()
}

func verify(path string, b build) error {
	file, err := os.Open(path)
	if err != nil {
		return err
	}
	defer file.Close()
	var header [2]byte
	if _, err := file.ReadAt(header[:], 0); err != nil || string(header[:]) != "MZ" {
		return errIntegrity
	}
	hash := sha256.New()
	n, err := io.Copy(hash, io.LimitReader(file, b.Size+1))
	if err != nil || n != b.Size || hex.EncodeToString(hash.Sum(nil)) != b.Digest {
		return errIntegrity
	}
	return nil
}
