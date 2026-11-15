# Career economy implementation plan

> **For agentic workers:** Use superpowers:executing-plans to implement the tasks in order.

**Goal:** Deliver a reachable economy and persistent driving goals in Grand Prix.

**Architecture:** A pure career-programs module owns sponsor, venue and milestone state. The existing career transaction calculates and persists all rewards. A small presentation module renders goals/programs; Menu continues to own navigation and saving.

**Tech Stack:** Existing JavaScript modules, Node tests, CSS, Python development server.

**Spec:** docs/superpowers/specs/2026-11-15-career-economy-design.md

## Global constraints

- Preserve v8 save data through an explicit v9 migration, the same storage key and the shared main checkout.
- Keep the actual technical classes, race physics, championship rating idempotency and post-race animations.
- No paid mechanics, new currencies, random boxes or calendar-expiring career goals.

## Review focus

- Sponsor switching/renewal and reloads cannot pay the same deal twice or reset earned progress.
- Practice and failed drift/false-start results cannot bypass competitive objectives.
- Different tracks cannot share an invalid personal-best comparator.
- New access gates and car prices cannot create a legal-car progression deadlock.
- All program bonuses must appear in the saved transaction and its animated receipt, not only in UI copy.

## Tasks

- [x] Add meaningful failing tests for program state, exact-once rewards, normalization and sponsor actions.
- [x] Implement src/career-programs.js and validate focused tests.
- [x] Test and implement economy changes, record comparison and non-destructive v8 migration in src/career.js.
- [x] Add a reproducible tools/audit-career-economy.mjs and balance regressions for beginner and legal campaign paths.
- [x] Implement src/career-programs-view.js, program navigation/actions, goal selection and career-economy.css.
- [x] Integrate program rewards with race-recap and pre-race bonus explanations; verify UI-to-save/reload behavior.
- [x] Run both complete game suites, inspect desktop/compact browser flows and obtain an independent final review.
- [ ] Inspect scoped changes, commit and verify GitHub main according to AGENTS.md.

Validation evidence: docs/superpowers/specs/2026-11-15-career-economy-validation.md. Publication is the final execution step; verify the resulting remote commit before reporting it.
