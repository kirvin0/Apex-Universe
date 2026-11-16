# Native Grand Prix implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Port the full existing Apex Grand Prix to a verified native Godot game with improved car/venue graphics and the supplied garage design.

**Architecture:** Content exported from the browser source is immutable. Native domain, driving and presentation modules consume it; domain transactions own persistent progression. Asset generation is repeatable and separate from runtime rendering.

**Tech Stack:** Godot 4.7.2, GDScript, Blender 4.5.16 Python, Node.js content/asset exporters, glTF 2.0, existing Python WebSocket relay.

**Spec:** `docs/superpowers/specs/2026-11-16-native-grand-prix-design.md`

## Global constraints

- Native rendering/gameplay, no embedded browser; preserve both browser games.
- All ten cars, four maps, five leagues/15 events, four package and seven component types.
- Source +Y up/+Z nose and SI units; retain exact track geometry.
- Use the supplied dark/cream garage image as UI authority; no neon accents or unnecessary panels.
- Do not claim full parity from a runnable scene; keep evidence and remaining work explicit.

## Review focus

- Repeated finish/restart/import must not duplicate money or erase an existing save.
- Frame stalls, off-road recovery, camera switches and repeated scene changes must stay finite and release owned GPU resources.
- EVs, locked/unsupported parts, descending gear ratios and parc-ferme must keep their restrictions.
- Free driving and engineering practice must have their distinct rewards and statistics.
- All content, textures/audio, cockpit details and font licenses must remain present in an exported executable.

## Tasks

- [ ] 1. Content export and source fixtures: `tools/godot-data/`, `data/catalog.json`; validate counts, finite arrays and exact evaluated source values.
- [ ] 2. Native domain: `scripts/domain/`, `tests/domain/`; profile atomic persistence/import, career/program/daily transactions, ownership, setup/inspection and saved setups. Source fixtures and corrupt/repeat cases.
- [ ] 3. Native simulation: `scripts/driving/`, its tests; fixed 60 Hz, custom tyre dynamics, drivetrain/thermal/EV/aero, AI, gates, circuit/drag/practice, snapshots/results and pause/respawn. Finite and source numerical regressions.
- [ ] 4. Full asset pipeline: `tools/godot-assets/`, `assets/`; ten unique cars/interiors, all mechanical assemblies and four tracks, named moving parts, material/UV preservation and surface improvements. Validate imports/counts/rendered output.
- [ ] 5. Native shell/garage: project/main, `scripts/presentation/`; faithful navigation/garage/carousel, live 3D showroom, all car selection/purchases/paint/cameras, home and preparation. Match reference and verify input/focus.
- [ ] 6. Career/results/settings: all event/program/profile views, progress animation, rewards, HUD/pause/end states, persistent graphics/audio/input settings. Actual race-to-save loop and repeated reward regression.
- [ ] 7. Engineering: native workshop controls/catalog, per-car/section views, bench cycles/live controls/heat/motion, session weekend/qualification/inspection/parc locks, telemetry/history/graphs. Verify stock/changed/hot/EV and real practice.
- [ ] 8. Native audio/network/transfer: original recording buses, server-protocol lobby/host/client state, validated legacy save/settings transfer. Verify two local clients, stale input and reconnect; offline requires no server.
- [ ] 9. Optimize and deliver: release export/desktop launcher, Full HD representative load, repeated resource transitions, both browser suites, native suite, independent review and complete parity matrix; publish verified Git commit and remote hash.

## Progress ledger

2026-11-16: source main synchronized at 27fbf01. Inventory confirms the required scope and disabled browser online UI. Parallel ownership assigned to domain, driving, and assets; root owns content, native presentation, integration and verification. Shared main workflow follows repository AGENTS.md; native changes are confined to a new project and tools.

2026-11-16 integration: all 10 cars (full/player/AI), 4 circuits, 180 per-car/tier mechanical scenes imported, 792.6 MiB source assets. Native showroom uses optimized player meshes; garage capture reduced from 766 to 141 draw calls. Domain 10,500, engineering 3,491, sessions 20, transfer 34, driving/network 573 and audio 342 checks passed in owned suites. Transfer stages all three payloads and restores backups by rename on commit failure. No subjective audio/public multiplayer claim.

Root integration: first 11 regression checks reproduced 10 failures; fixes now pass all 11. Career launch derives immutable event conditions and legal opponent roster, ICE drag uses manual shifting, ordinary finish releases parc ferme, practice restart replaces telemetry, import/export is guarded during active race, camera/transmission settings apply live, preparation persists. Native audio replaces placeholder WAV loop. Network results keep polling; active idle/spectator input/overlay lifecycle fixes await fresh independent review. Native UI flow suite and latest visual/performance runs remain pending.

Intermediate release export succeeded (647.9 MiB, packaged 245 checks), but this executable predates integration fixes and must be rebuilt. Remaining delivery gates: workshop audio/paint, final garage thumbnails, browser-save import and GUI walkthrough, representative Full HD performance/resource transitions, native/browser regressions, independent review closure, final EXE/desktop launcher and verified remote commit.
