# APEX Park: individually modelled start buildings

This pass replaces the plain shelters players see on the right after crossing the start gantry. It does not change the road, driving, timing, grids, camera code, user settings or saves. The grandstand, main control tower and forest retain their previous artwork.

| Track station | Removed scenery | New Blender model |
| ---: | --- | --- |
| 18 m | White hospitality tent | Race Services: asymmetrical gable, timber siding, framed windows and sheltered entry |
| 29 m | Repeated hospitality tent | Track Operations: offset split roof, roller door and a clerestory |
| 43 m | Repeated hospitality tent | Paddock Club: angled lobby canopy, shallow front deck and glazed corner |
| 59 m | Fabric sunshade | Scrutineering: inspection bay under a cantilevered roof |
| 68 m | Repeated fabric sunshade | Marshal Office: pitched communications roof, painted siding and rooftop antenna |
| 80 m | Open equipment island | Safety Garage: independent sawtooth roof, equipment doors and crew entry |

Each building is authored in its own Blender collection with editable doors, panels, glazing, roofs and fittings. In Godot it loads from a shared GLB as a distinct single-surface mesh. Only the six named placements replace existing scenery. The source track and other occurrences of the legacy props are not modified; a missing or failed new placement falls back to the old mesh.

- Editable source: art/tracks/apex-park/apex-park-start-buildings.blend
- Godot asset: games/apex-grand-prix-godot/assets/tracks/apex-park-start-buildings.glb
- Model authoring: tools/godot-assets/apex_park_start_buildings.py
- Placement and apron validation: games/apex-grand-prix-godot/scripts/presentation/apex_park_venue.gd

Reproduce the views with APEX_REVIEW_START_BUILDINGS=1 in the standard APEX Park capture. The before/after game frames hold the camera and race state constant at the same stations. The Blender studio preview is direct from the editable source, not a game screenshot.

The six meshes total 19,429 Blender triangles. The structural test passed 40/40 checks and both before/after sessions captured 31 matching views. A full-lap 1080p High Windows replay (RTX 3050, 3 opponents and working mirrors, 906 measured renders per pass) recorded 70.0 FPS average on 28e3fea and 70.2 on this build. The 1% lows varied from 39.7 to 41.9 across the two runs; this is comparable pacing, not a guarantee of any minimum FPS. Median render submissions were 637 versus 642.
