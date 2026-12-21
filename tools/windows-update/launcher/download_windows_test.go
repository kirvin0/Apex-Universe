package main

import (
	"archive/zip"
	"context"
	"crypto/ed25519"
	"crypto/rand"
	"encoding/json"
	"fmt"
	"io"
	"mime"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
	"time"
)

// Probe the actual public origin. A retry through the migration host could
// conceal a broken link on the website. Never execute a downloaded file.
func checkDownloads(ctx context.Context, ch channel, expected string) error {
	var meta struct {
		setup
		Launcher string
	}
	if err := ch.signed(ctx, "/launcher.json", &meta); err != nil {
		return fmt.Errorf("launcher manifest: %w", err)
	}
	if meta.Build <= 0 || meta.Size < 2 || meta.Size > 32<<20 || !hashRE.MatchString(meta.SHA) {
		return fmt.Errorf("invalid signed launcher metadata")
	}
	// A game-only update deliberately retains the last installer and its
	// reputation. Compare the source fingerprint rather than the game SHA.
	if expected != "" && meta.Launcher != expected {
		return fmt.Errorf("published launcher does not match the release bundle")
	}
	for _, name := range []string{"MOTERRAIN-Launcher.exe", "APEX-Launcher.exe"} {
		if err := checkDownload(ctx, ch, name, meta.setup); err != nil {
			return fmt.Errorf("%s: %w", name, err)
		}
	}
	return nil
}

func checkDownload(ctx context.Context, ch channel, name string, meta setup) error {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, ch.base+"/"+name, nil)
	if err != nil {
		return err
	}
	resp, err := ch.client.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK || resp.ContentLength != meta.Size {
		return fmt.Errorf("unexpected HTTP status %d or size %d", resp.StatusCode, resp.ContentLength)
	}
	disposition, params, err := mime.ParseMediaType(resp.Header.Get("Content-Disposition"))
	if err != nil || disposition != "attachment" || params["filename"] != name {
		return fmt.Errorf("invalid attachment filename")
	}
	media, _, err := mime.ParseMediaType(resp.Header.Get("Content-Type"))
	if err != nil || (media != "application/octet-stream" && media != "application/vnd.microsoft.portable-executable" && media != "application/x-msdownload") || !strings.EqualFold(resp.Header.Get("X-Content-Type-Options"), "nosniff") {
		return fmt.Errorf("invalid executable response headers")
	}
	data, err := io.ReadAll(io.LimitReader(resp.Body, meta.Size+1))
	if err != nil || int64(len(data)) != meta.Size || string(data[:2]) != "MZ" || sum(data) != meta.SHA {
		return fmt.Errorf("installer does not match signed manifest")
	}
	checksum, err := ch.read(ctx, "/"+name+".sha256", 0, 0, 0, 256)
	if err != nil || strings.TrimSpace(string(checksum)) != meta.SHA+"  "+name {
		return fmt.Errorf("invalid public checksum")
	}
	return nil
}

func bundleLauncher(path string) (string, error) {
	z, err := zip.OpenReader(path)
	if err != nil {
		return "", err
	}
	defer z.Close()
	file, err := z.Open("release.json")
	if err != nil {
		return "", err
	}
	defer file.Close()
	var release struct{ Launcher string }
	if err := json.NewDecoder(io.LimitReader(file, 4096)).Decode(&release); err != nil || !hashRE.MatchString(release.Launcher) {
		return "", fmt.Errorf("invalid bundle descriptor")
	}
	return release.Launcher, nil
}

func TestPublicLauncherDownloads(t *testing.T) {
	if os.Getenv("MOTERRAIN_CHECK_INSTALLER") != "1" {
		t.Skip("live website check")
	}
	var expected string
	if path := os.Getenv("MOTERRAIN_SERVICE_BUNDLE"); path != "" {
		var err error
		expected, err = bundleLauncher(path)
		ok(t, err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	defer cancel()
	ch := production()
	ch.client.Transport = http.DefaultTransport
	ok(t, checkDownloads(ctx, ch, expected))
}

func TestInstallerDownloadContract(t *testing.T) {
	pub, key, err := ed25519.GenerateKey(rand.Reader)
	ok(t, err)
	setupBytes := []byte("MZfixture")
	hash := sum(setupBytes)
	marker := sum([]byte("stable launcher sources"))
	payload, err := json.Marshal(map[string]any{"size": len(setupBytes), "build": 12, "sha": hash, "launcher": marker})
	ok(t, err)
	for _, fault := range []string{"ok", "signature", "stale", "filename", "mime", "sniff", "legacy", "public", "redirect", "checksum"} {
		t.Run(fault, func(t *testing.T) {
			srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				name := strings.TrimPrefix(r.URL.Path, "/")
				if name == "launcher.json" {
					sig := ed25519.Sign(key, payload)
					if fault == "signature" {
						sig[0] ^= 1
					}
					json.NewEncoder(w).Encode(map[string][]byte{"payload": payload, "signature": sig})
					return
				}
				if path, yes := strings.CutSuffix(name, ".sha256"); yes {
					if fault == "checksum" && path == "MOTERRAIN-Launcher.exe" {
						path = "other.exe"
					}
					fmt.Fprintf(w, "%s  %s\n", hash, path)
					return
				}
				if fault == "redirect" && name == "MOTERRAIN-Launcher.exe" {
					http.Redirect(w, r, "/APEX-Launcher.exe", 302)
					return
				}
				w.Header().Set("Content-Type", "application/octet-stream")
				w.Header().Set("Content-Disposition", "attachment; filename="+name)
				w.Header().Set("X-Content-Type-Options", "nosniff")
				switch fault {
				case "filename":
					w.Header().Set("Content-Disposition", "inline")
				case "mime":
					w.Header().Set("Content-Type", "text/html")
				case "sniff":
					w.Header().Del("X-Content-Type-Options")
				}
				if (fault == "public" && name == "MOTERRAIN-Launcher.exe") || (fault == "legacy" && name == "APEX-Launcher.exe") {
					w.Write([]byte("MZchanged"))
					return
				}
				w.Write(setupBytes)
			}))
			defer srv.Close()
			ch := channel{base: srv.URL, pub: pub, client: srv.Client()}
			ch.client.CheckRedirect = production().client.CheckRedirect
			want := marker
			if fault == "stale" {
				want = sum([]byte("another launcher"))
			}
			if err := checkDownloads(context.Background(), ch, want); (err == nil) != (fault == "ok") {
				t.Fatalf("unexpected result for %s: %v", fault, err)
			}
		})
	}
}
