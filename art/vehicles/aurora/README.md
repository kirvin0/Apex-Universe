# Aurora S1 — Blender master

## S1 Series 01

The editable master now includes the twin-stripe body, shaped arches and sills, projector and rear light housings, split spokes, grooved tyres, harnesses, door trim, switchgear and powertrain fittings. The race dashboard uses the car's live telemetry. The wheelbase, steering range, suspension travel and driving balance are unchanged.

Each corner retains its original moving pivots. The pressed links, ball joint covers, bushings, bearing flanges, bump stops and threaded sleeves are separate parts. The front carries steering gaiters, tie-rod adjusters and drop-link fittings. The rear has guided links, separate spring saddles, a De Dion beam, telescoping halfshafts and CV boots. Rotors and their bells spin with the wheel. Both halves of the caliper stay on the steered upright. In the workshop the pads travel 2 mm to the friction faces. The detached builds also include the subframes, rack supports and reservoir upgrades.

| Export | Triangles |
| --- | ---: |
| Editable source after evaluation | 399,568 |
| Player | 298,850 |
| Opponent | 167,049 |

## Inspecting the S1

In **Гараж → Салон**, switch between **За рулём**, **Вся панель**, **Консоль** and **Сиденья**. Sheet 01/A is the reference for the ten pairs of forked spokes per rim, six fluted reflectors, double brake light guides and rolled exhaust outlets. Sheet 01/B sets the interior layout. Four small race controls remain on the steering wheel. The garage mirrors sample the paddock panorama and rear wall. Live race mirrors keep their own cameras.

The three red needles track oil, coolant and brakes from left to right. Tick 21 starts the red zone at each component's own heat threshold. The three instruments are read-only. Hover over the glass for the live temperature. Below the switch bank a separate inclined carrier holds brake balance, fan duty and traction control selectors. The white marks turn with the shafts. The scales and labels stay fixed to the plate. Hold **G** in the default race layout to view them, then use a click or the mouse wheel on the lower knobs. The six-speed selector follows the clutch timeline through neutral. The gaiter and stitching follow the shaft while the bottom rim remains on the tunnel.

Choose **Тюнинг → Стенд → Двигатель**. In the camera menu choose **Поршни и коленвал** or **Клапаны и распредвалы**, then **Запустить тест**. **На весь экран** expands the live assembly. Drag to orbit, scroll to zoom and use **Esc** to restore the instruments. The test clock continues across view changes. The other presets show the timing belt, compressor, front and rear suspension, driveshafts, differential, gear train, clutch and front brakes.

The 84 mm stroke uses an offset crank and four fixed 164 mm rods. Two cams run at half crank speed with 16 sprung valves and a 1-3-4-2 firing order. The timing and accessory belt indices follow their pitch radii. The view slows rotation for inspection while the numerical test instruments retain the simulated speeds. The cooling fan follows temperature and fan duty.

During **Подвеска → Проверка на неровностях**, the rig integrates sprung and unsprung mass at each corner at 240 Hz. The left and right rollers use separate profiles. The rear input follows the front one wheelbase later. Tyre pressure, spring rates, bump and rebound damping, anti-roll bars and travel limits affect the four millimetre readings. These rig loads apply to the stationary test only. The on-track car continues to use the driving model and the articulated chassis follows its road and body pose.

![S1 crankshaft and valve train](previews/crank.png)
![Test stand](previews/inspection.png)

## Close interior in the driver car

The player uses a separate close interior on the existing Aurora S1 rig. The driver view and the four garage views bind the same surfaces to the original pivots. On a camera change, the car shows either the original batches or the close detail. The other cars and the AI fleet keep their existing meshes. Leave the original helper nodes in the master. The runtime needs them for controls, the screen, moving needles and mirrors.

The near asset contains one mesh per moving assembly, a separate stitched skin for the flexible shift boot and a single fixed cabin batch. The three curved gauge covers and the instrument screen share one extra transparent surface. In the garage, High and Cinematic soften the distant paddock on the three inspection views. This pass is absent from the driving camera.

### Rebuild the close interior

Run from the repository root with Blender 5.3 and Godot 4.7.2. The bake uses a separate Python environment with NumPy 2.2.6, SciPy 1.18.0, Pillow 11.2.1, xatlas 0.0.11 and embreex 4.4.0.post1. These packages are only needed to author new geometry or textures. Choose a fresh scratch directory outside the game.

