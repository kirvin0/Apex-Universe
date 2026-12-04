# APEX Grand Prix: performance pass after both track remasters

This pass keeps the new scenery, original physics, all timing rules, all saved presets and all save data. It affects shared native Windows systems, not the separate browser implementation.

## Work done

- Wheel grade samples read exactly the same projection height without allocating a full surface record. AI reuses a typed driver reference and the same per-tick traffic context. Collision iteration order and closest-sample semantics are unchanged.
- The immutable rendered road ribbon is reused across restarts. The cache compares actual geometry arrays and profile settings, is bounded, and still issues a new revision to invalidate per-wheel triangle caches.
- Static stock track props reuse their existing MultiMesh buffers on later entries. Scene nodes, visibility, set-specific overrides and custom track data remain independent; only two stock sets can be cached.
- Adaptive graphics now shortens the reach of distant shadows in steps under sustained load; nearby shadows remain, mirroring and antialiasing are untouched, and normal settings recover only after stable improvement. Adaptive off leaves the saved preset unchanged.
- F9 in the race toggles an optional FPS and frame-time monitor. It shows average FPS and recent 1% low once enough frames have been collected; the overlay is hidden by default and draws nothing while off.
- The comparison runner keeps capture windows hidden and uses an isolated profile, without opening test windows above the player’s other applications.

## Verification method

The paired render comparison uses the same archived Port Aurora release, unchanged track hashes and a fixed trace at 1920×1080 High on an RTX 3050. Circuits use eight cars and six simulation ticks per recorded frame; Drag Strip uses two cars and two ticks. The reported stress-replay FPS is not a guaranteed live race FPS. Adaptive is off in A/B comparisons to keep render quality equal. Separate tests simulate sustained and transient pressure, verify eventual recovery, and compare physical race states and wheel-height outputs.

## Windows measurements, same scene and High preset

| Course | Mean FPS before → after | 1% low FPS | p99 frame time |
| --- | ---: | ---: | ---: |
| APEX Park | 48.55 → 50.94 | 32.13 → 34.13 | 25.48 → 23.48 ms |
| Sierra Alta | 48.06 → 50.00 | 30.78 → 32.82 | 24.88 → 23.86 ms |
| Port Aurora | 48.15 → 50.32 | 29.34 → 32.50 | 26.73 → 23.97 ms |
| Drag Strip, first pair | 225.50 → 212.72 | 46.69 → 44.84 | 6.60 → 7.66 ms |

The three circuit replays improve by about 4-5% on average with lower p99 frame time. On Drag Strip, the reverse-order retest (423 frames per run) averaged 225.18 -> 217.07 FPS, with 1% lows of 45.14 -> 46.56 FPS and p99 of 6.46 -> 6.92 ms. Average render throughput was lower in both short Drag Strip comparisons, even though its fixed-tick CPU median improved. The effects on the slowest frames were mixed. This is not a promise of 60 FPS.

The independent fixed-tick CPU test retained identical state hashes on all four courses while median simulation time decreased by around 5–9% relative to the Port release. Port setup probes measured 22.20 → 0.13 ms for reused road-ribbon work, and 9.67 → 0.22 ms for reused static batches. These are parts of repeat loading, not total menu-to-race time.
