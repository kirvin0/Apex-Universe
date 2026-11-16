# Aurora Production Implementation Plan

> **For agentic workers:** use focused independent domain agents for exported geometry QA, upstream compatibility and native validation; the primary owns authoring, geometry and installation. Execute continuously under the user's explicit implementation instruction.

**Goal:** repair the actual Aurora authoring-to-Godot pipeline and deliver a measurably and visibly improved vehicle with preserved sources.

**Architecture:** shared pure-Python vehicle parameters and construction surfaces feed Blender authoring. A protected editable master feeds evaluated export copies, semantic geometry QA, multiview review and the existing Godot asset loader.

**Tech Stack:** official stable Blender + retained 4.5 LTS, Python standard library/bpy/bmesh, Node existing tools, GLB, installed Godot.

**Spec:** `docs/superpowers/specs/2026-11-16-aurora-production-design.md` and user's complete attached brief.

## Global Constraints

- Preserve original and untracked work; no automatic overwrite of artistic edits.
- Use the existing project and working pipeline, no MCP or parallel demonstration system.
- Review external code/dependencies before execution; use official verified Blender distribution.
- No silent physics changes. Preserve baseline dimensions and steering49 degrees.
- Real files, rendered images, repeatable tests and actual race measurements underpin claims.

## Review Focus

- Parameter changes preserve shared axle/panel/mount alignment rather than only rescaling an exported mesh.
- Very thin cylinders and bevel evaluation never produce collapsed triangles.
- Saved artistic master edits survive an ordinary rebuild and a conflicting generation is refused.
- Legacy cars retain their loader, pivots, material offsets and game behavior.
- QA distinguishes intentional sheets/contacts from actual defects and never labels skipped coverage complete.

### Task 1: Safety and reproducible baseline
- [x] Snapshot tracked/untracked files and existing build, verify archive and SHA manifest.
- [x] Record before geometry/contacts/renders and native race baseline.
- [x] Pin/review requested external skills and official Blender upgrade.

### Task 2: Shared vehicle construction contract
Files: `tools/godot-assets/vehicle_geometry.py`, `test/test_vehicle_geometry.py`, `art/vehicles/aurora/parameters.json`.
- [x] RED tests for body contour projection, shared aperture edges, axle centers, dimensions and full steering/suspension ranges across parameter variants.
- [x] Implement parameter validation, shared smooth body/aperture surfaces and anchor/pose generation.
- [x] GREEN tests and JSON contract consumed by Blender and Godot.

### Task 3: Source ownership and authoring
Files: `asset_sources.py`, source tests, `aurora_remodel.py`, `aurora_export.py`, `build_aurora.mjs`.
- [x] RED tests: ordinary build preserves artist changes, conflicting promotion fails, evaluated output leaves modifier master intact.
- [x] Rebuild body panels and dependent details from construction contract.
- [x] Resolve thin-cylinder/bevel degeneracy at construction and preserve all authoring modifiers.
- [x] Reallocate repeated microgeometry; implement intentional visual hardware variants and useful PBR/UV/baking.
- [x] Export evaluated copies, recompute complete metadata and install only after QA.

### Task 4: Geometry QA
Files: `geometry_qa.py`, `test/test_geometry_qa.py`, Blender source/evaluated QA and reports.
- [x] RED fixtures for degenerate/index/normals/topology/duplicate/contact failures and deliberate open surfaces.
- [x] Implement scale-aware validation on raw/evaluated/exported meshes, contact and motion checks.
- [x] Confirm old artifact fails meaningful rules and new artifact passes; report limits precisely.

### Task 5: Visual acceptance
Files: `aurora_review.py`, existing preview package and QA reports.
- [x] Render front/rear/side/top/perspective and connection details under neutral and studio lighting.
- [x] Inspect images, repair real surface/connection defects, repeat affected checks.
- [x] Preserve before/after images and complexity/contact reports.

### Task 6: Native integration and race verification
Files: `vehicle_geometry.gd`, native tests/validation scene/benchmark and narrow integration in `race_view.gd`.
- [x] Validate actual imported model geometry contract, pivots and material hierarchy.
- [x] Exercise steering, motion, braking and suspension presentation using actual physics inputs; preserve legacy behavior.
- [x] Benchmark eight real cars plus real track, report frame-time distribution/hardware/render conditions.
- [x] Run native and browser regression suites; record unresolved physical-model limitations.

### Task 7: Review and deliver
- [x] Fresh independent review and meaningful fixes verified REDв†’GREEN.
- [x] Scope Git changes, scan for secrets/caches, commit appropriate production project files and verify remote publication per repository rules.
- [x] Deliver concise before/after evidence and explicit remaining defects; do not substitute counts for visual quality.

## Acceptance record

Measured results and explicit scope limits: `docs/aurora-production-results.md`. Factory and one enlarged parameter variant pass; exhaustive intersections, arbitrary CAD dimensions, independent four-corner dynamics and stable60FPS are not claimed. The final published revision is verified against origin/main during delivery.
