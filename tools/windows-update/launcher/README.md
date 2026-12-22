# MOTERRAIN Launcher for Windows

The desktop shortcut opens a small per-user WPF application. The original game shortcut, if present, still starts the game directly. Point the launcher at the folder containing APEXGrandPrix.exe to adopt an existing copy. A fresh install uses the standard per-user game directory. The launcher never writes the game's roaming profile. Its own uninstaller removes the launcher and its shortcuts, leaving the game and saves in place.

## Desktop build

Run from this directory on Windows x64 with Go 1.22 or later, .NET Framework 4.8, FFmpeg and Inno Setup 6 installed.

```powershell
go test ./...
go vet ./...
.\build.ps1 -FFmpeg ffmpeg
powershell.exe -STA -NoProfile -File .\test-ui.ps1
```

The Win32 installer and its SHA-256 file are in build. The optional live tests require a **disposable** published game in build/patch-test. Set APEX_ISOLATED_GAME to the absolute path of that directory for the headless Go test. Run test-ui.ps1 with -Live to check the desktop UI against the published channel. Never use a real save directory for test runs.

## Play time

The Windows game has recorded foreground time since 2.2.7. Launcher 1.0.6 reads the total for this Windows user across pilot slots and game folders. Opening the launcher, downloading an update, loading a race, pausing, minimising and switching away do not add time. After five minutes without input or movement, counting stops until activity resumes. No historical time is estimated from mileage or records.

The game stores two alternating 8-byte little-endian millisecond totals in `user://playtime.0` and `user://playtime.1`, separate from cloud saves. The larger valid value wins. Checkpoints run every 15 active seconds, at minute boundaries and when play stops. Direct starts, graphics restarts and closing the launcher mid-session all use the same clock. Headless checks, editor runs and isolated local editions do not record play time. Use `tests/native_playtime_test.gd` for the clock and `test-ui.ps1` for the visible result.

## Update protocol

- One signed manifest covers a version, source revision, issue time, full binary, block index and optional patch. The trust anchor is the Ed25519 public key compiled into channel.go. The client never follows a redirect or executes a path from the manifest.
- A matching previous build uses the compressed delta. Other versions reuse existing content-defined blocks and fetch missing byte ranges with up to six workers. A clean install uses the same range downloader. A saved extent is rehashed before resuming. The final SHA-256 must match before the staged file replaces the EXE.
- Regular checks cache the local index by file length and timestamp. Use **Проверить файлы** for a fresh scan. Interrupted installations can resume. Allow space for a second copy, patch and filesystem overhead during updates.
- The helper shares the game mutex with the original Windows worker. Launching from the desktop app attaches the existing native session protocol instead of starting another updater. In-game updates are staged until the process exits.
- The installer has a signed channel. The main workflow embeds APEX_LAUNCHER_BUILD and packages the installer with the service files. Activation checks the source fingerprint to avoid unnecessary self-updates. Keep the display, assembly and Inno versions in sync. The offline signing tool is for recovery only. The launcher only offers an update when its build number increases. The channel signature is separate from Windows Authenticode.

## Distribution server

The read-only website uses the public windows-main GitHub release as the source of game packages. The timer checks for completed releases every 125 seconds. It never writes to the repository. No server credentials are required by the client. See tools/online/RELEASE.md for the activation gate.

On a new Linux host use Python 3.11+, cryptography, curl, systemd and an HTTPS server supporting byte ranges. Keep the unprivileged mirror's private signing key in a private state directory outside the web root. The key must correspond to the compiled public key. Preserve it securely across domain changes. Adapt the service template's BindPaths to the host's public windows directory, owned by the mirror user. Keep the landing page and installer read-only for that user. The Caddy example serves only the public files. The two images are the game's existing boot-wordmark.png and paddock-aurora.webp served as apex.png and aurora.webp.

The mirror downloads a new release into a private staging directory, checks labels and upstream hashes, and switches the signed channel file last. It retains the previous build and reserves 2200 MiB of disk headroom. It tries to reconstruct a matching delta before downloading the full binary. A missing, incomplete or corrupt upstream build leaves the published manifest unchanged. Run server/test_mirror.py with Python for isolated offline tests.

For a new domain serve both HTTPS names simultaneously. Update the compiled site in channel.go and the Caddy site label. Publish the higher launcher build on the old host as well as the new one. Keep the old URL working for clients that have not upgraded. The product name can change independently of the Inno AppId, game paths, signing key and profile.

## Windows publisher signing and public download checks

The Ed25519 key in the update client authenticates the release manifest. Windows Authenticode requires a separate public code-signing certificate. Treat a browser warning as an unresolved report until the vendor has classified the specific download.

1. Provision the release identity in the Windows build account's personal certificate store through a supported signing provider. Hosted runners do not have this identity by default. Keep the private key in its provider. Never put it in this repository.
2. On the provisioned Windows host run `./signing/build-signed.ps1 -Thumbprint <40-hex-public-thumbprint>`. This produces a separate candidate for review. Inno Setup signs the uninstaller and installer. SignTool checks the launcher, transfer client and installer using the Windows Authenticode policy and requires timestamping.
3. After the signing host and a clean installation have been verified, commit only the public thumbprint as `signing/publisher.sha1`. The release packager requires signing whenever this file exists. Missing credentials, an invalid identity or a signing failure stop packaging. The thumbprint selects the certificate. File and timestamp digests use SHA-256.
4. The Windows rollout check tests the public MOTERRAIN installer and legacy APEX path, including the checksum for each filename. For a read-only check from this directory run `$env:MOTERRAIN_CHECK_INSTALLER='1'` followed by `go test -count=1 -run '^TestPublicLauncherDownloads$' .`. Set `$env:MOTERRAIN_SERVICE_BUNDLE` to the matching services ZIP to check the published launcher source identity as well. A game-only release keeps the previous installer.
## MOTERRAIN 1.0.7 delivery

The signed Windows and setup channels remain on the existing origin. A
transfer can use the optional /windows/r2.json directory with short-lived
HTTPS GET links for exact hashes. When no matching R2 link exists, the
launcher tries the existing public Windows release asset directly. No
GitHub API or repository credentials are used. Invalid ranges, timeouts
and failed final verification fall back to the signed origin. Installer
downloads without R2 continue to use the origin. The block index stays there.

R2 requires an activated Standard subscription and a private
moterrain-releases bucket. Restrict its S3 key to that bucket. Only the
export worker reads /etc/moterrain-r2.env (root, 0600) with R2_ACCOUNT,
R2_ACCESS_KEY_ID and R2_SECRET_ACCESS_KEY. The moterrain-r2 user owns the
separate link directory. Install the two units and r2_publish.py, test
one publication and verify range reads before enabling the timer. The
worker stops adding files above 8 GB. This limit does not cover requests
or usage elsewhere in the account. No objects are automatically deleted.
Disable the timer and remove the public directory file to return to origin
and public assets. Never log query strings from download URLs.
