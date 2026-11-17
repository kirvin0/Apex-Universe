# Aurora cabin enclosure and mirrors

> Implement inline with systematic-debugging, test-driven-development and executing-plans.

**Goal:** remove visible cabin leaks and replace the detached/stretched mirror appearance.
**Architecture:** inspect the actual opaque imported triangles from inside the cabin;
repair shared Blender liner construction, then fit mirror faces to their housings
and calculate reflected views from the driver's eye. Keep existing vehicle forces,
controls, source protection and bounded mirror render budget.
**Acceptance:** floor, sills, closed doors, roof and luggage partition block inside
sightlines; no road shows through non-window cabin surfaces. Mirrors sit inside
their rims, have correct aspect and show the expected scene orientation.

- [x] Reproduce leaks using front-face ray coverage and actual renderer views down,
  sideways and backwards. Record baseline source/EXE and preserve artist source.
- [x] Correct enclosure from shared dimensions; add failing then passing geometric
  tests for visible coverage, physical wheel clearance and evaluated normals.
- [x] Fit mirror source surfaces and projection; verify orientation using asymmetric
  scene markers, driver eye movement, face bounds and native screenshots.
- [x] Review all cabin angles in the real renderer, including windows up/down and
  source/body retained. Run source/export/native gates and relevant regressions.
- [ ] Build and inspect Windows EXE, document actual evidence, publish shared main.

The previous success criteria checked mesh validity and functions but omitted
interior occlusion coverage and mirror optics. Passing those earlier checks does
not establish a visually closed cabin.

User steering during implementation: inspect assembled body/cabin joins and make
the instrument screen work for every car, with its actual engine/sensor data.

- [x] Bind the retained instrument faces on all ten native cars; use actual
  per-engine RPM limits and live temperatures, plus real battery data on Volt.
- [x] Verify GPU text output and physical screen visibility from each driver eye.
- [x] Audit floor/door sightline coverage across the fleet and resolve actual
  defects found; keep finite ray coverage distinct from exhaustive joint proof.

Windows export and package checks passed. Manual packaged menu/practice inspection
was stopped by physical Escape in Computer Use; do not mark that inspection done.
See docs/aurora-cabin-enclosure-results.md for measured coverage and limitations.
