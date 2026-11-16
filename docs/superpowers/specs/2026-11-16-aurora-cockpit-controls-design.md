# Aurora cockpit and driver controls

The user requests a complete first-car cabin following the attached front-facing
reference, and reports that native left/right controls move the car the wrong way.
This continues the approved Blender/Godot implementation. The reference supplies
the layout; no additional style-selection or approval round is needed.

## Intent and acceptance

- Driver-left wheel and compact digital cluster; upholstered sculpted dash,
  blue/white passenger fascia, four vents, central three-dial/three-toggle/hazard
  console, shifter and handbrake, two bucket seats/orange harnesses, finished door
  cards, floor, headliner, lamp and mirrors in the reference arrangement.
- Actual speed, RPM, gear and available thermal values drive the display. Wheel,
  pedals, gear lever and handbrake follow real driver/vehicle state. Wipers,
  lighting and glass controls use retained named anchors where implemented.
- Mirrors show target-engine world views, enabled and rate-limited only in the
  player cockpit. Avoid per-frame texture rebuilding, independent physics for
  trim, and another high-detail interior pass on AI opponents.
- A/Left turns screen-left, D/Right screen-right, with consistent controller and
  touch input. Test through actual Input -> RaceView -> simulation -> view frame;
  preserve force formulas, AI, braking, reverse, pause and manual gear changes.
- Real Blender render and native captures, source/evaluated/all21 export QA,
  meaningful cabin/motion tests, native release and both browser suites.
- Preserve current artist source/history and saved progress; publish the checked
  project under the existing shared Git rules and update the Windows release.

## Approach

Use the existing shared vehicle geometry and protected candidate/export pipeline.
Extract the cabin authoring into a focused Blender module with shared anchors,
readable materials and serviceable separate moving parts. Add a player-only Godot
presentation adapter and small dashboard canvas. Reuse the current native driving
simulation. Correct input translation at the player boundary rather than changing
the simulation convention or negating AI/network state.

A generated cabin picture would not provide usable geometry or working controls.
A whole-car regeneration without preserving the reviewed source would discard
artist work. The implementation instead creates a separate candidate and copies
only the explicitly owned cabin/interaction groups into the current master.
The structural tunnel is fitted to the existing gearbox envelope; known generated
wipers are fitted to the same windscreen surface. Other body panels, mechanical
parts and other cars stay owned by their existing sources.

## Limits and engineering choices

The supplied picture is a perspective target rather than a dimensioned CAD
drawing. Fit its arrangement inside the actual Aurora cabin and keep factory
physics dimensions. Existing physics remains authoritative. Climate knobs do not
silently alter engine cooling; no HVAC/structural/multibody simulation is claimed.
Use a small rate-limited live display and mirror viewports, never always-on mirror
renders outside cockpit mode. Render/load jobs run serially on this16GB computer.

## Files

Controls: race_view.gd, touch_wheel.gd, vehicle_geometry.gd and integration tests.
Authoring: aurora_cabin.py, cabin construction parameters/tests, remodel/export
adapters. Runtime: cockpit_presentation.gd, cockpit_dashboard.gd, native tests.
Delivery: reviewed blend/GLBs, curated proof, native-build.ps1 and results report.
