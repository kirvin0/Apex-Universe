# Circuit horizons and skies

The circuits use different weather fields and silhouettes, not a single sky recolored three times. Drag Strip still uses its existing scene and weather.

| Circuit | Distant terrain | Sky |
| --- | --- | --- |
| APEX Park | Two wooded foothill belts behind the existing hills. The near mesh has a buried skirt sampled from the original terrain grid and uses the track's existing turf material for a continuous transition. | Broad warm, flat-bottomed clouds with a light fringe of windblown cirrus. |
| Sierra Alta | Overlapping high-alpine crests, alternating exposed rock and snow, behind the local cliffs and observatories. | Cooler zenith, thin cloud ribbons and wind-scoured lenticular shapes. |
| Port Aurora | Low coastal headlands and a broken harbor-town silhouette and bridge across the estuary, behind the existing dock detail. | Shallow coastal cloud decks, warm haze toward the horizon and thinner upper clouds. |

The editable Blender sources are in `art/tracks/<id>/<id>-distant-horizon.blend`. The same generator creates each runtime glTF and its separate cloud-mask atlas in the Godot asset tree:

```powershell
blender -b --factory-startup --disable-autoexec --python-exit-code 23 --python tools/godot-assets/circuit_horizons.py -- apex-park
# Repeat with sierra-alta or port-aurora on the right of --.
```

The low-cost sky path uses the existing single cloud atlas sampler, with mipmaps, at every quality on the three circuits. It preserves the preexisting local reflection captures. The landforms are visual-only two/three-surface meshes without shadows or reflection-probe membership. The actual road, barriers, timing and player data are not part of this change.

Validation: run `tests/graphics_quality_test.gd` for all four graphics presets, including unchanged Drag Strip. The release packaging verifier checks the three GLBs and textures. For matched images and frame-time comparisons use `tests/apex_park_v2_capture.gd` from clean isolated APPDATA, with `APEX_REVIEW_WHOLE_LAP=1`, `APEX_REVIEW_SIERRA=1` or `APEX_REVIEW_PORT=1` as appropriate; the standalone `tools/native-performance.ps1` uses that same capture code to replay equal full-lap workloads.
