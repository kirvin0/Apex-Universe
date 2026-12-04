# Sierra Alta: Alpine Forest Circuit

Sierra Alta is the second native circuit in the Grand Prix track selector. This is a whole-lap art update, starting and ending at the same gates. The original source glTF and sampled course are unchanged; APEX Park and other courses are not changed by the new runtime branches.

| Section | Metres along the existing course | New treatment |
| --- | --- | --- |
| Start valley | 0–340 and 2640–2935 | Race control, service building, original starter lights and finish line, stone pads, first and last stands of conifers. |
| East forest | 340–855 | Spectator shelter in a forest clearing, thicker stands with spruce and fir, young trees under older forest, textured runoff at the main approach. |
| Rocky transit | 855–1355 | Slate cuts, layered shelves and needle formations, timber lookout, overhead walkway and darker rebuild of the existing cliff finishes. |
| High ridge | 1355–1915 | Open horizon, alpine lookout, wind-shaped pine, exposed shelves and localized patches of snow. The existing summit refuge and weather stop remain. |
| South descent | 1915–2640 | Staggered forest and grassland patches, a small valley shelter, stone shoulders, clearer route from the crest back toward the paddock. |

## Blender and native resources

Editable sources in `art/tracks/sierra-alta`; corresponding Godot GLBs are in `games/apex-grand-prix-godot/assets/tracks`. Each library includes a reproducible background-Blender builder in `tools/godot-assets`.

- `sierra-alta-alpine-terraces`: 50 authored grade sections with vertex palette and UV; original terrain triangles are sampled to keep bank transitions continuous. Its visual height table reads from `sierra-alta-alpine-grades.json`. New assets do not enter the usable apron.
- `sierra-alta-alpine-trees`: AlpineSpruce, SilverFir, RidgePine and YoungConifer, each with a separate Near and Far model. Far variants use 224–272 triangles. Near/far switching is by local batches; repeated trees do not cast duplicated shadows.
- `sierra-alta-alpine-skyline`: SawtoothCrown, GlacierBasin, TwinPinnacles and SlateRampart. Eleven composed placements in middle and far mountain bands replace both legacy ridge bands visually. The original source groups are intact.
- `sierra-alta-alpine-rocks`: RoadCutSlate, TalusBoulder, LongShelf, AlpineNeedles, SnowCrown and ScreeCluster. Individual placements run around the entire course, along with batched scree. Existing foreground rock cuts take the darker finish instead of being removed.
- `sierra-alta-alpine-venue`: AlpineRaceHouse, AlpineSpectatorShelter, AlpineRidgeRetreat and AlpineTrailSpan. Six buildings, an overhead span, retained race lights and legacy technical stops.
- `sierra-alta-alpine-safety`: AlpineCameraMast, AlpineMarshalBooth and AlpineTyreProtection, all visual-only with full usable apron clearance.
- `sierra-alta-alpine-groundcover`: AlpineTussock, AlpineJuniper, AlpineGoldFlowers, AlpineMauveFlowers in visibility-limited batches.

Runtime: `sierra_alta_alpine_remaster.gd` holds placement, grade interpolation and batches; `sierra_alta_venue.gd` preserves the old timing infrastructure and adds the new art; `race_view.gd` selects the Sierra-only road shader, lighting and sky. Alpine ground, alpine pavement, safety trim and verge shaders cover the original road visuals, runoff, kerbs, steel surfaces and natural terrain. No changes were made to vehicle physics or track data.

## Verification

- Same protected native route SHA-256 `6eb2f5229ac7fcc7c8b143da7732542551c27be3b6163c81936c29adff107630`, same original road GLB SHA-256 `af147dcce11c12749eb9204d8366dd210aef9df79fd778c87241bc32f36c47b5`.
- Blender libs validated for outward normals and geometry; import, all five sectors, placements, full-width arch clearance, transparency and LODs checked in Godot.
- Fixed-seed full-lap Godot replays with matching cameras, and real career/drift route with classification after two laps. Capture package includes 16 matched views plus panoramas and overview. No player save changes.
- Use `APEX_REVIEW_SIERRA=1` with `apex_park_v2_capture.gd` for full-lap Sierra images; `APEX_REVIEW_HIDDEN=1` allows an isolated capture without bringing other apps out of focus. For FPS use `tools/native-performance.ps1 -Mode Render -Track sierra-alta` with baseline and candidate executables. It benchmarks draw frames, not a generic live FPS guarantee.
- The authored native Godot release is in scope. Porting the visual assets to the separate browser build, broad hardware benchmarking, and a physically modeled safety-system rewrite are not part of this visual pass.

### Measured on the same Windows PC

RTX 3050, 1920×1080 at High, 2× MSAA, eight cars, VSync and adaptive quality off; identical 959 rendered frames of the fixed-input stress replay. This is not a guaranteed playable FPS. Mean FPS was 47.25 → 47.17. The 1% low improved from 28.71 to 32.02 FPS and p99 frame time dropped from 30.38 to 24.96 ms. Median draw calls increased from 815 to 861; reported peak video memory fell from 323.9 to 319.4 MB. The descent still has occasional slow frames. No graphical preset was reduced to achieve the comparison.

Final source checks: 48 alpine-art and clearance, 95 braking board/venue, 18 four-course graphics preset checks. Preceding complete visual pass also passed 22 mirror refresh, 12 real Sierra drift/career checks with classification, and 56 APEX Park checks. The final captured lap used the normal native cameras and all checkpoints, with no error output.
