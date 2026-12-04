# Port Aurora: Working Harbor Circuit

The third circuit keeps its existing 2,708-metre course, original starting lights, checkpoint and timing geometry, collisions and race modes. This change targets only the native Port Aurora scene. APEX Park and Sierra Alta are unchanged.

## Five working districts

| District | Where | New visual treatment |
| --- | --- | --- |
| Customs and start | 0–300 m, return from 2,600 m | Port control building, marshal deck, marked service side and final approach. The original start/finish apparatus still works. |
| Quayside | 300–845 m | Steel race gantry with measured clearance, glazed operations terrace, berth markings, a tug and floating harbor equipment beside the existing cargo ship and crane. |
| Freight transfer | 845–1,460 m | Industrial loading hall, painted cargo bays, inspection scales, marshal equipment, craneways and working-yard equipment with passages between stacks. |
| Tank and rail shore | 1,460–2,080 m | Long pipeline silhouettes, bulk-transfer silos, dispatch and service props, exclusion markings near the tank yard. |
| Customs return | 2,080–2,600 m | Lower logistics depot, transfer sheds and light gantries leading toward the existing finish. |

## Blender and native assets

Editable source libraries under `art/tracks/port-aurora`, imported GLBs in `games/apex-grand-prix-godot/assets/tracks`, reproducible generators under `tools/godot-assets`:

- `port-aurora-harbor-buildings`: HarborCustomsHQ, HarborLoadingTerminal, HarborWaterfrontOps, HarborLogisticsDepot.
- `port-aurora-harbor-works`: HarborRaceGantry, HarborWeighStation, HarborMarshalDeck, HarborBarrier, HarborDockBollard, HarborInspectionLight.
- `port-aurora-harbor-skyline`: HarborRailCrane, EastBreakwaterBeacon, BulkTransferSilos, ContainerTransferShed.
- `port-aurora-harbor-watercraft`: AuroraHarborTug, HarborPontoon, OuterChannelBuoy. Verified seaward of the original wall, with pivots on the existing waterline.

`port_aurora_harbor_remaster.gd` assembles 19 grade-surface strips and the buildings, skyline, safety equipment, mooring props and offshore objects. The ground and pavement shaders add apron lane markings and distinct wear without changing the underlying surface. RaceView configures a revised Port-only light direction and ambient palette.

## Protected and verified

- `port-aurora.json`: SHA-256 `4163a93db25011a52c930510958726e184619e1bc592a18da4c793c9f8e1a6a7`.
- `port-aurora.glb`: SHA-256 `e4cf9b91080432521b3edfa24a38bfb5e442fea080926abc0f4a39ee3a50e0c1`.
- No new physics colliders. Check all five districts, service strip clearance, gantry headroom, original braking references and production camera poses.
- Fixed-seed whole-lap comparisons in actual Godot. Both runs use the same positions and camera modes; archive includes 16 pairs, three wide views and full overhead.
- Native Windows scope. The separate browser build still uses its existing scene and assets.

### Windows performance

Same RTX 3050 machine, eight cars, High at 1920×1080 with 2x MSAA, 949 matched rendered frames in the stress replay. Mean FPS: 49.42 → 48.40 (-2.1%). 1% low: 30.72 → 29.13; 99th-percentile frame time: 24.45 → 27.78 ms. This is measured in the deterministic replay, not a live FPS target. No preset cuts were made to achieve these numbers. The slower frames will be revisited in the subsequent game-wide optimization pass.

Final native verification: 56 harbor asset and clearance, 180 braking and retained venue, 18 four-course graphics-quality and 10 end-to-end including a full circuit through the real menu and classification with seven rivals. Captured 63 actual game images in each revision; the shipping archive presents 16 matched pairs plus three panoramas and the circuit overhead.
