# Aurora editable-source pipeline

The authored source is `art/vehicles/aurora/Aurora-S1.blend`. An ordinary build
exports that file; it never invokes the procedural generator or saves over the
master. Export simplification and material batching happen in disposable scenes.

Blender 5.3.0 is the tested runtime. Select it with `--blender=...`, `BLENDER_BIN`
or `BLENDER_EXE`. On the production workstation the wrapper detects the verified
portable copy at `D:\APEX-Tools\Blender\5.3.0\blender-5.3.0-windows-x64\blender.exe`
when present; other machines fall back to `blender` on PATH. `--python=...` or
`PYTHON_BIN` selects the standard-library Python source/geometry tools.
The native gate selects Godot with `--godot=...`, then `GODOT_BIN`, then the
installed `D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe`
when present, then `godot` on PATH. Set `GODOT_BIN` when invoking the broader
`build.mjs` entry, which does not forward its `--godot` option to this wrapper.

```powershell
# Export the existing authored file; leave enough work space for retained reports.
node tools/godot-assets/build_aurora.mjs --work=D:\APEX-Art\aurora-builds

# Make a candidate for review. This does not install production assets or master.
node tools/godot-assets/build_aurora.mjs --regenerate --work=D:\APEX-Art\aurora-builds

# Review an existing artist-edited file in a new run, without installation.
node tools/godot-assets/build_aurora.mjs --candidate=D:\APEX-Art\reviewed\Aurora-S1.blend --work=D:\APEX-Art\aurora-builds
```

Each run has a new `run-<timestamp>-<id>` directory containing `candidate` when
requested, exported GLBs, QA JSON and `build-report.json`. Generator parameters
default to `art/vehicles/aurora/parameters.json`; use `--parameters=...` for an
explicit alternative. Failed candidates and reports remain available.

To replace the authored master, record its SHA256 **before** candidate generation
or review, then pass that exact snapshot hash:

```powershell
$beforeSha = (Get-FileHash art/vehicles/aurora/Aurora-S1.blend -Algorithm SHA256).Hash.ToLower()
# Retain $beforeSha while reviewing the candidate. Then promote those exact bytes:
node tools/godot-assets/build_aurora.mjs --candidate=D:\APEX-Art\reviewed\Aurora-S1.blend --promote-generated --expected-master-sha=$beforeSha --work=D:\APEX-Art\aurora-builds
```

With `--candidate`, promotion stages the exact supplied file and never invokes
the generator. `--candidate` and `--regenerate` conflict. Without `--candidate`,
`--promote-generated` generates a fresh candidate before checking and promoting
it. A missing/stale before-snapshot hash refuses replacement. Input and staged
candidate hashes are checked again after QA and before promotion; a later artist
save refuses installation and remains intact.
`asset_sources.py` stages and structurally validates the new `.blend`, keeps a
hash-verified prior `.blend` under the retained work history, and uses an atomic
rename for the master. The source manifest records source and generator-parameter
hashes. Generated candidates use `compress=False`: both historic 12-byte and
Blender 5.x 17-byte uncompressed container layouts, plus legacy gzip, are checked.
Zstd candidates are refused by the Python 3.13 standard-library validator.

Every install requires Blender source QA, GLB geometry QA for full/player/race
and all eighteen assembly exports, and the Aurora detail/pivot regression test.
When the native project exists, the order is deliberately fail-fast:

1. Export only the three car variants, check their GLBs and detail/pivot contract.
2. Run native staged car geometry, swept tyre clearance and rigid-link motion QA
   on full/player/race before exporting the assemblies.
3. Export all eighteen assembly GLBs and check each with geometry QA.
4. Run staged native workshop import/motion QA on all eighteen assembly variants.
5. Check catalog dimensions/handling compatibility, stage installation, then
   promote the exact checked source when requested and commit the staged assets.

The native commands use the run's export directory, not previously installed
assets. The equivalent direct commands are:

```powershell
$nativeRoot = 'games/apex-grand-prix-godot'
$exportDir = 'D:\APEX-Art\aurora-builds\run-EXAMPLE\export'
godot --headless --path $nativeRoot --script res://tests/vehicle_geometry_test.gd -- --assets-dir=$exportDir --cars-only --all-variants
godot --headless --path $nativeRoot --script res://tests/vehicle_geometry_test.gd -- --assets-dir=$exportDir --assemblies-only
```

An installation cannot silently skip missing Godot. Nonzero exit, `ERROR:` or
`SCRIPT ERROR:` output, or a missing/failed `VEHICLE_GEOMETRY_TEST` summary blocks
installation. Captured native output and engine logs remain under `run/qa`.
Candidate-only review exports and checks all twenty-one GLBs but explicitly skips
factory native physics so geometry variants remain reviewable; its report says
`native_geometry_gate.status: "skipped"` and `qa_status: "review"`. Promoting a
variant whose length, width, wheelbase, track, tyre radius or steering limit
differs from the native catalog is refused; handling data is never auto-adjusted.

