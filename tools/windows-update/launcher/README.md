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
