# Circuit horizons and skies

| Circuit | Distant terrain | Photographic sky (CC0) |
| --- | --- | --- |
| APEX Park | Two wooded foothill belts behind the existing hills. The near mesh has a buried skirt sampled from the original terrain and uses the track's turf material. | [Kloofendal 48d Partly Cloudy (Pure Sky)](https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky), Greg Zaal and Jarod Guest. Rounded cumulus with brighter tops and shaded bases. |
| Sierra Alta | Overlapping high-alpine crests, alternating exposed rock and snow, behind the local cliffs and observatories. | [Kloofendal 38d Partly Cloudy (Pure Sky)](https://polyhaven.com/a/kloofendal_38d_partly_cloudy_puresky), Greg Zaal and Jarod Guest. A cooler, open sky with small, uneven cloud groups. |
| Port Aurora | Low coastal headlands and a broken harbor-town silhouette and bridge across the estuary, behind the existing dock detail. | [Table Mountain 2 (Pure Sky)](https://polyhaven.com/a/table_mountain_2_puresky), Greg Zaal and Jarod Guest. Warm low sunshine and sea-facing banks of clouds. |

The three circuits use different 360° HDR photographs, not a cloud mask over a color gradient. Each is graded and rotated to line up with the existing sun and composed with its own horizon. The shader uses one mipmapped panorama lookup for camera rays across all presets (including Low), without tracing clouds or adding passes or effects over the camera. The local terrain reflection captures remain in use. Drag Strip still uses its existing scene and sky. Road geometry, collisions and gameplay are unchanged.

Visual references (not shipped): [Forza Horizon 5's sky and weather showcase](https://forza.net/news/forza-horizon-5-road-to-mexico-june-update) and [Gran Turismo Sport's photographic HDR sky presentation](https://cdn2.gran-turismo.com/data/www/pdi_publications/PracticalHDRandWCGinGTS.pdf#page=157).

## Rebuilding skies

Download the original **4K HDR** (not EXR or the tone-mapped JPG) from each Poly Haven page into one folder, using these source file names without the resolution suffix:

- kloofendal_48d_partly_cloudy_puresky.hdr, SHA-256 3061c00a16ecae748e84fd6c44c04804f539c118bb66325db858bad87b11bf88
- kloofendal_38d_partly_cloudy_puresky.hdr, SHA-256 257fa01e23f33197156c4d69234a89111b143f747c8f1a356846256b747d150e
- table_mountain_2_puresky.hdr, SHA-256 9235687cc48cc7e466189e118d27e138e0c54427e2cf72e36a3c91af97644f35

Install NumPy and opencv-python-headless, then run: python tools/godot-assets/circuit_skies.py DIR_WITH_SOURCE_HDRS. Optionally add a track ID to bake only that track. Keep horizon grades and sun directions in sync with race_view.gd when changing lighting.

## Rebuilding terrain

Editable Blender sources live under art/tracks/<id>/<id>-distant-horizon.blend. To rebuild both the Blender source and the runtime GLB, run Blender in background with --factory-startup --disable-autoexec --python-exit-code 23 --python tools/godot-assets/circuit_horizons.py -- apex-park (or sierra-alta / port-aurora). The horizon meshes have no collisions, shadows or reflection-probe membership.

## Validation

Run tests/graphics_quality_test.gd for all four graphics presets, including unchanged Drag Strip. The release packaging verifier checks the three GLBs and textures. For matched images and frame-time comparisons use tests/apex_park_v2_capture.gd from clean isolated APPDATA, with APEX_REVIEW_WHOLE_LAP=1, APEX_REVIEW_SIERRA=1 or APEX_REVIEW_PORT=1 as appropriate; tools/native-performance.ps1 uses that same capture code to replay equal full-lap workloads.
