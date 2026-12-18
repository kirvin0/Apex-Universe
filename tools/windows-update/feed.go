// Both the embedded Windows worker and APEX Launcher consume the signed
// APEX channel. Neither the manifest nor a redirect can supply a download URL.
package main

import (
	"context"
	"crypto/ed25519"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"regexp"
	"strconv"
	"strings"
	"time"

	"github.com/kirvin0/Apex-Universe/tools/windows-update/internal/delivery"
	"github.com/kirvin0/Apex-Universe/tools/windows-update/internal/delta"
)

const (
	origin     = delivery.Origin
	channelURL = origin + "/windows/channel.json"
	// The launcher pins the same Ed25519 verification key.
	channelKey = "LY6VkppHelaSWZb8T3zFemXq7U9tN82AEM5zQal6Vak="
	assetName  = "APEXGrandPrix.exe"
	indexName  = "APEXGrandPrix.blocks"
	patchName  = "APEXGrandPrix.delta"
)

var (
	revisionID     = regexp.MustCompile("^[a-f0-9]{40}$")
	digestID       = regexp.MustCompile("^[a-f0-9]{64}$")
	localVersionID = regexp.MustCompile("^[0-9]{1,5}([.][0-9]{1,5}){2,3}$")
	versionID      = regexp.MustCompile("^[0-9]{1,5}[.][0-9]{1,5}[.][0-9]{1,5}$")
	errNetwork     = errors.New("APEX update server unavailable")
	errPending     = errors.New("windows build not published")
	errIntegrity   = errors.New("unexpected build or digest")
	errLimited     = errors.New("APEX update rate limit")
)

type build struct {
	Revision, Version, Digest string
	Size                      int64
	IndexDigest, PatchDigest  string
	PatchSize                 int64
}

// Immutable paths keep the index, full file and delta together across a publish.
func (b build) asset(name string) string { return origin + "/windows/" + b.Digest + "/" + name }

type feed struct {
	client *http.Client
	pub    ed25519.PublicKey
}

func productionFeed() feed {
	key, err := base64.StdEncoding.DecodeString(channelKey)
	if err != nil || len(key) != ed25519.PublicKeySize {
		panic("invalid APEX channel key")
	}
	transport := http.DefaultTransport.(*http.Transport).Clone()
	transport.ResponseHeaderTimeout = 12 * time.Second
	return feed{client: &http.Client{Transport: delivery.Transport{Primary: transport}, CheckRedirect: rejectRedirect}, pub: key}
}
func rejectRedirect(*http.Request, []*http.Request) error { return errIntegrity }

func (f feed) get(ctx context.Context, url, interval string) (*http.Response, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", "MOTERRAIN-Windows")
	req.Header.Set("Cache-Control", "no-cache")
	req.Header.Set("Accept-Encoding", "identity")
	status := http.StatusOK
	if interval != "" {
		req.Header.Set("Range", interval)
		status = http.StatusPartialContent
	}
	// Retry transient opens only. Ranges have their own bounded retry policy.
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
	case http.StatusTooManyRequests:
		return nil, errLimited
	default:
		return nil, errNetwork
	}
}

func (f feed) check(ctx context.Context) (build, error) {
	ctx, cancel := context.WithTimeout(ctx, 12*time.Second)
	defer cancel()
	r, err := f.get(ctx, channelURL, "")
	if err != nil {
		return build{}, err
	}
	defer r.Body.Close()
	const maxManifest = 8192
	raw, err := io.ReadAll(io.LimitReader(r.Body, maxManifest+1))
	if err != nil {
		return build{}, errNetwork
	}
	var signed struct{ Payload, Signature []byte }
	if len(raw) > maxManifest || json.Unmarshal(raw, &signed) != nil ||
		len(f.pub) != ed25519.PublicKeySize || !ed25519.Verify(f.pub, signed.Payload, signed.Signature) {
		return build{}, errIntegrity
	}
	var release struct {
		Revision, Version, SHA, Index, Patch string
		Size, PatchSize, Issued              int64
	}
	if json.Unmarshal(signed.Payload, &release) != nil || !revisionID.MatchString(release.Revision) ||
		!versionID.MatchString(release.Version) || !digestID.MatchString(release.SHA) ||
		!digestID.MatchString(release.Index) || release.Size < 1_000_000 || release.Size > delta.MaxSize ||
		release.Issued <= 0 || release.PatchSize < 0 || release.PatchSize > delta.MaxSize ||
		(release.PatchSize > 0 && !digestID.MatchString(release.Patch)) || (release.PatchSize == 0 && release.Patch != "") {
		return build{}, errIntegrity
	}
	return build{Revision: release.Revision, Version: release.Version, Digest: release.SHA,
		Size: release.Size, IndexDigest: release.Index, PatchDigest: release.Patch, PatchSize: release.PatchSize}, nil
}

// CI can start a new EXE before the channel has switched. Identical version
// numbers with a different revision are valid hotfixes.
func (b build) olderThan(installed string) bool {
	if !localVersionID.MatchString(installed) {
		return false
	}
	have, next := strings.Split(installed, "."), strings.Split(b.Version, ".")
	if len(have) == 4 {
		next = append(next, "0")
	}
	for i, part := range next {
		x, _ := strconv.Atoi(part)
		y, _ := strconv.Atoi(have[i])
		if x != y {
			return x < y
		}
	}
	return false
}

func (f feed) plan(ctx context.Context, b build, game string) (*delta.Plan, error) {
	ctx, cancel := context.WithTimeout(ctx, 90*time.Second)
	defer cancel()
	r, err := f.get(ctx, b.asset(indexName), "")
	if err != nil {
		return nil, err
	}
	data, err := io.ReadAll(io.LimitReader(r.Body, int64(delta.MaxIndex)+1))
	r.Body.Close()
	if err != nil {
		return nil, errNetwork
	}
	if int64(len(data)) > int64(delta.MaxIndex) || fmt.Sprintf("%x", sha256.Sum256(data)) != b.IndexDigest {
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
