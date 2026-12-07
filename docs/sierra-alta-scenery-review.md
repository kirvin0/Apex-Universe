# Sierra Alta scenery update

A high pass with wind-shaped growth, warm timber refuges against gray rock, and
a skyline of broken ridges instead of pristine repeated cones. Changes span
arrival, forest climb, summit ridge, lower technical section and return.

- Rebuilt silhouette and branching of the four existing tree species, preserving
  the paired distance LODs, planting seeds and road clearance masks.
- Authored larch/ashlar parts, open shelter canopy supports, sunbreak and roof
  elements, and a refreshed camera/marshal/impact-barrier kit in Blender.
- Remodeled ground cover and outcrops in the existing roadside kits.
- Reshaped the two invisible-to-physics skyline meshes in Blender. Both original
  imported objects and meshes are still in the scene. The replacements are
  display-only, use the same placement and stratified snow shader, and contain
  about 88,000 triangles, versus 262,200 in the old source meshes. The old
  shells were hidden with the alpine backdrop enabled, so this is a budget
  comparison, not a reduction in previously rendered triangles.

The drivable road, collision, start grid, stages, braking-board anchors and drift
challenge are unchanged. The source of truth is the circuit JSON and published
native build. Review at identical stations and camera poses; report mean FPS
and 1% lows separately with full-lap completeness and run order.

### Windows release candidate, December 2026

RTX 3050, 1920 × 1080 High, eight cars, adaptive graphics off, full lap (959
draws). The final snow-toned build ran at 50.44 average / 34.16 FPS 1% lows;
baseline-first pairing was 50.64 / 34.51. All 60 paired framing checks kept
the same station, camera transform, field of view and unchanged course hash.
The relevant safety-art and road contact suites passed 99 and 9 checks.
