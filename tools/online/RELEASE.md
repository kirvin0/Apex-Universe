# Release 2.0.11 and later

Submit tested changes to main. One Windows job runs at a time. If both developers
push while a build is running, the verified build may still ship, followed by
the newest queued commit. The publishing job checks Git ancestry before upload
and again before promotion, rejecting downgrades and unrelated branches. The Windows workflow builds the game, launcher and
an allowlisted service archive at the same commit. Render follows main. The VPS
timer verifies the archive against the published asset digest and signs a local
deployment request. The installed controller checks the code fingerprint and a
WebSocket pong on Render before replacing changed service code. Active WebSocket
connections defer relay replacement until the next timer pass. A failed local
probe restores the prior service files. A separate mirror pass then advertises
the game. The publishing job checks the public endpoints and both signed feeds.

A pending rollout may outlast the job if players are still connected. Inspect the
active rooms and timer result before retrying. Do not restart a working room.
Controller and proxy changes are administrator operations, never executed from
the release archive. The controller runs only the two installed systemd units.
The game and signed launcher are served by the VPS. Render hosts rooms only.

## Pilot saves

A pilot or guest can enable a personal cloud slot under Profiles > Cloud. Copy
the secret access code to link a new local pilot on another device. Keep this
code private. Names are local aliases. The code is a bearer credential and is not
part of file exports. Device settings stay local. The active save remains usable
offline. Local saves are compared on a short timer, remote revisions are polled
every 25 seconds. During a race, saved changes are sent in the background at most once every
45 seconds. The client compresses them off the main thread. In-memory race
state is never uploaded. The menu sends remaining changes normally. A remote
career is applied at home or in the main menu, never to an active race. Concurrent
edits require a choice. The last replaced local save is before-cloud.json in that
pilot's directory. The VPS keeps three recent revisions in a private SQLite
database. Back up the service state separately from the ephemeral relay files.

Run Python on tools/online/test_cloud.py and tools/online/run_cloud_test.py
with a Godot executable path for the second command. Run the mirror and activation
tests with Python 3.11+ and cryptography. Each uses disposable state.
