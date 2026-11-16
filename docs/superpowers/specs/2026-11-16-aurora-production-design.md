# Aurora production design

The user's complete brief is the binding specification. Implement in the existing Blender CLI / Python / GLB / Godot pipeline, with no MCP or alternate demo implementation. The user also explicitly authorized updating Blender to an officially published stable version while retaining 4.5 for rollback.

## Decisions and acceptance

- Preserve all tracked and untracked source/assets before edits. Verified initial snapshot: `D:/APEX-Backups/20261116-165650-aurora-production/project-before.zip`, 2424 files, CRC verified, SHA256 file manifest beside it. The original exported executable is included. Existing dirty work is retained.
- Keep one authored master, separate generation candidates, parameters, evaluated export geometry and installed game assets. Default rebuild exports the authored master; generation must never silently replace it. Replacing a master requires matching the recorded base hash and retaining a prior version.
- Retain existing CLI integration. Read and pin requested upstream skills, review external executable code/dependencies, apply only compatible useful workflows. No global install or addon requirement.
- Introduce a pure-Python vehicle construction contract and a Blender implementation. Shared body surfaces, apertures, axles, mounts and motion ranges drive dependent components. Preserve existing baseline physics dimensions (wheelbase 2.5 m, track 1.545 m, tyre radius .33 m, physical steering 49 degrees); parameter variants must be rebuilt and checked.
- Prioritize primary body form, real panel separation/gaps and connected geometry. Do not buy realism with thousands of tiny primitive objects. Keep visible mechanical components; use texture/LOD detail where appropriate.
- Validate raw authoring, evaluated modifier results and actual exported GLB. Surface-role policies distinguish intentional open sheets and joints from defects. Geometry tests must detect the audited failure classes and report incomplete coverage honestly.
- Add model/physics contract validation and a real race benchmark in Godot. Do not silently change handling or pretend a kinematic display is a full suspension solver.
- Require actual multiview neutral/studio renders, Godot import and motion checks, full-race frame-time evidence, before/after comparison, and a candid list of unresolved criteria.

## Approaches

Continue independent primitive placement: rejected because it preserves the audited causes. Replace the game or introduce a new modelling service: rejected by the brief. Chosen implementation is a hybrid authored Blender master plus shared parametric construction surfaces/anchors, deterministic generators for appropriate components, evaluated export copies, semantic QA and native integration. This keeps the working pipeline and allows manual art edits to survive.

## Boundaries

Common infrastructure handles asset provenance, source protection, QA, review and export; vehicle algorithms remain specialized. No claim of photorealism or general-purpose character/environment generation. Physics changes require their own regression evidence. Local snapshot paths and debug details stay out of client-facing spaces.