```sh
blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P tools/godot-assets/aurora_trim.py -- --output ../s1-work --editable
python tools/godot-assets/aurora_trim_bake.py ../s1-work/trim.npz games/apex-grand-prix-godot/assets/interiors --resolution 1664 --rays 88
godot --headless --path games/apex-grand-prix-godot --import
godot --headless --path games/apex-grand-prix-godot --script res://tests/aurora_trim_test.gd
godot --headless --path games/apex-grand-prix-godot --script res://tests/cabin_visibility_test.gd -- --trim
godot --headless --path games/apex-grand-prix-godot --script res://tests/aurora_linkage_test.gd
godot --headless --path games/apex-grand-prix-godot --script res://tests/cabin_controls_test.gd
```

The first command reads the checked-in master, builds the physical trim and saves a separate editable Blender document. The second command produces the GLB and two linear-data textures. UV1 carries the grain at physical scale. UV2 addresses the large lightmap islands. Small parts store lighting at vertices. The alpha byte of the vertex colour identifies the material in `aurora_trim.gdshader`. Preserve the import settings for these files to keep material IDs, tangents and unmodified texture channels intact.

Contact shadows and the two directional daylight responses are baked in the rest pose. Direct light and the view-dependent window highlights update in the game. Review the final materials inside Godot. The Blender document contains the geometry and material assignments for editing.

## Rebuilding the model

For ordinary rebuilds, use the checked-in master and the build command below. The first authoring pass assumes the factory geometry and materials from commit `7510bc4`. To reconstruct this design from that earlier source, use a fresh path for each output.

```sh
git show 7510bc4:art/vehicles/aurora/Aurora-S1.blend > /tmp/aurora-original.blend
blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P tools/godot-assets/aurora_touring.py -- --master /tmp/aurora-original.blend --output /tmp/aurora-touring.blend
blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P tools/godot-assets/aurora_reference.py -- --master /tmp/aurora-touring.blend --output /tmp/aurora-cabin.blend
blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P tools/godot-assets/aurora_studio.py -- --master /tmp/aurora-cabin.blend --output /tmp/aurora-studio.blend
blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P tools/godot-assets/aurora_series_01.py -- --master /tmp/aurora-studio.blend --output /tmp/aurora-series-01.blend
blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P tools/godot-assets/aurora_race_console.py -- --master /tmp/aurora-series-01.blend --output /tmp/aurora-controls.blend
```

For the separate control panel pass alone, use the Series 01 master from commit `20fce82`. For the Series 01 pass alone, use the studio master from commit `1a07850`. For the earlier studio pass, obtain the input from `git show 09d1839:art/vehicles/aurora/Aurora-S1.blend > /tmp/aurora-cabin.blend`. The studio pass expects this pre-machining source and refuses an already machined master. After importing game assets, run `godot --headless --path games/apex-grand-prix-godot --script res://tests/aurora_mechanism_test.gd`. This sweeps two crank revolutions on all three tiers, checks journal closure, valve lift, timing and driven components, and exercises the four-post rig. Run with the graphical renderer to verify the instanced belt marks as well.

For an interior geometry change, bake the visibility volume from the exported player asset before Godot import. The offline tool uses NumPy and SciPy. Commit the updated volume alongside the GLB and keep its linear, lossless import settings.

```sh
python tools/godot-assets/aurora_cavity.py games/apex-grand-prix-godot/assets/cars/aurora-player.glb games/apex-grand-prix-godot/assets/cars/aurora-cavity.png
godot --headless --path games/apex-grand-prix-godot --import
godot --headless --path games/apex-grand-prix-godot --script res://tests/aurora_linkage_test.gd
```

Run `node --test tools/godot-assets/test/aurora-touring.test.mjs` after rebuilding to verify attachment roles, rotor alignment, pad contact, subframes and the three component levels in the shipped GLBs.

![Front suspension](previews/strut.png)
![Rear axle](previews/axle.png)
![Brake assembly](previews/brakes.png)

## Construction and controls

The current enclosure correction, mirror optics and live instruments across the
native fleet are recorded in [the enclosure results](../../../docs/aurora-cabin-enclosure-results.md).
`aurora_enclosure.py` builds the shared floor/wheelhouse/headlining/return geometry;
`aurora_mirrors.py` fits recessed glass to physical mirror cups. The build now
requires actual imported cabin sightline coverage before source promotion.

