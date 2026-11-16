# Aurora S1 — Blender master

Original blue/white three-door Aurora identity, rebuilt as a detailed native game asset. Authoring coordinates are metres; exported glTF uses +Y up, +Z forward, +X driver/left. Length 4.115 m, body width 1.79 m, wheelbase 2.50 m and tyre radius 0.33 m remain compatible with the game.

`Aurora-S1.blend` contains the editable, individually named body, cabin and mechanical parts. `export/aurora.glb` retains the full model. `export/aurora-player.glb` batches visible parts and omits concealed cutaway internals; `export/aurora-race.glb` is the lighter opponent mesh. `export/assemblies/` contains six detached systems at factory/tier 1/tier 2 levels.

The cabin has its own dashboard and readable geometric instrument markings, switches, manual controls, pedals, door trim, sculpted seats, harnesses, rear wheelhouses and roll cage. Mechanical views include the longitudinal turbo I4, clutch/geartrain, propshaft, differential/halfshafts, MacPherson front suspension, guided rear carrier, springs/dampers and fixed calipers with separately rotating brake discs. These are visual game assemblies rather than manufacturing drawings. Existing driving/economy formulas are unchanged.

Moving anchors: `wheel_fl/fr/rl/rr`, `wheel_spin_fl/fr/rl/rr`, `cockpit_steering`. Full workshop geometry additionally preserves motion/heat/cutaway metadata. The player/AI variants keep wheel and steering motion; concealed engine machinery is optimized as static batches. Workshop tests use the complete detached models.

Rebuild with Blender 4.5 LTS:

```text
blender --factory-startup --background --threads 2 --python tools/godot-assets/aurora_remodel.py -- --output <work-directory> --export
blender --factory-startup --background --threads 2 --python tools/godot-assets/aurora_review.py -- --master <work-directory>/Aurora-S1.blend --output <review-directory> --samples 12 --size 1440
```

Use `tools/godot-assets/build_aurora.mjs --blender=<path> --work=<directory>` to rebuild and install the assets in the native Godot project. A full asset pipeline build also installs this authored Aurora after the other source exports, so a rebuild does not silently revert it to the angular browser mesh.

Verification covers finite glTF data, part contents, exact wheel pivots, steering-button/valve-head/gear-tooth hierarchy, fixed-caliper versus spinning-rotor ownership and native Godot rendering. Preview images come from this model in Blender/Godot; no generated concept artwork is substituted for geometry.

Final asset: 628,150 full-detail triangles, 330,135 player triangles in 100 batches, 102,594 opponent triangles. Native Full HD showroom verification passed 15 checks, including the existing legacy-car decal behavior. The one-car showroom ran at the 75 Hz limit on an RX 590; racing performance is a separate measurement.

![Exterior](previews/front.png)
![Cockpit](previews/cockpit.png)
![Engine and front suspension](previews/engine.png)
