# Race progression motion implementation plan

> **For agentic workers:** Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Make earned progress readable and satisfying after races and add contextual menu motion.

**Architecture:** Immutable snapshots feed a pure progress sampler and a DOM presenter. The Menu retains ownership of the race transaction and animation lifecycle. Native browser animations avoid new dependencies.

**Tech Stack:** Existing JavaScript ES modules, CSS, Node test runner.

**Spec:** docs/superpowers/specs/2026-11-15-race-progression-motion-design.md

## Global constraints

- Preserve actual reward rules, immediate saving, synchronized track changes and existing racing UI style.
- No new dependencies; no persistent animation while driving; honor reduced motion.
- Work in the installed main checkout per existing shared workflow and the user's sync/update request.

## Review focus

- Repeated finish notifications and results reopening cannot pay twice or restart counters incorrectly.
- Crossings of several XP thresholds and level 99 must end at exact totals.
- A result in an older league must not imply the current league advanced.
- Screen exit, tab hiding and changed reduced-motion preference settle/cancel pending frames.
- Mobile results must retain readable stats and accessible action buttons.

## Tasks

- [x] Add failing tests for snapshot isolation, exact interpolation endpoints, multiple level crossings, real promotion and unchanged rating.
- [x] Implement src/progression.js with captureProgress, raceProgression and sampleProgression; run focused tests.
- [x] Add a bounded motion lifecycle and its scheduler tests, then implement src/ui-motion.js.
- [x] Integrate immutable snapshots and a results presenter in src/menu.js, add contextual screen entrances and progression.css.
- [x] Verify results do not pay twice, interrupted animations settle, and reduced motion renders exact values.
- [x] Inspect desktop/mobile browser flows and actual results; run both game suites and inspect the diff.
- [ ] Obtain a fresh whole-change code review, address material findings, commit scoped files and verify GitHub main.

## Execution evidence

- Synchronized main from 12af4c0 to 88cf2cd before editing; no uncommitted work was present.
- Grand Prix: 23 passing tests, including 8 progression/motion regressions. Manager: 125 passing tests.
- An independent review identified the late shared-finish refresh interrupting a counter. Reproduced with a failing regression and fixed both DOM rebuilding and replay paths; the focused suite passes.
- Browser: verified control-finish rewards and Rookie-to-Bronze/level promotion, final exact counters, desktop and 390px layout, and ordinary career/garage/settings/track navigation.
- Browser finish scenarios use an isolated test profile and controlled finishes; these are UI checks, not a full manually driven race or physical-phone verification.
- Temporary previews and screenshots remain outside tracked source. No reward calculation, save format or track implementation was changed.
