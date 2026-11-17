# Mirrors, chassis motion and speed perception

> **For agentic workers:** Implement each independent domain with a failing reproduction and focused checks; use one fresh whole-branch reviewer before publication.

**Goal:** Attach Aurora mirrors to real body structure, provide usable rear views, make suspension/load motion consistent with vehicle axes and rendered road, and restore readable speed cues.

**Architecture:** Preserve native driving forces, network state and browser parity. Fit actual source mirror hardware; use explicitly described mirror optical parameters. Put visual chassis support/response and camera motion in small presentation modules. Heavy Blender/GPU/build tasks run serially.

**Tech stack:** Existing Blender 5.3 Python authoring, protected GLB pipeline and Godot 4.7.2. No new installations or MCP servers.

**Spec:** Current user screenshot and request: floating mirror stem, wrong/floaty suspension motion, missing speed sensation, poor/strange mirror reflections. Normal modern racing presentation, no speed-line overlays or permanent blur.

## Constraints and review focus

- Preserve the completed floor/pedal/console fixes and actual artist master; create a fresh candidate and promote only after source/export/native gates.
- Mirror hardware must connect to body and housing in evaluated geometry on both sides, not merely retain a named object.
- Flat center mirror must include the rear horizon. Automotive side-mirror curvature is a visual optical approximation, not full ray tracing; validate useful road coverage and image orientation explicitly.
- Give each visible mirror its own bounded refresh schedule; suspend extra passes in pause/external cameras and measure GPU cost.
- Correct local roll sign at arbitrary yaw; preserve pitch direction, native driving and road bank conventions.
- Contact uses the actual rendered road profile, including crown/kerb policy. Do not move the simulation state to conceal a render mismatch.
- All ten cars need basic body/wheel response; only authored Aurora has detailed rigid-link suspension solving.
- Camera follow must not retreat by speed/rate metres; body-local cockpit eye and bounded FOV/look-ahead must survive pause, teleport and camera changes.
- Validate actual GPU views and moving load cases; disclose short-test and approximate-model limits.

## Tasks

- [x] Sync clean shared main and trace the source/runtime failures with independent read-only optics and chassis audits.
- [x] RED: actual mirror mount connection, horizon/coverage and per-mirror refresh; load direction, rendered contact and speed/framerate camera framing.
- [x] Replace only generated old mirror hardware with a fixed sail mount, supported arm/socket and fitted housing; retain artist parts and validate both attachment paths.
- [x] Correct center aim; add declared side optical curvature/coverage, useful texture resolution and per-visible-mirror refresh without unbounded render passes.
- [x] Add bounded acceleration/load-driven visual chassis response and rendered-road support; keep hardpoint closure and basic legacy rig travel.
- [x] Integrate stable chase framing, subtle speed-dependent FOV/look-ahead and correct body-local cockpit/hood orientation; retain user look.
- [x] Run source/export/native regressions, fleet contacts, GPU mirror orientations/coverage, moving chassis/camera cases and performance; obtain independent whole-branch review.
- [x] Build/verify Windows package, inspect actual app and curate evidence.

Publication follows the repository's normal shared-main Git workflow, including
both browser-game suites and remote SHA verification.