The source hash is checked again after export. Any blocker prevents promotion and
asset installation. Warnings and partial intersection coverage remain visible as
`qa_status: "review"`; that is not a complete intersection or visual acceptance
claim. Inspect silhouette, panel gaps, smooth shading, fitted parts, real material
appearance and target-engine behavior separately.
Render manifests record the exact source SHA256, Blender version, camera,
lighting, settings and image hashes. A previous revision's images do not prove a
new source revision. Cabin/engine/underbody cutaways explicitly list hidden
groups; exposed cutaway ends are not evidence of floating parts. EEVEE glass can
retain stochastic noise and low-sample Cycles denoising can soften tiny details.
The standard views do not expose every internal gear/contact or prove complete
intersection coverage; use the source/export and native gates for those scopes.

All target files are prepared before promotion/install. The asset manifest uses
revision 3 and counts/hashes read from the actual new GLBs, including mesh
instances, unique meshes, surfaces, vertices, triangles, materials, textures and
world bounds. Previous procedural refinement/count records are removed. Existing
names, cockpit layout and unrelated vehicle metadata remain intact.
Export copies preserve UV coordinates and custom normals. If a material join
retains UV data but loses its active UV selection, the exporter restores that
selection before computing tangents; it does not remodel the source to silence
the glTF exporter's generic triangulation warning.

Textures and previews are copied only with explicit `--textures=DIR` and
`--previews=DIR`. Existing artist textures/previews are preserved by default.
Do not run another writer or save the master during a promotion. A power loss
between the separate source/manifest renames can require reconciliation against
the recorded hashes. Source promotion and asset installation are not one global
atomic transaction. If asset installation fails after promotion, the wrapper
restores the verified prior master and exact prior source manifest only while
their hashes still match this promotion. Intervening artist saves are preserved.
If rollback cannot finish, retained history/`.prior` copies and
`source-recovery.json` record the required recovery; do not claim a completed
global commit from a partial result.

# Pinned workflow reference

The reviewed reference is [EL4CTEO/blender-skills at
b1b21dfb73bc40b874ebf2aa12645931bfed3523](https://github.com/EL4CTEO/blender-skills/tree/b1b21dfb73bc40b874ebf2aa12645931bfed3523),
release 1.3.1, MIT. The relevant core, hard-surface, UV, PBR, texturing, baking,
animation, optimization, export and QA instructions and executable dependency
closure were inspected before use. No global skill installation or MCP is
required. Preserve its MIT notice if copying substantial source portions.

The useful principles are editable source versus export copies, scale-aware
bevels, identical bake/export triangulation, UV seams at hard edges, explicit
texel density and padding, Non-Color normal/ORM textures, OpenGL tangent normals
and R=AO/G=roughness/B=metallic packing for glTF. Upstream helpers can mutate shared
materials, named modifiers and LOD objects; use them only with explicit ownership
in a disposable scene. Shader wear must be baked/rebuilt as exportable textures.

Blender 4.5 remains usable for several QA/UV/bake paths, but the upstream 5.x code
is not generally compatible: implicit material nodes, Noise `Factor`, EEVEE enum,
render `media_type`, action channelbag helpers, GN modifier input properties and
meshopt/KTX2 export options differ. Portable 5.3 was checksum-verified from the
[official release directory](https://download.blender.org/release/Blender5.3/);
the prior 4.5 installation is preserved.

# Runtime budget and verification

Run a first import on a fresh clone before native checks:

```powershell
godot --headless --editor --path games/apex-grand-prix-godot --import --quit
powershell -NoProfile -ExecutionPolicy Bypass -File tools/native-build.ps1 -GodotPath <godot-executable>
```

The race renderer groups eligible opaque rigid mechanism meshes by material into
an `ArrayMesh` with a `Skeleton3D`/`Skin`. The original named pivots remain the
authoritative pose hierarchy. Springs and other deforming, transparent or
unsupported meshes keep their original rendering. Unexpected nonrigid motion
restores the original draw layers. GPU-baked posed vertices are checked against
the individual source meshes; this optimization does not remove geometry.
The synchronized race path consumes the exact model poses produced by the rig.

Road-height lookup uses the driving simulation's existing track-segment hint;
scalar rack calculations and exact rigid-parent caches avoid repeated full-track
scans and redundant solves. Road-height and full-link-transform parity checks
guard the original movement. No driving-force formulas are changed.

High now defaults to 2x MSAA; cinematic retains 8x and low disables it. High's
shadow and environment settings remain active. Explicit 4x stress measurements
are separate from the new default. Eight-car benchmarks render the complete
track and HUD at 1920x1080, uncapped, without adaptive resolution or profile
writes. Samples await `RenderingServer.frame_post_draw`, check actual rendered
frame counts and nonblank images, and cover chase, hood, cockpit and TV cameras.
An unfocusable 32px window keeps Windows from suppressing background draws.
This measures the rendered workload, not input-to-display latency or every track.

See [the measured results](aurora-production-results.md) for the hardware,
comparable old/new assets, frame-time distributions and remaining limitations.

The actual player-asset rig review scene can be opened in the editor or run with:

```powershell
godot --path games/apex-grand-prix-godot res://tests/vehicle_review.tscn
# Optional finite capture; exits after rest / left+jounce / right+rebound.
godot --path games/apex-grand-prix-godot res://tests/vehicle_review.tscn -- --capture=D:/APEX-Art/pose-review
```

Keys 1/2/3 choose those poses; C toggles the body cutaway. This scene uses the
same imported player GLB and rig as production and never accesses user saves.
It is excluded from the Windows game package together with other test resources.
