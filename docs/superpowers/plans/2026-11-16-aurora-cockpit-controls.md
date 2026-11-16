# Aurora Cockpit and Controls Implementation Plan

> **For agentic workers:** Use superpowers:executing-plans inline, task by task.

**Goal:** correct native steering and finish Aurora's reference-based working cabin.

**Architecture:** existing physics -> corrected input adapter -> existing pose rig
and player-only cabin presentation. Blender cabin construction -> protected artist
candidate -> current source/GLB/native gates -> native release.

**Tech Stack:** Blender5.3 Python, Godot4.7.2 GDScript, existing Node/Python QA.

**Spec:** ../specs/2026-11-16-aurora-cockpit-controls-design.md

## Global Constraints
- Keep factory dimensions and physical force formulas; no automatic source overwrite.
- Follow the supplied cabin layout; keep the ordinary build artist-owned.
- Source changes through separate candidate and expected-master SHA promotion.
- Serial heavy jobs, no new MCP/dependencies, saved progress retained.

## Review Focus
- Screen handedness at multiple headings, not just sign of a steering variable.
- Physical keys, touch buttons/wheel and joystick agree; reverse/brake still work.
- Export batching retains all moving cabin anchors and the isolated display face.
- Mirror/display viewports stop outside cockpit, pause, results and teardown.
- Cabin, glass and dashboard stay aligned in the tested dimension variant.

### Task1: steering regression
- [x] Back up current master, executable, source identities and user save snapshot.
- [x] Add real-input/race movement RED checks for both keys/directions plus touch
  and cockpit-wheel direction; include brake/reverse/manual regressions.
  Review controller mapping; physical controller hardware was unavailable.
- [x] Correct the player boundary and steering presentation; run GREEN native
  controls, geometry/driving/source-parity and relevant presentation checks.

### Task2: reference cabin geometry
- [x] Add pure anchor and actual Blender geometry/role RED fixtures.
- [x] Implement aurora_cabin.py using the existing helpers and shared dimensions;
  preserve body/physics/mechanics and artist source while replacing owned trim.
- [x] Retain interaction/animation/display anchors in full/player exports; AI skips
  cabin. Verify fixtures, source QA and reference-facing/driver/side renders.

### Task3: working native cabin
- [x] RED tests for live data, pedal/shifter/handbrake poses, controls, and viewport
  lifecycle/resource ownership; implement focused cockpit presentation/dashboard.
- [x] Connect only the local player; verify actual imported meshes, dashboard
  texture updates, mirror images, input/camera changes and pause/teardown.

### Task4: deliver
- [x] Check all21 GLBs and staged native car/workshop gates; promote exact source.
- [x] Actual native cockpit/motion captures and comparable8-car race benchmark.
- [x] Full native release and browser regressions; preserve profile/other assets.
- [x] Document measured results/limits, review branch, update the Windows release
  and open/check the actual packaged game.

Publication follows the verified commit: fast-forward shared main, run its
mandatory pre-push suites, and verify the remote SHA. Report that SHA at completion.
