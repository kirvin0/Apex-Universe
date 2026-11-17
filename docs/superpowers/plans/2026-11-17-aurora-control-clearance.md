# Aurora pedal and console clearance

User requirement: floor structure must not intersect the pedals, the full pedal
stroke must remain free, and tunnel trim must not overlap switches or their view.
Preserve the actual gearbox/bellhousing envelope, closed cabin and existing controls.

- [x] Synchronise clean shared main; inspect the published editable master and
  reproduce actual triangle intersections and source-eye control occlusion.
- [x] Add failing acceptance checks for all three pedal sweeps, floor/rail
  clearance, the console/tunnel and visibility of every console control.
- [x] Fit the known structural rails below the footwell floor while preserving
  suspension attachment regions; mount pedals above the floor on supported hinges.
- [x] Fit the climate/switch panels above the retained transmission enclosure;
  retain proper supporting connections and physical switch access.
- [x] Require the new controls audit in source QA; run source/export/native gates,
  relevant geometry variants and functional/pixel checks of released/pressed pedals.
- [x] Review the assembled car with its complete body and mechanism; build the
  Windows release, check regressions, publish checked shared main and report limits.

Review focus: real triangles rather than only AABBs; containment and minimum pad
height; intentional hinge contact versus obstruction; control visibility rather
than an unoccluded interaction box; transmission clearance after changing trim.
Heavy Blender/Godot jobs run serially. No force pushes, source overwrite, save
replacement, new dependencies or recurring synchronisation.
