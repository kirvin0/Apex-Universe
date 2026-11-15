# Working assemblies and engineering practice

## Intent and authority
The user requested visible operation of every car's engine, transmission, suspension and chassis during tests, adaptive readable on-track engineering metrics, and post-practice graphs comparing previous runs and stock. Sound is explicitly deferred. This extends the authorized existing workshop; visual direction selection from the ten mockups remains pending and is not replaced by this feature.

## Approach
Keep the existing Three.js assemblies and real vehicle/thermal model. Animate only a running rig from its actual programme telemetry. Record engineering inputs with each practice sample and replay the factory thermal model under that same recorded load. Label this calculation separately from actual road measurements; it cannot establish factory lap times or faster road performance. Compare real prior tests only for the same car, track and conditions.

## Working assemblies
- All ten ICE/EV construction profiles retain their architectures. ICE pistons, crank, cams/pulleys, turbo and cooling fan; EV rotors; gearbox shafts/engagement; suspension springs, dampers and wheels; chassis brakes and steering must have legible local movement driven by rpm, gear, brake and programmed road input.
- Provide a working/cutaway view so internals are visible during a test without mandatory full explosion. Installed component geometry must remain intact. No cumulative coordinate drift, no movement while paused, hidden, disposed or reduced-motion; avoid allocations/geometry rebuilding per frame. Indicate slowed schematic motion rather than physically accurate RPM animation.
- Forward full bench telemetry, and select relevant metrics/labels per programme and electric/ICE construction. Keep existing inspection, purchases, exploded view and run controls.

## Practice measurements
- Freeze a focus at session launch from the workshop section, otherwise automatically detect changed component/settings; an explicit selector can switch engine, transmission, suspension or chassis while driving without modifying the setup.
- A compact accessible engineering panel appears only in practice/qualifying, updates at 4 Hz, and can collapse. Preserve existing race HUD/timing/minimap, pause and end-session actions. Use actual thermal, rpm, gear, tyre pressure/temperature, slip/contact state; no nonexistent oil/fuel pressure.
- Keep raw telemetry bounded to 1800 samples. Record exact thermal inputs and initial state for matched factory-load replay. Preserve legacy captures and sampling consumers. Store up to eight compact completed practice records locally, isolated from career progress, with defensive quota/malformed-data handling.
- Post-practice report has current, same-car/track/conditions previous run, and explicitly labelled factory thermal replay. Charts use shared units, axes and physical time with missing values/gaps handled. Show neutral factual deltas; do not claim every temperature decrease is an improvement. Actual 0-100 and valid laps remain measurements only when completed. Details table remains available under disclosure.

## Validation
RED/GREEN coverage for all architectures and components, stable paused/non-drifting movement, lifecycle cleanup, stock replay input fidelity, EV sensors, actual hot tyre pressure, incompatible/short/truncated session comparisons, history migration/quota failure and no career reward. Full suites for both games. Browser test desktop and 390px workshop, working rig pause/resume, actual practice metrics, end-session report/comparison and old ordinary-race HUD. No real-phone or real engineering-laboratory accuracy claims.

## Additional user direction during implementation
- Apply Humanizer to tuning labels and explanations. Replace unexplained ECU/TC terms with plain Russian; keep numeric physics, ranges and imported setup format unchanged. Short explanations remain visible in ordinary mode, with details available in professional mode.
- Brakes receive their own per-car rotor/caliper/pad/duct assembly instead of reusing the whole chassis view. Suspension construction needs connected joints, uprights and construction-specific linkage.
- A complete-car roller bench uses the actual existing model for each car through a model factory; roller speed and wheel rotation follow the programmed load. Engine power and wheel power are distinct, with metric horsepower (1 л.с. = 0.73549875 kW) and kW both shown. These are game-model results.
- Engine power limit, cooling fan and air-duct controls can change during a bench run. Preserve heat, time and captured history; annotate edits and invalidate comparisons that assumed an unchanged setup. Persist accepted changes for later practice. Physical part replacement pauses the bench; closed-park and storage guards still apply.
- Cold and warm actual road runs may be compared under the same external conditions, with an explicit warning about different starting temperatures. Each stock replay uses its own recorded initial state at lights-out.

## References used for boundaries
The distinction between engine and wheel power follows [Dynojet's explanation](https://www.dynojet.com/blog/whp-or-chp-which-should-you-trust/). Traction-control copy describes torque reduction when driven wheels slip, consistent with [Haltech's explanation](https://support.haltech.com/portal/en/kb/articles/haltech-s-advanced-torque-management-more-grip-less-slip). These sources guide terminology; they do not validate a game model as a physical race engineering tool.
