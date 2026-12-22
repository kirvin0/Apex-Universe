Project-authored car, subsystem and track geometry is reused from the existing APEX Grand Prix procedural model factories. Original project rights are retained.

# Graphics asset provenance

- **Cloud Layers** — Greg Zaal — [Poly Haven asset page](https://polyhaven.com/a/cloud_layers), CC0. Bundled as a 1K Radiance HDR for desktop PBR reflections. Mobile keeps the lighter procedural environment.
- **Cloud Layers sky panorama** — a cropped, tone-mapped upper-sky derivative of the bundled Cloud Layers HDR, used by the desktop high/cinematic sky shader. Original source: Greg Zaal, Poly Haven, CC0.
- **APEX race sky panorama** — AI-generated for this project with OpenAI image generation; the desktop version is used by the high/cinematic race sky shader, and a 1024 × 512 JPEG derivative feeds the lightweight mobile sky and reflection probe.
- **Zwartkops Curve Afternoon** — photographed by Dimitrios Savva and processed by Jarod Guest — [Poly Haven asset page](https://polyhaven.com/a/zwartkops_curve_afternoon), CC0. Bundled at 2K as the desktop race-scene reflection probe; the existing Cloud Layers HDR remains the offline fallback.
- Asphalt and grass PBR map sources and licenses are listed in [`pbr/SOURCES.md`](#pbr-surface-assets).

## Blackstone Valley

All locations, the road survey, the scenery kit, vegetation, procedural detail textures, ground interaction shaders and surface audio are authored for this game. The reproducible [offline tools and build instructions](../../../tools/godot-assets/blackstone/) use a [source manifest](../../../tools/godot-assets/blackstone/sources.json) with creator names, asset pages, file URLs and SHA-256 digests.

The texture inputs, HDR panoramas and rock scans below are from [Poly Haven](https://polyhaven.com/license) under CC0. The game includes processed, mipmapped material channels, registered upper sky hemispheres and reduced, terrain-fitted scan geometry. No network request is made at runtime.

- [Asphalt Track](https://polyhaven.com/a/asphalt_track) — Dimitrios Savva
- [Hangar Concrete Floor](https://polyhaven.com/a/hangar_concrete_floor) — Dimitrios Savva
- [Gravel Ground 01](https://polyhaven.com/a/gravel_ground_01) — Rob Tuytel
- [Forest Ground 04](https://polyhaven.com/a/forest_ground_04) — Rob Tuytel, Rico Cilliers
- [Grass Ground](https://polyhaven.com/a/grass_ground) — Charlotte Baglioni
- [Sand 03](https://polyhaven.com/a/sand_03) — Charlotte Baglioni
- [Brown Mud 02](https://polyhaven.com/a/brown_mud_02) — Rob Tuytel
- [Rock Face 03](https://polyhaven.com/a/rock_face_03) — Dario Barresi, Rico Cilliers
- [Pine Bark](https://polyhaven.com/a/pine_bark) — Dimitrios Savva
- [Qwantani Late Afternoon (Pure Sky)](https://polyhaven.com/a/qwantani_late_afternoon_puresky) — Greg Zaal, Jarod Guest
- [Sunflowers (Pure Sky)](https://polyhaven.com/a/sunflowers_puresky) — Jarod Guest, Sergej Majboroda
- [Rock Face 01](https://polyhaven.com/a/rock_face_01) — Dario Barresi
- [Mountainside](https://polyhaven.com/a/mountainside) — Dario Barresi, Rico Cilliers
- [Namaqualand Cliff 01](https://polyhaven.com/a/namaqualand_cliff_01) — Jenelle van Heerden, Rico Cilliers
- [Rock Moss Set 01](https://polyhaven.com/a/rock_moss_set_01) — Kless Gyzen
- [Namaqualand Cliff 02](https://polyhaven.com/a/namaqualand_cliff_02) — Dario Barresi, Rico Cilliers
- [Concrete Layers](https://polyhaven.com/a/concrete_layers) — Amal Kumar
- [Wood Textured Concrete](https://polyhaven.com/a/wood_textured_concrete) — Dimitrios Savva
- [Metal Plate 02](https://polyhaven.com/a/metal_plate_02) — Rob Tuytel
- [Box Profile Metal Sheet](https://polyhaven.com/a/box_profile_metal_sheet) — Amal Kumar
- [Weathered Planks](https://polyhaven.com/a/weathered_planks) — Dario Barresi, Dimitrios Savva
- [Forest Leaves 02](https://polyhaven.com/a/forest_leaves_02) — Rob Tuytel
- [Gravelly Sand](https://polyhaven.com/a/gravelly_sand) — Dario Barresi

# PBR surface assets

These local texture maps are used by the race surface and infield. Poly Haven releases its assets under CC0; attribution is not required, but is recorded here for provenance.

- **Clean Asphalt** — Dimitrios Savva — [asset page](https://polyhaven.com/a/clean_asphalt), CC0. Diffuse, OpenGL normal, and roughness maps are bundled at 1K and 2K.
- **Leafy Grass** — author Charlotte Baglioni — [asset page](https://polyhaven.com/a/leafy_grass), CC0. Diffuse, OpenGL normal, and roughness maps are bundled at 1K and 2K.
- **Scuba Suede** — photography by colormass, processing by Rico Cilliers — [asset page](https://polyhaven.com/a/scuba_suede), CC0. Diffuse, OpenGL normal, and roughness maps are bundled at 1K and used for desktop high-quality cockpit upholstery.
- License details: [Poly Haven CC0 terms](https://polyhaven.com/license).

## Menu audio

Offset, Relay and Vector are original compositions synthesized for MOTERRAIN without external samples. The separate interface sounds use CC0 recordings by ASMR_Tingles, Audy_Leonard, greatsoundstube and Joao_Janz. See the [credits and rendering instructions](../../../tools/godot-assets/menu_audio/).

## In-car radio

The 15 original MOTERRAIN instrumentals in `audio/radio` combine synthesis with individual CC0 instrument recordings from the [Versilian Community Sample Library](https://github.com/sgossner/VCSL). See the [score, credits and rendering instructions](../../../tools/godot-assets/radio/).
