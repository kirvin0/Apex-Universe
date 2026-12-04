# APEX Park: whole-circuit art revision

This is one coherent release from the start lights to the last approach, based on the installed efa1c49 build. The previous race architecture and working infrastructure stay in place where they fit. This is not a new layout, a physics change, or a claim that every existing model has been replaced.

| District | Architecture and race landmarks | Environment treatment |
| --- | --- | --- |
| Start Arena | Media centre and full-width timing display outside the apron; trees no longer clip through the main stands. The six previously authored start buildings remain. | Finished service pavement, warmer stone and contrast between track and pit facilities. |
| Woodland | Individually authored ranger station and timber trail board; a distinct old-growth fir anchors the roadside. | Earthy turnout, foliage clearance around the new plots and shaded forest tones. |
| Panorama | Individual ridge viewing gallery and open observation deck. A separate windswept pine silhouette marks the transition. | Open clear sightlines, warm dry grass, chalkier margins and a pale mineral approach. |
| Technical | Tall chicane race-control building and a separate broadcast deck; previous actual braking markers and marshals stay in place. | Sealed service aprons, clean corner kerbs and transition from gravel to vegetation. |
| Final Approach | Stone-and-timber bridge access, new finish-service pavilion and directional return monument. | Three-layer views at Woodland Crossing, two more hero tree placements and grounded side lanes back toward the arena. |

The large objects and the two individually modelled tree silhouettes are in four editable Blender libraries under art/tracks/apex-park, with named generators in tools/godot-assets. Godot integrates 15 placements (11 structures / fixtures and 4 trees), grouped under WholeLapArt. Opaque one-surface GLBs reuse a local finish and short visibility ranges; there are no new physics colliders. The whole lap uses the same protected centre line, road GLB, driving code and save profile.

The terrain material adds an authored mask for seven maintenance paths and six building grounds. Mask pixels are erased within the apron of any part of the track. The asphalt uses a slightly brighter mineral base and slowly changing paving tone without changing contact or strip geometry. Directional lighting warms the rendered scene while leaving the original racing signals, mirrors, and presets intact.

## Verification

Whole-circuit camera mode captures 23 hood views, six sets of four additional cameras and one overhead (48 frames per revision). All five sectors use the same positions and camera modes in before/after. The benchmark is a repeatable Windows render replay, not an interactive guarantee: 1080p, four cars, fixed six simulation ticks per rendered frame, original mirrors, VSync and adaptive scaling disabled.

On the Windows reference PC (Core i5-10400F, RTX 3050), each run submitted 906 frames on a verified lap:

| 1080p preset | Average FPS | 1% low FPS | Median frame | 99th-percentile frame |
| --- | ---: | ---: | ---: | ---: |
| Previous installed build, High | 70.6 | 42.3 | 13.91 ms | 17.68 ms |
| Whole-circuit revision, High | 70.8 | 42.9 | 13.86 ms | 17.38 ms |
| Whole-circuit revision, Cinematic | 69.3 | 39.2 | 14.23 ms | 18.55 ms |

This run shows no measurable average regression on High, not a locked 60 FPS. The heaviest High sector for frame-time p99 was Panorama (20.99 ms). Separate tests cover road clearance, no new colliders, tire marks, graphic settings and cockpit mirrors.
