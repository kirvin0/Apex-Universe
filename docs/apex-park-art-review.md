# Apex Park full-lap art review

## Art direction

A working race venue cut into a lived-in mountain park, not a row of toy
objects. Districts share warm metal, stone and timber but have distinct shapes:
start straight (broadcast and pit infrastructure), forest (cedar and fieldstone),
ridge (projecting glass gallery), technical sector (diagonal structural steel),
and the wooded bridge and service return.

| Layer | Authored source | Placement |
| --- | --- | --- |
| Trees | Blender botanic atlas, nine local species families and eight site specimens | Replacement meshes use the existing placement seeds/cells; distant trees fit 175 triangles; opaque single-surface foliage |
| Main architecture | Blender circuit architecture atlas | Media centre, ranger station, ridge gallery, chicane control, crossing shelter and return pavilion; keep the individual surveyed plots |
| Trackside equipment | Same architecture atlas | Marshal post, sector board and fence brace reuse existing placement |
| Rock and meadow | Blender v2 biome atlas | Revised stone cut, granite tor, erratic stones and low shrubs; keep terrain and road clearance masks |
| Arrival infrastructure | Blender arena atlas | Refresh the grandstand shell and pit-bay treatment; no changes to timing arch or start lights |

Re-export using Blender in background with `tools/godot-assets/apex_park_botanic.py`,
`apex_park_circuit_architecture.py`, `apex_park_v2_biomes.py` and
`apex_park_v2_arena.py` respectively. The editable sources are under
`art/tracks/apex-park`. Run `python tools/godot-assets/test/test_apex_park_art_atlas.py`
for atlas counts and budgets.

## Review gates

- Match before/after screenshots at identical driving stations and camera poses,
  including the start and all five districts, cockpit, hood and chase.
- Decide separately whether the scene is readable, whether the landmarks fit their
  plots, and whether the physical circuit is unchanged.
- Replay one full lap at 1920 × 1080 High with one player and seven rivals, fixed
  seed, adaptive off. Compare mean FPS, 1% lows, p99 and sector splits; rerun an
  inverted order when a run overlaps with asset import or other GPU work.
- One comparison is not a high-confidence driver benchmark. Keep the same machine
  and configuration. No target is based on draw calls alone.

### Windows candidate, 7 December 2026

RTX 3050, 1920 × 1080 High, eight cars, no adaptive graphics, 923 draws per
run. The first pair was baseline-first; the second was candidate-first.

| Comparison | Baseline mean / 1% low (FPS) | Candidate mean / 1% low (FPS) |
| --- | ---: | ---: |
| Baseline first | 51.15 / 34.55 | 50.69 / 31.23 |
| Candidate first | 50.93 / 32.34 | 51.04 / 34.07 |

The average result was effectively flat (51.04 → 50.86 FPS); the 1% lows varied
with run order (33.45 → 32.65 FPS across the two runs). These results are not a
guarantee on other hardware. Road SHA-256 remained identical, all 48 matched
captures passed, and the headless checks passed (56 visual, 9 road contact,
10 tyre marks).
