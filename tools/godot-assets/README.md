# Native Godot asset pipeline

This tool exports the project's actual procedural Three r160 geometry into native
glTF 2.0 assets. No browser, WebView, rendering server or downloaded replacement car
is included in the game. Runtime adapters are GDScript.

## Rebuild

Node 22+, Blender 4.5 LTS and Godot 4.x are required. From this folder:

```powershell
npm ci
node build.mjs --blender="C:/Tools/Blender/blender.exe" --godot="C:/Tools/Godot/godot.exe"
```

The build runs source export, car refinement/batching, subsystem refinement and
validation **sequentially**. Each Blender process uses two threads and does no
rendering. `npm test` checks generated assets as well as exporter behavior.
`node polish.mjs --kind=assemblies --resume --blender=...` resumes completed jobs
without applying bevels twice. Raw intermediate files/logs stay in ignored `work/`.

Individual source exports:

```powershell
node export.mjs --kind=cars --id=aurora
node export.mjs --kind=tracks
node export.mjs --kind=assemblies --tiers=all
node export.mjs --kind=assemblies --id=volt --section=engine --tiers=all
```

Full runs use a pinned random stream for procedural texture noise and spectators.
Source texture requests decode the actual local PBR files and fail on missing
images. A real Canvas 2D implementation preserves text, alpha and pixels. Tests
decode image pixels from GLB; a nonempty PNG alone is insufficient validation.

## Blender workshop assemblies

To stage the detached Aurora and Veloce hardware from their editable Blender
masters, use Blender 5.3 with the assembly exporter:

```powershell
blender --background --factory-startup --threads 2 --python-exit-code 1 --python workshop_assemblies.py -- --output E:/APEX-workshop-assemblies
```

Use `--car`, `--sections` and `--tiers` to limit a rebuild. The output contains
stock, tier 1 and tier 2 GLBs for the Veloce engine and each car's gearbox,
suspension, chassis and brakes. The Aurora engine continues to use
`aurora_export.py`. Validate the staged assets before replacing the runtime
copies and refresh their manifest entries from the binary GLBs.

Suspension and chassis keep the original vehicle coordinate frame and wheel
pivots. The renderer can frame either axle at its authored wheelbase position.
The models include the exposed hub and brake packages, while the wheel geometry
stays in the complete vehicle. Gearbox views contain the transmission pack.

## Runtime contract

All transforms retain source metres, +Y up, +Z vehicle nose, +X left/driver side.
The asset manifest is `res://assets/manifest.json`, separate from game data.

| Asset | Purpose |
|---|---|
| `cars/{id}.glb` | Every named exterior/cockpit component, independently inspectable |
| `cars/{id}-player.glb` | Same complete detailed triangles, grouped by finish and animation anchor |
| `cars/{id}-race.glb` | Grouped AI exterior; actual interior geometry omitted |
| `tracks/{id}.glb` | Complete static road, terrain, structures and local textures |
| `tracks/{id}-instances.glb` | Shared authored prop prototypes |
| `tracks/{id}-instances.json` | Exact source prop matrices/colors in 128 m cells |
| `tracks/{id}.json` | Full one-metre TrackData samples and track metadata |
| `assemblies/{id}/{section}.glb` | Factory detached subsystem |
| `assemblies/{id}/{section}-tier1.glb`, `-tier2.glb` | Actual upgraded subsystem hardware |

Stable car nodes: `Shell`, `Cockpit`, `Glass`, `cockpit_steering`,
`wheel_fl/fr/rl/rr`, `wheel_spin_fl/fr/rl/rr`, and `active_wing` where present.
Source visibility, mechanism motion, sensors, explosion vectors and component
category/tier are glTF extras. Godot imports these under node metadata `extras`.
`assets/native_assets.gd.apply_source_visibility(root)` restores/ flattens them.
The same helper's `attach_track_instances(track_root, id)` adds native MultiMesh
props after loading the static map. Godot does not support Three r160's
`EXT_mesh_gpu_instancing`, so the pipeline never requires that extension.

`assembly_motion.gd.install_components` combines per-category upgrade groups for
mixed setups; it does not choose one all-upgraded assembly based on the highest tier.
The helper's `configure`/`apply` follows exported roles and stable pivots.

Hard-surface refinement adds a bounded 2.5 mm/two-segment angle bevel and weighted
normals only to suitable closed components. Open body panels, glass, decals,
cloth, tyre surfaces, gaskets, springs, gears and precision discs preserve their
authored topology. Body finishes gain a clearcoat surface. Source axes, silhouettes,
UVs, texture images and animation anchors are retained.

## Verification

`validate.mjs` validates every generated GLB buffer/accessor and catalog count.
Native validation scripts under `validation/` exercise Godot's own GLTFDocument,
all wheel/cockpit pivots, spatial MultiMesh transforms/colors, and operative
workshop transactions and bench behavior. MultiMesh transform readback must run
with a real renderer: Godot's headless dummy renderer returns identity transforms.
Small native GPU preview scripts are available; they do not render during rebuild.

## Provenance

Car, subsystem and track geometry derives from this repository's model factories
and editable Blender masters. The workshop exporter adds detail at the authored
assembly hardpoints. Existing project textures are reused. Poly Haven PBR and
HDR assets are CC0. Original attribution is retained in
`assets/ASSET_SOURCES.md`. No third-party car model has been substituted.

References: [Godot glTF import](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/available_formats.html),
[Three r160 exporter source](https://github.com/mrdoob/three.js/blob/r160/examples/jsm/exporters/GLTFExporter.js).
