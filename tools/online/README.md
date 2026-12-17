# APEX native online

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
  for 18 seconds during racing. Cold starts can take longer. The host's
  game must remain open. There is no live replication between providers.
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
python -B scripts/network/tests/test_relay_recovery.py
python -B scripts/network/tests/test_relay.py
godot --headless --path . --script res://scripts/network/tests/test_dual_relay.gd -- live
```

Only the loopback test stops processes, limited to its two child relays.
The live smoke test uses temporary private rooms on both public endpoints.
