# APEX Grand Prix: Windows performance pass

This pass changes shared native game code, not track art, car performance, or presets. The prior shipped build is 83db6d1. Existing profiles are not used in benchmarks.

## What changed

- Use bounds to reject impossible track-projection candidates without changing sample order, tie handling, or physics resolution. Reuse a driver's already-known pose while inspecting rivals.
- Keep the minimap route as retained draw commands. Refresh the moving markers separately; reuse the geometry for the tachometer scale.
- Stop updating the hidden workshop; an offline pause freezes race work and audio, while the camera can still change and online networking still runs.
- Move invariant calculations out of the per-sample audio loops. Don't change sample rate, mix levels, or voice limits.

## Measured CPU results

Three A/B runs on the same Windows PC (Core i5-10400F), 1,200 fixed ticks per route; the table uses the median of each run's median. This is time spent calculating the race, not a graphics FPS result.

| Course | Cars | Before | After | Time reduction |
| --- | ---: | ---: | ---: | ---: |
| APEX Park | 8 | 2.805 ms | 2.116 ms | 24.6% |
| Sierra Alta | 8 | 2.786 ms | 2.102 ms | 24.6% |
| Port Aurora | 8 | 2.793 ms | 2.113 ms | 24.3% |
| APEX Drag Strip | 2 | 0.514 ms | 0.395 ms | 23.2% |

Race-state SHA-256 fingerprints were unchanged on every course. An independent scan checked 7,250 nearest-centreline queries (including wrap and ties): zero mismatches. A paired road/gearbox audio synthesis run on both packaged builds reduced median time from 1.957 to 1.420 ms for a two-bed block. The test output had identical PCM hashes; this is not a measurement of every audio path.

## Repeat a comparison

Save the baseline executable separately. Place the Godot console executable on PATH. The tool isolates settings and profiles, writes both reports without modifying the game installation, and refuses a GPU run while the player's game is open.

```powershell
.\tools\native-performance.ps1 -BaselineExe C:\qa\prior\APEXGrandPrix.exe -Mode Simulation
.\tools\native-performance.ps1 -BaselineExe C:\qa\prior\APEXGrandPrix.exe -Mode Audio
.\tools\native-performance.ps1 -BaselineExe C:\qa\prior\APEXGrandPrix.exe -Mode Render
```

By default the candidate is the imported local project. Pass `-CandidateExe` to test an exported build instead. Render mode holds the preset at High, resolution at 1080p and camera positions deterministic for the previous and current code. Each test renders a verified lap or drag run; it uses fixed batches of simulation ticks and measures relative frame cost and slow frames, not a live input latency or FPS guarantee.

## Windows 1080p High render replay

RTX 3050, 2x MSAA, fixed input, identical course hashes and equal rendered frame counts before and after. The circuit replay uses eight cars and groups six simulation ticks per rendered frame, so it is a stress test rather than a live FPS prediction.

| Course | Mean FPS before → after | 1% low FPS before → after | p99 frame time before → after |
| --- | ---: | ---: | ---: |
| APEX Park | 40.4 → 48.6 | 21.4 → 31.8 | 28.96 → 25.21 ms |
| Sierra Alta | 40.6 → 48.5 | 27.8 → 32.3 | 29.02 → 24.32 ms |
| Port Aurora | 40.9 → 49.4 | 27.7 → 32.1 | 29.16 → 24.36 ms |

Drag Strip (two cars, two ticks per frame) finished in both builds with exact 423-frame sample pairs. The short run was volatile across repetitions and when order was reversed: cold camera-related stalls persisted in both builds and frame-scheduling waits varied. No reliable Drag Strip 1% low gain is claimed. The main result is lower simulation cost on all four courses and better frame pacing in the three eight-car circuit stress runs.
