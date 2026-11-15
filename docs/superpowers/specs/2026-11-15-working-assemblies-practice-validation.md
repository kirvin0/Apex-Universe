# Working assemblies and practice validation

## Automated results
Final complete local runs: Grand Prix **126/126**, Motorsport Manager **125/125**. Grand Prix uses `npm test`; Manager was run with `node --test --test-concurrency=1 tests/*.test.js`. The shared pre-push gate runs both entire suites with one file at a time. Earlier simultaneous file workers failed with explicit Node out-of-memory errors; no tests were removed or skipped to resolve that resource issue.

## Assembly and bench coverage
- All ten construction profiles and original four sections across stock, tier 1 and tier 2 (120 combinations). Movement assertions inspect actual world/local transforms, pause, reduced motion, hidden/disposed scheduling and full resource disposal.
- Ten separate brake rigs; construction-specific suspension connections, fixed pivots and moving struts/rods/springs; all ten actual existing car factories mounted on rollers, wheels spun and frozen while the body remains parked. Geometry is finite. Mechanism speeds and brake dimensions are game schematics.
- Full bench inputs drive the working view. The compact section has direct run/pause/reset; brakes have their own viewer and temperature focus. EV views omit combustion/clutch claims.
- Live controls preserve elapsed time, temperatures and sampled data; only the three supported scalar controls are accepted. A synchronous workshop callback validates ownership, unchanged physical hardware, closed-park rules and persistence before accepting. Rejected or quota-failed changes preserve the prior configuration and money.
- Engine/wheel power uses the actual game drivetrain efficiency and metric conversion 1 л.с. = 0.73549875 kW. Completion shows maximum recorded engine/wheel power and torque. The separate power/RPM graph has physical units and axes; historical load/temperature remains a time graph. Changed-control traces disable obsolete comparisons. Prior bench comparison requires the same air temperature.

## Practice, archive and comparison
- Exact sampled thermal inputs, actual shaft RPM, hot tyre pressure and road-contact metrics are captured. Initial temperatures are frozen at lights-out after countdown, before the first racing update.
- Factory replay integrates the factory setup under those recorded thermal inputs from the actual start state. It supplies thermal curves only, not fictional factory laps, acceleration or road speed. Missing, malformed, truncated and gapped histories are unavailable explicitly.
- Prior actual runs require matching car, track and external conditions. Warm starts can differ; the report warns that initial temperatures differed and driving may differ. Common physical time and shared metric scales are used. Lower temperature is not automatically labelled better.
- Optional practice history stores up to eight full, column-packed numeric traces under a separate key, bounded to 1.8 million characters. Storage failure, blocked localStorage getter, future formats and invalid ids/dates/focus are handled without affecting career data. The confirmed malformed-metadata review finding failed before the fix and passes afterward.
- An independent read-only review confirmed the countdown/storage issues were fixed and then reproduced malformed archive metadata. After regression coverage and typed validation, the reviewer reported no remaining confirmed P1/P2 within the reviewed scope.

## Browser evidence and remaining gap
Before the tool restriction, the real local app loaded normally, opened garage → tuning → engine, started the compact rig, exposed the working cutaway and evolving engine readouts, and launched a real practice session. The practice HUD showed coolant/oil temperatures, actual idle RPM, available power, focus selector, session clock and end-session button. This was an idle session, not a driven lap or acceleration test.

The browser CUA tool was subsequently removed from the session. The available Windows Computer Use fallback opened an isolated test window but its safety guard stopped interaction because it could not establish the current browser URL confidently. That restriction was not bypassed. Final visual checks of the expanded dedicated brakes/suspension presentation, whole-car roller bench, live controls, completed report/history navigation and 390px layout remain outstanding. Their code/model tests pass; this is not a claim of completed browser, GPU/device or real-phone verification.

## Terminology
Applied the Humanizer workflow to visible workshop labels, setup transfer/errors, controls and explanations. ECU power is now “Лимит мощности двигателя”; TC is “Помощь при пробуксовке”, with explicit scale meanings. Ordinary mode exposes short explanations; professional mode retains collapsible detail. Existing numeric ranges, setup import format and gameplay values remain unchanged.
