# Engineering Workshop Implementation Plan

> **For agentic workers:** Use superpowers:subagent-driven-development or superpowers:executing-plans task by task.

**Goal:** Deliver unique component viewing, meaningful upgrades, loaded bench sensors and league accreditation for all ten Grand Prix cars.

**Architecture:** Pure component/thermal model shared by race and bench; procedural Three.js assembly viewer; extend the existing validated Workshop UI and career ownership data. Keep physics, saves and inspection connected through the canonical setup.

**Tech Stack:** Existing JavaScript modules, Three.js, Node tests, CSS; no additional dependencies.

**Spec:** docs/superpowers/specs/2026-11-15-engineering-workshop-design.md

## Global constraints

- Preserve existing v9 career data through v10; same storage key, SETUP_VERSION=1 with defaults.
- Volt receives electric-compatible components and visuals, no combustion or clutch options.
- Existing factory behavior, online factory synchronization and both independent games remain working.
- Closed park, failed saves and insufficient funds cannot be bypassed by new UI.
- Bench data comes from the same engineering/tuning functions as driving; no career rewards.

## Review focus

- Imports/old saves cannot install unowned tiers or turn unknown component keys into upgrades.
- Undo/import/saved setups and qualifying fingerprints include new components; closed park blocks swaps.
- A hidden workshop/bench cannot retain its renderer, uncontrolled timers or simulation loop.
- Finite thermal values and consistent dt stepping under long full-load/zero-speed/EV scenarios.
- Displayed power/class/price and actual race/purchase behavior agree.

## Tasks and ownership

- [x] **Core engineering:** create engineering.js, integrate tuning.js/vehicle.js/motorsport.js/leagues.js and tests. Interfaces are pinned in the spec. Test cold factory neutrality, hot-load derating/cooling, EV compatibility, installed-tier validation and league restrictions. Use a failing test before implementing each behavior.
- [x] **Assembly visuals:** create engineering-viewer.js and structural tests; use engineeringProfile and build isolated engine/gearing/suspension/chassis assemblies for all ten models, orbit/zoom/explosion/heat, dispose lifecycle. Do not edit workshop/career/core files.
- [x] **Ownership and bench:** career v10 defaults/migration/purchase helpers, engineering-bench.js using drivetrain/torqueAt and shared thermal step; meaningful tests for payment, rollback, migration and deterministic bench traces.
- [x] **Workshop experience:** extend workshop.js with component assembly bay, catalog, bench controls, snapshots/telemetry, league inspection and motion; add engineering-workshop.css/index integration. Preserve existing sections/settings/saved and qualifying flows.
- [x] **Verify:** focused and both complete game suites; independent code review; actual desktop/390px browser flows, legacy setups, purchase/cancel/install, EV/ICE bench/hotspot/viewer/lifecycle.
- [ ] **Publish:** scoped diff/check, commit under the shared Git workflow and verify remote main. Keep screenshots, test fixtures and local saves out of Git.

Validation: docs/superpowers/specs/2026-11-15-engineering-workshop-validation.md. Publication remains the final execution step and must be checked against the remote branch before reporting success.
