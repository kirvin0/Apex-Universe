# Port Aurora: coastal art around the full lap

This pass keeps the authored course, collision, start grid, timing and track metadata intact. Native route SHA-256: `4163a93db25011a52c930510958726e184619e1bc592a18da4c793c9f8e1a6a7`.

| Zone | Changes |
| --- | --- |
| Customs and start | An asymmetrical public gate, concrete planters and a taller harbourmaster lantern crown give the entry a new silhouette. |
| Public quays and breakwater | Two ferry shelters, wind-pruned tamarisks and holm oaks, a timber-screened waterfront gallery, brick paving and a separate shallow-water finish at the wall. |
| Container yards | A new ship-to-shore crane distinguishes the east facilities from the older luffing crane. All loading terminals received roof extractors and deeper high-contrast fascia. Five bespoke full-scale halls replace the old large service blocks; an additional rail hall frames the exposed east approach. |
| Working docks and storage | A new Blender container freighter replaces the procedural berth ship. The service depot gains its own raised clerestory and equipment rack; dark runoff treatments carry through the industrial section. |
| Return | Orange return-gate service details, a second public gate and smaller groups of coastal trees bring back the public-side palette before the finish. |

## Building the assets

The four edited Blender source groups are under `art/tracks/port-aurora/`. The paired scripts in `tools/godot-assets/` retain separate editable geometry in the Blend, then bake each asset's vertex finishes into a single opaque GLB mesh. Deck furniture, windows and ribs are geometry, not separate engine materials. New decorative nodes never add physics bodies. Tree silhouettes switch from 980 to 300 triangles at 84 metres; low/medium use the 300-triangle model throughout. Both tree grades are checked against the outer race apron before placement. The freighter uses one shadow-free 8,888-triangle mesh within 185 metres on high presets and one 1,988-triangle silhouette at longer distances or on low presets. The far model retains the same hull, wheelhouse, masts, stack and cargo outline. Public canopies have no shadow pass and distant cargo blocks are culled at 470 metres.

## Release verification

- 63 matched 1920 × 1080 frames across the full course. Camera positions, aim, FOV, speed and road checksum match the preceding installed baseline.
- Exported Windows application: 287 packaging, 210 authored-layout and clearance, 190 braking-board and per-quality landmark, and 13 full-lap gameplay checks. The eight-car free race was launched from the menu and completed through the normal classification.
- RTX 3050, 1920 × 1080, High, 8 cars, adaptive resolution and VSync off: 949 rendered frames per lap. The averages of baseline-first and candidate-first runs are 51.10 → 50.78 FPS (-0.63%), 1% lows 33.59 → 31.50 FPS, and p99 frametime 23.07 → 23.18 ms. The candidate's 1% lows varied from 30.25 to 32.74 FPS, so this is not an across-the-board performance improvement. Matched stills' global draw calls went from a 645 median / 913 highest to 641 / 905; these are not FPS measurements.
