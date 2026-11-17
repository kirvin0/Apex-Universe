# Aurora S1 — Blender master

The current enclosure correction, mirror optics and live instruments across the
native fleet are recorded in [the enclosure results](../../../docs/aurora-cabin-enclosure-results.md).
`aurora_enclosure.py` builds the shared floor/wheelhouse/headlining/return geometry;
`aurora_mirrors.py` fits recessed glass to physical mirror cups. The build now
requires actual imported cabin sightline coverage before source promotion.

Original blue/white three-door Aurora identity, rebuilt as a detailed native game asset. Authoring coordinates are metres; exported glTF uses +Y up, +Z forward, +X driver/left. Length 4.115 m, body width 1.79 m, wheelbase 2.50 m and tyre radius 0.33 m remain compatible with the game.

`Aurora-S1.blend` is the editable artist master: named parts, curves and modifier stacks remain intact. `parameters.json` and `tools/godot-assets/vehicle_geometry.py` define the shared body surfaces, apertures, axles and mounting points. `export/aurora.glb` retains the complete evaluated model. Player and opponent exports batch parts by material and retain their moving anchors. `export/assemblies/` contains six detached systems at factory/tier 1/tier 2 levels.

The cabin follows the approved blue/white reference: sculpted upholstered dashboard, four vents, three climate dials, three toggles and hazard rocker, finished door cards, bucket seats with orange harnesses, mats, roof lamp and three mirrors. The digital cluster reads real race speed, engine RPM, gear, coolant and oil temperature. Pedals, gear lever and handbrake follow vehicle state; windows, wipers and lighting have their own retained controls. Mechanical views include the longitudinal turbo I4, clutch/geartrain, propshaft, differential/halfshafts, MacPherson front suspension, guided rear carrier, springs/dampers and fixed calipers with separately rotating brake discs. These are visual game assemblies rather than manufacturing drawings. Existing driving/economy formulas are unchanged.

In the native cockpit: hold right mouse to look around, release to return to the road, and left-click a fitted switch/dial. H controls headlights, V cycles wipers, L switches the roof lamp and J toggles hazards. C changes camera. Climate dials and ventilation louvers animate, but there is no separate cabin HVAC simulation. Mirrors use small staggered world viewports only in the active player cockpit. They stop on pause, results and other camera views.

`vehicle_cabin.py` supplies shared cabin/tunnel hardpoints. `aurora_cabin.py` authors editable trim and controls; `aurora_cabin_exterior.py` binds fitted windows, mirrors and wipers. The full generator uses these same modules. A cabin-only change can first be generated into a fresh candidate directory with `aurora_cabin.py --master <source.blend> --output <candidate-directory>` through Blender's background Python runner. Review that candidate before explicit SHA-guarded promotion. The stock transmission case and bellhousing fit inside the shared tapered structural/trim tunnel.

Moving anchors include `wheel_fl/fr/rl/rr`, `wheel_spin_fl/fr/rl/rr`, `cockpit_steering` and the shared suspension/driveline joints. Godot solves rack, rigid links, telescoping dampers and shafts against the exported construction contract. It uses the existing driving simulation's body pose and road heights; the visual pose respects the authored travel limits. This is a constrained presentation rig, not an independent four-corner force solver. Workshop exports additionally retain motion/heat/cutaway metadata.

Rebuild with the tested Blender 5.3.0 and Godot 4.7.2:

```text
node tools/godot-assets/build_aurora.mjs --work=<work-directory>
blender --factory-startup --background --disable-autoexec --threads 2 --python-exit-code 1 --python tools/godot-assets/aurora_review.py -- --master art/vehicles/aurora/Aurora-S1.blend --output <review-directory> --lighting neutral --renderer eevee
```

An ordinary build exports the existing master and never regenerates or saves over it. Regeneration creates a separate candidate; promotion requires the earlier master SHA256 and all source, exported-geometry and staged Godot gates. See [the production workflow](../../../docs/3d-production.md) for candidate review, explicit promotion, history and recovery. Use one heavy Blender job at a time on the tested 16 GB workstation.

Verification covers raw/evaluated/exported geometry, actual panel gaps and seals, wheel pivots, sampled tyre clearance against the imported static body/interior/chassis, rigid-link closure and workshop animation. GLB metadata preserves semantic part ownership after material batching. Complex self-intersection checks have bounded coverage, and cross-part contacts need their own constructive rule; zero reported blockers is not an exhaustive collision proof. Preview images are actual Blender/Godot output.

The earlier full model had 628,150 triangles and 528 zero-area triangles. The preceding body/mechanics release is documented in [its dated results report](../../../docs/aurora-production-results.md). The later working-cabin and steering changes are documented in [the cabin results](../../../docs/aurora-cockpit-results.md). A showroom FPS value is not a race-performance measurement.

![Exterior](previews/front.png)
![Cockpit](previews/cockpit.png)
![Engine and front suspension](previews/engine.png)
