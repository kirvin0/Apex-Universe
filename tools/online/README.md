# MOTERRAIN native online

## In-car radio

Each driver controls their own station, volume and off switch. Each channel
loops its seven local files on an independent UTC schedule. Elapsed milliseconds
modulo the channel duration give the song and playhead, even when nobody was
listening. Joining, switching hosts and reconnecting leave the schedule intact.
Only solo playback offers manual track skipping and resumes from a local cursor.

The receiver anchors UTC to monotonic ticks using the welcome timestamp and
matching pong samples corrected for half the measured round trip. It rejects
latency spikes. Three consecutive samples must agree before it trims the rate
by at most 0.3%. Only persistent errors above 240 ms cause a faded seek, with
a 1.5 s cooldown. Solo playback always runs at normal speed. On the original dedicated
service without timestamps, the client queries the public relay with an
anonymous ping. Until a time sample arrives it uses the local UTC clock.
Current clients never transmit station, audio or song messages and ignore legacy
organiser broadcasts. Update all clients for the same behaviour.

Run three native clients against local test instances from the repository root.
Set RELAY to the loopback /ws URL and AUTHORITY to the loopback /online/race URL.

```sh
project=games/apex-grand-prix-godot
test=res://scripts/network/tests/test_radio.gd
"$GODOT_EXE" --headless --path "$project" --script "$test" -- "$RELAY" valley
"$GODOT_EXE" --headless --path "$project" --script "$test" -- "$RELAY" race
"$GODOT_EXE" --headless --path "$project" --script "$test" -- "$AUTHORITY" authority
```

## Dedicated races (2.2.10)

Automatic circuit and drag rooms prefer the TLS endpoint /online/race.
The organiser controls the grid, pause and restart. All drivers run local
prediction and send controls. The isolated headless Godot instance runs
NativeRace at 60 physics steps per second and sends snapshots at 30 Hz.
Only that instance resolves car contact, AI, timing and standings. The first
remaining connection takes over room controls on departure. A reconnect
returns to the original authority for up to 18 seconds. A crashed process
cannot transfer an in-flight race to Render. New rooms can fall back to the
legacy relays. Valley convoys and explicit relay overrides keep their own flow.

The initial server budget is four rooms, 24 active or reserved cars and
40 sockets. The executable runs on loopback behind the TLS gateway. Build
with `python -B tools/online/authority/package.py <staging-directory>`.
Use the Linux 4.7.2 binary, run `--headless --import` in the unpacked project
as an unprivileged user before switching the current directory and restarting
moterrain-race.service while empty. This service is deployed independently
of the legacy Python relay bundle. Rebuild on vehicle, track or protocol changes.
Run `python -B tools/online/authority/test_pair.py` with GODOT_EXE set.
Run the same game client script test_authority.gd with `-- auto` to test TLS.

## Blackstone Valley (2.2.11)

The two WSS relays also run the Valley motion service. A fresh managed
room negotiates `drive: 1` in hello/welcome alongside the existing terrain
bank. Older clients need an update to enter these rooms. A legacy host
or a legacy custom endpoint still uses the original pose route.

The owner of each car runs the tyre, drivetrain and terrain simulation.
Drivers send the resulting wheel pose and motion directly to the room.
The server checks sequence, velocity, travel and admission, advances a
bounded predictor and resolves car pairs in the XZ plane at 60 Hz. This
is a shared motion and contact model, not a second Godot terrain world
or a complete anti-cheat simulation. The organiser handles invitations,
seating and challenges. Promoting a driver preserves the motion clock.

Full snapshots at 30 Hz replace pending stale snapshots. Each impacted
driver separately receives the numbered impulse and eases out penetration.
Clients acknowledge the event in their next drive packet. Spawn overlap,
paused, stale or tipped cars, separated elevations and non-contact trials
are excluded. No steering input waits for a network round trip.