Original blue/white three-door Aurora identity, rebuilt as a detailed native game asset. Authoring coordinates are metres; exported glTF uses +Y up, +Z forward, +X driver/left. Length 4.115 m, body width 1.79 m, wheelbase 2.50 m and tyre radius 0.33 m remain compatible with the game.

`Aurora-S1.blend` is the editable artist master: named parts, curves and modifier stacks remain intact. `parameters.json` and `tools/godot-assets/vehicle_geometry.py` define the shared body surfaces, apertures, axles and mounting points. `export/aurora.glb` retains the complete evaluated model. Player and opponent exports batch parts by material and retain their moving anchors. `export/assemblies/` contains six detached systems at factory/tier 1/tier 2 levels.

The cabin takes its layout from the blue/white design sheet B. It includes a sculpted upholstered dashboard, four vents, three temperature gauges above a separate row of rotary controls, four lever switches, a round hazard button, finished door cards, bucket seats with orange harnesses, mats, roof lamp and three mirrors. The digital cluster reads real race speed, engine RPM, gear, coolant and oil temperature. Pedals, gear lever and handbrake follow vehicle state; windows, wipers and lighting have their own retained controls. Mechanical views include the longitudinal turbo I4, clutch/geartrain, propshaft, differential/halfshafts, MacPherson front suspension, guided rear carrier, springs/dampers and fixed calipers with separately rotating brake discs. These assemblies target interactive inspection in the game. Existing driving/economy formulas are unchanged.

Hold right mouse to look around in the race. Release to return to the road. Left-click a switch or turn the mouse wheel over a dial. The shared bindings are documented in the native game README. Fan duty acts on the engine cooling model. Mirrors use small staggered world viewports only in the active player cockpit. They stop on pause, results and other camera views.

`vehicle_cabin.py` supplies shared cabin/tunnel hardpoints. `aurora_cabin.py` authors editable trim and controls; `aurora_cabin_exterior.py` binds fitted windows, mirrors and wipers. The full generator uses these same modules. A cabin-only change can first be generated into a fresh candidate directory with `aurora_cabin.py --master <source.blend> --output <candidate-directory>` through Blender's background Python runner. Review that candidate before explicit SHA-guarded promotion. The stock transmission case and bellhousing fit inside the shared tapered structural/trim tunnel.

Moving anchors include `wheel_fl/fr/rl/rr`, `wheel_spin_fl/fr/rl/rr`, `cockpit_steering` and the shared suspension/driveline joints. Godot solves rack, rigid links, telescoping dampers and shafts against the exported construction contract. It uses the existing driving simulation's body pose and road heights; the visual pose respects the authored travel limits. The on-track suspension is a constrained presentation rig. Workshop exports additionally retain motion/heat/cutaway metadata.

Rebuild with the tested Blender 5.3.0 and Godot 4.7.2:

```text
node tools/godot-assets/build_aurora.mjs --work=<work-directory>
blender --factory-startup --background --disable-autoexec --threads 2 --python-exit-code 1 --python tools/godot-assets/aurora_review.py -- --master art/vehicles/aurora/Aurora-S1.blend --output <review-directory> --lighting neutral --renderer eevee
```

An ordinary build exports the existing master and never regenerates or saves over it. Regeneration creates a separate candidate; promotion requires the earlier master SHA256 and all source, exported-geometry and staged Godot gates. See [the production workflow](../../../docs/3d-production.md) for candidate review, explicit promotion, history and recovery. Use one heavy Blender job at a time on the tested 16 GB workstation.

Verification covers raw/evaluated/exported geometry, actual panel gaps and seals, wheel pivots, sampled tyre clearance against the imported static body/interior/chassis, rigid-link closure and workshop animation. GLB metadata preserves semantic part ownership after material batching. Complex self-intersection checks have bounded coverage, and cross-part contacts need their own constructive rule; zero reported blockers is not an exhaustive collision proof. Preview images are actual Blender/Godot output.

The earlier full model had 628,150 triangles and 528 zero-area triangles. The preceding body/mechanics release is documented in [its dated results report](../../../docs/aurora-production-results.md). The later working-cabin and steering changes are documented in [the cabin results](../../../docs/aurora-cockpit-results.md). A showroom FPS value is not a race-performance measurement.

### Earlier build previews

![Exterior](previews/front.png)
![Cockpit](previews/cockpit.png)
![Engine](previews/engine.png)
