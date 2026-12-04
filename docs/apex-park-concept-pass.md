# APEX Park: concept pass after f53420d

This is a Blender-to-Godot environment pass, not a reconstruction of the reference images. It retains the existing stylized game art and race course.

## Changes by district

- **Arena:** ribbed stands, individually varied crowd silhouettes, chamfered glazed race-control crown, numbered pit bays with roof pennants and black/scarlet APEX branding. Start banner uses the existing gantry transform; the lamp positions and logic stay the same.
- **Woodland:** authored tree and exposed rock silhouettes, grouped forest placement, less duplicate vegetation. Existing grass at the kerbs is retained. A blue sky gradient and clearer horizon preserve the snow silhouette.
- **Panorama:** layered eroded ridges and irregular snow bands. Extended closed ridge skirts eliminate the visible gap found in the initial import.
- **Technical:** numbered marshal shelters with a visible marshal, camera decks and tire barriers. Braking boards and turn cues are unchanged.
- **Final approach:** more legible Woodland Crossing fascia and supports, with existing driveable opening. Asphalt grain is generated and baked in Blender; Godot reuses a packed aggregate texture instead of separate fine albedo and normal lookups.

The source .blend files are in `art/tracks/apex-park`, generators in `tools/godot-assets`, and GLB/texture outputs in the native track assets. No colliders were added. The route and driving/engineering sources are unchanged. Expected SHA-256: route JSON `a2058dc160092193d1f2d2a06ba2132ef0e1e6c2e8a8935d25c660591e2c64ae`; original circuit GLB `e041d0b1ea41558cd854213e8292f8711875b68f61a98fb7c94b2e453b3c9c32`.

## Matched captures

Set `APEX_REVIEW_CONCEPT=1` for `tests/apex_park_v2_capture.gd` to capture matching hood, cockpit, chase, feature and panorama angles at 2620, 25, 660, 1385, 1945 and 2410 m, plus the arena overhead. The comparison uses the previous installed build, not a stripped scene. The differences that remain most visible against the concept are the softer distant lighting, wider gaps between forest groups, and the simpler material detail on the race complex.

## Full-lap measurements

RTX 3050, i5-10400F, Windows, Godot 4.7.2 Compatibility, 1920×1080 with VSync/adaptive off, Aurora plus three opponents, 90 warm-up frames and 906 timed frames on an identical simulated lap. Hood and cockpit alternate every 160 m; the production mirrors stay enabled. Six 60 Hz simulation ticks per rendered frame keep the replay deterministic: this is a comparative replay, not an interactive FPS guarantee. 1% low is calculated from mean frame time of the slowest 1%.

| Version / preset | Avg FPS | 1% low FPS | p95 frame time | p99 frame time | Median draw calls | Peak engine video estimate |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Previous installed, High A | 69.5 | 41.8 | 16.96 ms | 20.01 ms | 692 | 305.3 MB |
| Previous installed, High B | 65.9 | 36.7 | 19.72 ms | 23.78 ms | 692 | 305.3 MB |
| Pre-crown candidate, High A | 69.4 | 39.8 | 16.76 ms | 18.29 ms | 649 | 318.3 MB |
| Pre-crown candidate, High B | 69.4 | 39.7 | 16.69 ms | 18.71 ms | 649 | 318.3 MB |
| Pre-crown candidate, Medium | 70.2 | 41.4 | 16.34 ms | 18.54 ms | 607 | 316.1 MB |
| Release candidate, High | 69.6 | 37.6 | 16.77 ms | 20.33 ms | 649 | 318.4 MB |
| Release candidate, Medium | 70.9 | 40.8 | 16.53 ms | 18.22 ms | 607 | 316.1 MB |
| Release candidate, Low | 73.7 | 42.2 | 15.83 ms | 17.20 ms | 398 | 310.3 MB |

The heavier models and textures add about 13 MB to the engine video estimate on High. Median draw calls are down by 43 (6.2%) with matched settings. Average FPS is comparable to the prior runs. Frame-time tails vary across passes, particularly on the final approach; the worst frames still fall below 60 FPS. Do not market the result as locked 60.

Cinematic: a preliminary pass completed at 65.4 average FPS, but the final-art hidden replay did not complete on two attempts. There is no confirmed final Cinematic FPS.