Run `python -B games/apex-grand-prix-godot/scripts/network/tests/test_relay.py --motion`
with GODOT_EXE set. This drives three native sessions over WebSockets with
a 500 ms organiser stall and a controlled rear impact between two guests.

## Legacy race fallback and Valley transport

The two WSS endpoints in `scripts/network/relay_pool.gd` run independent
apex-v1 room registries. A healthy race has one relay and one host. The game
never sends driving inputs to a second server in parallel.

- The host probes both over TLS and ranks three round trips by median plus
  a quarter of the range. A close result favours the dedicated relay by 9 ms.
  The first warm route waits at most 650 ms for a comparison.
- Guests use the invitation code. They try a second relay when the first has
  no host. A manual address pins the connection for local or custom servers.
- Reconnects try the last good relay first. If unavailable, the host reopens
  the invitation on the other relay. Guests search again. Seats can return
  for 18 seconds during racing. Cold starts can take longer. There is no
  live replication between providers.
- In a native 2.0.7 room, every pilot negotiates handoff on entry. Only a
  pilot seated by the host is eligible. When the leader leaves, the relay
  promotes the first connected eligible pilot in join order, keeping the
  invite, the remaining sockets and the terrain bank. On an unexpected
  disconnect the old leader has 2.5 seconds to reconnect after detection.
  A former leader returning later rejoins as a guest.
- From 2.0.8, guests on automatic routes also check the backup during that
  window in case only the leader lost the first route. They switch only on
  a verified welcome tied to that leader and invite. A different game with
  the same code does not qualify. Manual server overrides stay pinned.
- Only the last human sees the deletion warning. Staying keeps the same
  session. An explicit last departure removes the room immediately. All
  pilots need to update and start a fresh room for these guarantees.
  Legacy rooms keep their old protocol.
- In Blackstone Valley the room keeps the current ground for every pilot
  (including drivers who left), without an age or distance cutoff. A welcome
  with `terrainHistory: "room"` signals the paged room history. Each client
  receives nearby cells on demand. Driving away only moves the visible
  window. Repeated tyre passes still change the ground. The room keeps a
  compact index, 24 decoded pages and a compressed temporary SQLite file.
  On disk pressure the relay requests retries instead of erasing old ruts.
  Leave at least 512 MiB of free space for other services.
- The Valley convoy ID is independent of the invite and of the private
  resume key. Only the same trip can carry over local terrain caches. The
  driver restores absolute samples they own near their current position
  at most one page per normal terrain send, for up to 2048 tracked pages.
  Distant tracks or those of departed drivers may be missing on a fresh relay.

## Dedicated service

Package `relay.py` with `server.py`, `qr.py` and `valley_ground.py` from
`games/apex-grand-prix` at the same revision. Keep these files outside the
web root. The unit runs the Python standard-library service on loopback.
Include the Caddy fragment before the site's fallback handler. Keep existing
launcher and website routes intact. The status route reports the protocol.
Only a WebSocket handshake followed by an application pong proves readiness.

Check the active socket count before a restart. Validate the proxy config
before a graceful reload. To roll back, first leave the other WSS route
available, drain the dedicated service, remove the two proxy paths and stop
the dedicated unit. Do not remove the download site or change the launcher.

## Reproducible checks

Set `GODOT_EXE` to the Godot console or editor executable. Run these from
the imported `games/apex-grand-prix-godot` project.

```text
python -B scripts/network/tests/test_dual_relay.py
python -B scripts/network/tests/test_dual_relay.py ui
godot --headless --path . --script res://scripts/network/tests/test_handoff.gd -- live
python -B scripts/network/tests/test_relay_recovery.py
python -B scripts/network/tests/test_relay.py
godot --headless --path . --script res://scripts/network/tests/test_dual_relay.gd -- live
```

Only the loopback test stops processes, limited to its two child relays.
The live smoke test uses temporary private rooms on both public endpoints.
