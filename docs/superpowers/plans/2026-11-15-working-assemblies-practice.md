# Working assemblies and practice implementation plan

> For agentic workers: use executing-plans; independent assembly and telemetry modules may be delegated under dispatching-parallel-agents. Root integrates and verifies the complete flow.

**Goal:** Make bench mechanisms visibly operate and give practice useful live and comparative engineering telemetry.
**Architecture:** Existing assemblies gain a deterministic motion layer. Pure practice measurements/replay feed an isolated report renderer and compact HUD. Workshop coordinates focus, persistence and report navigation.
**Tech stack:** JavaScript ES modules, Three.js, native SVG/CSS, Node test runner.
**Spec:** ../specs/2026-11-15-working-assemblies-practice-design.md

## Constraints and review focus
Existing shared main/publish workflow is authorized. No sound, runtime dependency, fake pressure sensor, invented stock lap, online physics change or unselected global visual redesign. Preserve saves, factory driving, purchase/inspection and normal race UI. Check pause/hidden/disposing, malformed history, truncated captures, different car/track/conditions, mismatched initial temperatures and EV construction.

- [x] Task 1: failing motion tests, deterministic per-assembly mechanism update, cutaway view, all-car and lifecycle regression coverage. Extended with dedicated brakes, construction-specific suspension and actual whole-car models on rollers.
- [x] Task 2: failing measurement/replay/report tests; pure practice-engineering.js API plus practice-report.js renderer/CSS; captureEngineeringSample(car), practiceFocus(spec,setup,section), practiceMetrics(spec,sample,focus), replayFactory(spec,record), renderPracticeReport(spec,record,previous). Record fields remain compatible with Telemetry samples.
- [x] Task 3: integrate full bench frame and relevant working readouts; capture actual thermal input/initial state at lights-out; live HUD with focus selector/collapse; freeze launch context; bounded persistent history and report selection; regression tests for workshop/session behavior. Added guarded live controls and plain-language tuning copy per user direction.
- [ ] Task 4: full suites, independent whole-change review, browser acceptance on desktop/compact and actual practice, update validation evidence and publish scoped commit; verify remote hash.

## Rulings
- Shared main is the established user-requested collaboration workflow; do not create a disconnected worktree that the installed game cannot run.
- Stock track comparison means thermal replay at the recorded load, clearly labelled; no fabricated counterfactual speed or lap times.
- The latest concrete request authorizes this workshop extension; no approval gate is needed before implementing it.
- Real browser checks reached the engine working view and contextual live practice HUD. The CUA tool was subsequently removed; its Windows replacement stopped with an unknown-current-URL safety guard. Do not bypass this restriction or claim final visual verification of the expanded scope.
- Parallel test files exhausted available memory. Serialize geometry-heavy tests and the pre-push gates; retain every test.
