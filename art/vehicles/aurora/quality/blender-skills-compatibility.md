Blender-skills review for APEX — 2026-11-16

Reviewed upstream [EL4CTEO/blender-skills](https://github.com/EL4CTEO/blender-skills/tree/b1b21dfb73bc40b874ebf2aa12645931bfed3523), exactly commit `b1b21dfb73bc40b874ebf2aa12645931bfed3523` (release 1.3.1, commit date 2026-11-14). The source remains under `D:\APEX-Art\skills-review\upstream`; its working tree is clean. Nothing was installed into global/project skill folders. The initial compatibility review did not open/edit APEX project files; separately authorized follow-up work added source protection, a build wrapper and production documentation. MIT LICENSE is retained in the source tree and must accompany copied substantial portions.

Recommendation: use the newly verified portable Blender 5.3.0, retain 4.5 LTS for existing work, and integrate a small explicit build/QA/export adapter. Do not install the whole skill collection or import its AGENTS.md as project rules. The upstream instruction “Run scripts; don't read them” was not followed: the requested code and dependency closure were read before any helper execution.

Blender 5.3.0 is the official current stable release, dated November 10, 2026, corroborated by the [official release announcement](https://www.blender.org/press/blender-5-3-release/), [official developer release list](https://projects.blender.org/blender/blender-developer-docs/src/branch/main/docs/release_notes/index.md), and the [official release directory](https://download.blender.org/release/Blender5.3/). The main `/download/` page returned a Cloudflare 403 in this environment; the official release directory and checksum file were fetched directly. No daily/alpha build was selected.

| Verified runtime | Value |
|---|---|
| New executable | `D:\APEX-Tools\Blender\5.3.0\blender-5.3.0-windows-x64\blender.exe` |
| New runtime | Blender 5.3.0; build `02f0899d78e3`, 2026-11-10 |
| ZIP source | `https://download.blender.org/release/Blender5.3/blender-5.3.0-windows-x64.zip` |
| ZIP bytes | 425,299,259 |
| ZIP SHA256, matched before extraction | `3ac567a63d59d9934f7b9213bfb27ba05760e1fb366f8f55c381573ec3eabfa8` |
| Official checksum | `https://download.blender.org/release/Blender5.3/blender-5.3.0.sha256` |
| New executable SHA256 | `6670c69fbb562c0fd1fae1e35f5413a90781cdf7d44af151ee4c9c3b82a38174` |
| Expanded archive bytes | 992,912,801 |
| Preserved old runtime | Blender 4.5.16 LTS; build `3f6797307da5`, 2026-11-10 |
| Old executable | `C:\Users\dalog\Documents\Codex\2026-11-14\new-chat-2\work\cgi15\tools\blender-4.5.16-windows-x64\blender.exe` |

The upgrade used only the portable ZIP on D:. No installer, file association, PATH, add-on, MCP, user preference or startup scene change was made. The new executable was first launched with `--background --factory-startup --disable-autoexec --version`; all later checks used those same isolation flags plus an explicitly reviewed script. No render heavier than one 64×64 Workbench frame or one 32×32 CPU bake at one sample was performed.

The review covered all ten requested SKILL.md files, their scripts and references. Exact file hashes are in `provenance.json`. Script/dependency inventory:

| Skill | Reviewed executable code and local dependencies |
|---|---|
| core | `run_in_blender.py`, `env_report.py`, `_bpyx.py`; references `api-changes-5x.md`, `bpy-patterns.md` |
| hardsurface-modeling | `apply_stack.py`, `_bpyx.py` |
| retopology-uv | `auto_retopo.py`, `uv_pack.py`, `texel_density.py`, `_bpyx.py` |
| pbr-materials | `build_pbr_material.py`, `_bpyx.py`; `pbr-values.md` |
| texturing | `smart_material.py`, `decal.py`, `_bpyx.py`; `trims-tiling-painting.md` |
| texture-baking | `bake_maps.py`, `_bpyx.py` |
| animation | `retarget.py`, `loop_check.py`, `bake_action.py`, `_bpyx.py` |
| game-optimization | `mesh_stats.py`, `make_lods.py`, `_bpyx.py` |
| export-pipelines | `export_asset.py`, `_bpyx.py`; all four engine reference documents |
| asset-qa | `qa_check.py`, `review_shots.py`, `_bpyx.py` |
| Referenced rig checks | `blender-character-rigging/scripts/rig_check.py`, its conditional dependency `bind_mesh.py`, `_bpyx.py` |
| Shared and install review | `shared/_bpyx.py`, `install/install.ps1`, `install/install.sh`, README, LICENSE, AGENTS.md |

All 26 distributed `_bpyx.py` copies match the reviewed shared helper byte-for-byte: SHA256 `90f44d70198b199cd922e4e57f7e55c56a3041d3a498ef7d444b019f9795d2ff`. The inspected helper code depends only on Blender's `bpy`, `bmesh`, `bpy_extras`, `mathutils`, `addon_utils`, bundled NumPy, and Python standard-library modules. No pip installation, network call, credential access or downloaded executable is present in this reviewed helper closure. The host runner uses `subprocess.run` with an argument list, not a shell. Optional gltfpack, paid retarget tools, MCP, external validators and external engine importers mentioned in prose were not installed or executed. Upstream tests, unrequested skills and other repo tooling were not audited or run.

Real API probes and 20 small synthetic helper scenarios were run in factory scratch scenes on both binaries. Blender 5.3.0 ran all 20 successfully. Blender 4.5.16 ran 14 and failed six with the exact incompatible API errors below. Evidence: `evidence/api-4.5.16-LTS.json`, `evidence/api-5.3.0.json`, `evidence/smoke-*/results.json`, and logs. The probe/smoke source is retained as `api_probe.py` and `smoke_reviewed.py`. These establish small-path compatibility, not production asset quality, high-poly performance, target-engine acceptance or every option of each script.

| Area | Blender 4.5 LTS | Blender 5.3 / required adjustment |
|---|---|---|
| New materials | `node_tree` is None until `use_nodes=True`; PBR builder and decal fail without it; bake also needs existing node materials | Nodes exist by default; upstream builder and decal smoke passed |
| Noise output | `Fac`; smart_material fails on `Factor` | `Factor`; upstream smoke passed |
| QA review sheet | `image_settings.media_type` absent; review_shots fails | `media_type="IMAGE"` exists; 64px review PNG written and visually inspected |
| EEVEE | `BLENDER_EEVEE_NEXT` | `BLENDER_EEVEE`; select by version/valid enum if supporting both |
| Boolean fast solver | `FAST`; EXACT and MANIFOLD also available | `FLOAT`; EXACT and MANIFOLD still available. Default EXACT stack passed both |
| Geometry Nodes inputs | modifier ID properties, e.g. `mod[socket.identifier]` | `mod.properties.inputs.<identifier>.value`; not portable back to 4.5 |
| Compositor | `scene.node_tree` | `scene.compositing_node_group` / compositor effects; old property removed |
| Animation | Slots and `action_get_channelbag_for_slot` already exist, as does legacy `action.fcurves` | `action.fcurves` removed; `action_ensure_channelbag_for_slot` and `channelbag.fcurves.ensure` exist only in 5.3 among these tested runtimes |
| Retarget helper | Fails at missing `action_ensure_channelbag_for_slot` | Upstream retarget smoke passed |
| GLB basic | Plain preset passed | Plain preset passed |
| Web GLB preset | Fails on unsupported `export_meshopt_compression_enable` | Meshopt preset passed; output declares `EXT_meshopt_compression`, so viewer must supply decoder |
| WebP/KTX2 kwargs | `export_image_add_webp`, `export_image_webp_fallback`; no native meshopt/KTX2 kwargs seen | New `export_image_add_compressed_images`, `export_compressed_images_type`, `export_compressed_images_fallback`; old WebP kwargs removed |
| Other 5.x guidance | No `gpu.init`, built-in LoopTools operators, quad-sphere operator or `convert_rotation_mode` found | Those exist in 5.3; do not paste this guidance into 4.5 scripts |
| UV Minimum Stretch | `MINIMUM_STRETCH` exists | Also exists; seam/UV principles apply to both |

Helpers that ran on both versions: environment report; mesh statistics; QA on a UV/material-equipped cube (12 tris, pass true, only expected ground-plane warning); texel-density measurement; smart UV unwrap/packing; default hard-surface EXACT stack; one LOD; planar retopology; self-baking existing node materials (base color, roughness, metallic, normal, AO plus packed ORM); plain GLB; loop check; action listing/bake; rig check. Quadriflow/voxel retopo, alternate UV options, high-to-low cages, real skins, root motion, FBX/USD round trips, image texture exports, KTX2 and target web decoder loading were statically reviewed but not exercised by this smoke.

Useful APEX practices independent of the helpers: model real silhouette and proportions first; apply scale before distance-sensitive operations; use bevel/weighted normals on editable source and triangulate identically for baking/export; keep hard edges at UV seams; use one planned UV layout with sufficient pixel gutters and common texel density; tag BC/emissive sRGB and normal/ORM data Non-Color; use OpenGL normals and R=AO/G=roughness/B=metallic for glTF; bake procedural effects into textures; preserve a source scene and export a copy; measure the actual GLB and inspect its appearance in the real viewer. The upstream suggested platform budgets are heuristics, not measured APEX requirements.

Additional source-container verification found that Blender 5.x writes `BLENDER17-01v0503`, a 17-byte file header with 32-byte block headers, whereas historic files use 12-byte file headers with 20/24-byte blocks. This was checked against an actual uncompressed 5.3 factory scene and the [official file-header definition](https://raw.githubusercontent.com/blender/blender/v5.3.0/source/blender/blenloader_core/BLO_core_blend_header.hh) and [block-header definition](https://raw.githubusercontent.com/blender/blender/v5.3.0/source/blender/blenloader_core/BLO_core_bhead.hh). The local source protection supports both layouts and gzip; generated candidates explicitly use `compress=False` because Python 3.13's standard library cannot validate Zstd compression. This is a structural container check; Blender source/geometry QA remains a separate requirement.

Minimal useful integration for the new 5.3 runtime:

1. Keep an explicit executable path and pinned source SHA in the build manifest; call Blender directly with `--background --factory-startup --disable-autoexec --python-exit-code 1`. Avoid the upstream auto-discovery runner unless amended: it searches PATH/newest directories and omits `--disable-autoexec`.
2. On an export copy with explicit object names, call `qa_check.run`, `mesh_stats.run` and `texel_density.run`; preserve JSON evidence. Use `review_shots` for shape/topology views, and a separate lit render for actual PBR appearance. Workbench “material” shows display colors, not the complete PBR shader.
3. Use `uv_pack` only when authoring intended UVs; use `build_pbr_material` for a newly named material/texture set; use `bake_maps` with explicit map list, UV, cage/extrusion and output directory. Re-run QA after topology changes, then export plain GLB first. Enable meshopt only after the APEX loader is known to decode its extension.
4. Keep retargeting, automatic retopo and LOD generation optional. They do not replace silhouette, edge-flow, deformation or engine review. No whole-repo installation is necessary for this integration.

Security and correctness caveats found by source inspection:

- Explicit names matter: `_bpyx.objects()` otherwise selects selected/visible objects. Several mutating helpers operate on shared mesh/material data, so a live production scene is a poor execution target.
- `build_pbr_material.run` clears all nodes of an existing material with the requested name; that material can be shared by unrelated objects. Prefer new unique materials on a copy. It assigns slot 0 only; it does not redesign all face/material assignments.
- `smart_material.build_group` clears and rebuilds the global `TX_Layers` group, affecting all its users. Removal deletes nodes with the `TX_` prefix. Treat the group/prefix as owned and isolated; its curvature estimate is not a substitute for a real reviewed bake.
- `apply_stack` replaces `HS_` modifiers and changes cutter visibility; `auto_retopo` hides the source; `make_lods` can clean/rename source geometry and deletes any pre-existing object with a generated LOD name. Use a scratch export scene and reserved names.
- `bake_maps` restores render engine and temporary links/nodes, but leaves sampling/device/bake/UV/selection state changes. It can create node-less materials on 4.5. Missing maps in `--pack-orm` use defaults (AO=1, roughness=.5, metallic=0), so request every intended channel explicitly. Curvature is derived from tangent normals and can include UV/tangent artifacts.
- `review_shots` restores many scene properties, but does not restore original object colors changed in wire mode or image output format. Its PNG and source file are evidence of the scratch check, not a color-managed beauty render.
- QA has limits: UV overlap uses a coarse 128×128 raster; z-fight/floating checks sample geometry and are skipped above 300k tris; UV/material checks use base mesh data while topology can be evaluated; floating parts can be intentional. Its `ok:true` means the script ran; use its separate `pass`/errors/warnings and visual inspection.
- Export expands to children/armature and can include more than the named mesh. Its GLB summary is useful metadata, not a Khronos Validator or an engine round trip. Procedural smart-material nodes need a bake/rebuild before game delivery.
- The reviewed installers replace existing matching skill folders (including recursive deletion) and default to user-wide agent directories. They were read only, never run.

The exact official ZIP checksum, executable checksum, reviewed-source hashes and evidence hashes are captured in `provenance.json`; Blender download provenance is also written to `D:\APEX-Tools\Blender\5.3.0\provenance.json`.
