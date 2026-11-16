# Aurora S1 remodel implementation plan

> **For agentic workers:** use superpowers:executing-plans to implement this plan.

**Goal:** Replace the angular Aurora asset with a detailed, recognizable Blender-built game car.

**Architecture:** A deterministic bpy builder owns the editable master and exports full/player/AI variants and detached assemblies. Stable Godot anchors remain compatible with existing presentation.

**Tech Stack:** Blender 4.5.16, Python/bpy, glTF 2.0, Godot 4.7.2.

**Spec:** docs/superpowers/specs/2026-11-16-aurora-remodel-design.md

## Global constraints

- Keep all other cars, maps and uncommitted migration work intact.
- Metres, source dimensions, +Y up/+Z nose in Godot; runtime wheel/steering pivots preserved.
- Real geometry and exported materials; preview images must depict the actual asset.
- Use two Blender CPU threads and serial rendering. Keep temporary logs/renders out of Git.

## Review focus

- Arches must remain open; wheel motion must not rotate fixed calipers or suspension.
- A-pillar/glass normals and cabin detail must work from the driver's eye.
- Transparent glazing must not hide seats or produce sorting artifacts in Godot.
- Material batching must preserve every moving anchor and workshop component category.
- Export must preserve paint selection, exact dimensions and existing nine cars.

## Tasks

- [x] Build tools/godot-assets/aurora_remodel.py and editable master; validate body/wheel bounds and real mesh contents.
- [x] Inspect actual studio front/rear/cabin/engine/underbody renders; fix visual defects.
- [x] Export full/player/AI and workshop variants; import with Godot and check anchors/materials/motion.
- [x] Capture actual garage/cockpit and measure representative render load; deliver master and images.

## Ledger

2026-11-16: user narrowed work to the first car. Existing native migration is uncommitted and preserved. Chosen standalone bpy rebuild; no further modifications to menus/network/economy in this task. Temporary Blender files go to D: to avoid low C: space. No image-generation mockups are used.

Implementation: editable master has 1,920 named mesh parts and 621,192 full-detail triangles. Player export has 99 material/anchor batches and 326,245 triangles; AI has 59 batches and about 102,000 triangles. Six workshop systems have three hardware variants each. Embedded woven cabin normal texture uses explicit UVs.

Independent review found and corrected actual hatch gaps, tyre typography, spring/liner overlap, concealed driveline, floating steering buttons and detached animated valve/gear components. Hidden descendants are collected before export pruning, fixing a reproduced orphan/None-anchor failure. The full car test verifies these hierarchy contracts and exact four wheel locations.

Verification so far: new geometry test red on original asset, then budget red at 650,184 triangles, green at 621,192; all five exporter/catalog tests green; all 218 GLBs validate. Native renderer test deliberately failed on a blank wall capture and was corrected to an unobstructed camera, with a visible-image check added. Native 1600x1000 showroom: 11 checks pass, about 75 FPS on RX 590 (75 Hz limited), 107 draw submissions before native shadow-layer adjustment; this is not an eight-car racing benchmark. Latest mirror correction and final exported package/render review remain pending.

Final evidence: 1,926 mesh parts; 628,150 full-detail triangles; 330,135 player triangles/100 batches; 102,594 AI triangles. Crowned hatch closing geometry and outward normals are checked explicitly. Seven actual Blender views reviewed; independent closure found no remaining important defect in refreshed native exterior/cockpit frames. Explicit livery offsets now bypass only the old native expansion workaround for art revision 2; legacy Nord behavior is verified separately. Native Full HD showroom: 15 checks/0 failures, ~74.98 FPS at the 75 Hz limit, wall-frame p95 13.94 ms, 108 draw submissions (automatic mesh LOD active). This measures one showroom car, not an eight-car race. Aurora thumbnail was regenerated from the current native model.

Delivery: editable master, full/player/AI GLBs, 18 detached workshop variants, final preview images, standalone rebuild scripts and geometry validation live under art/vehicles/aurora and tools/godot-assets. The full native project and its integration edits remain in the existing migration worktree; this asset package can be published independently without claiming the complete port is finished.
