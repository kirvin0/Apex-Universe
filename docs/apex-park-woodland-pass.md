# APEX Park: woodland and frame pacing

Follow-up to installed build 747f13a and the concept pass. The route, physical road, vehicles, rules and saves are untouched. Park-only changes retain the five districts, clear braking approaches and open views at the panorama.

- Authored a closed, asymmetric woodland canopy in Blender. It uses one opaque, vertex-painted surface and a budget of at most 180 triangles. It takes over the rear forest rows from the individually modelled needle sprays. Near trees retain the detailed silhouettes.
- Added deterministic infill only in denser woodland belts. Candidates avoid existing tree centers and visible rock bases and undergo the same final transformed-apron clearance check as every other biome tree.
- Rebuilt the rock cut profiles as offset ledges with baked moss staining and more readable mineral faces. Snow remains broken into cooler fingers in the high ridges, not painted over all rock.
- Reused the existing terrain channels for broad pasture variation, removing one texture fetch; nearer materials still show warmer leaf litter and exposed scree. Shorter detail ranges and the authored canopy keep expensive near shapes out of distant draws.
- Live tyre tracks still deposit their normal strips. Dirty cells now upload at most one mesh per frame, retaining pending cells and clearing them on session reset. This limits burst work when several cars brake in separate cells without disabling the effect.

## Verification method

The paired Windows 1080p replay uses four cars, fixed six simulation ticks per rendered frame, the same hood/cockpit transitions, working mirrors, no adaptive scaling or VSync, and the same map data checksum. The optional APEX_REVIEW_FORCE_DRAW=1 mode submits one draw per sample, independently counting frame_post_draw signals. This avoids an intermittent hidden-window wait in the earlier harness. It is an A/B workload, not live race or a promise of locked 60 FPS.

Set APEX_REVIEW_CONCEPT=1 for the matched six-station captures and the overhead. Comparisons are against 747f13a, with identical cameras. Tests cover track clearance, the canopy surface/triangle budget, unchanged circuitry, graphics presets, and deferred tyre cells without loss.

## Results on RTX 3050 / i5-10400F

| Version / preset | Average FPS | 1% low FPS | p95 ms | p99 ms | Draw calls median | Final fifth p99 ms | Peak driver memory MB |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Previous installed, High A | 69.8 | 39.8 | 16.63 | 17.96 | 649 | 24.14 | 318.4 |
| First woodland attempt, High | 67.7 | 35.8 | 18.40 | 22.53 | 648 | 28.92 | 318.4 |
| Previous installed, High B | 69.9 | 40.8 | 16.75 | 17.88 | 649 | 24.13 | 318.4 |
| Woodland final, High | 69.2 | 38.7 | 16.82 | 18.76 | 637 | 26.47 | 318.4 |
| Woodland final, Cinematic | 68.6 | 38.9 | 17.09 | 19.68 | 753 | 25.61 | 588.5 |

The final woodland art uses 12 fewer median submissions on High than the installed baseline, but this was not a measured FPS gain. Average is close and there are still slow frames, including near the finish. The one-cell rubber upload limit was verified as a bound in its test, not isolated as the cause or cure of the final-sector spikes. Driver memory is an engine estimate. Cinematic now completes the full replay: this does not establish a locked 60 FPS.

Source checks: 33 Park visuals (105 high-preset infill placements), 10 live tyre marks, 18 graphics quality and 22 mirror refresh; no failures. Thirty-one matched positions/cameras passed the final screenshot run.
