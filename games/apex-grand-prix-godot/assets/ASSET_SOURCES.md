Project-authored car, subsystem and track geometry is reused from the existing APEX Grand Prix procedural model factories. Original project rights are retained.

# Graphics asset provenance

- **Cloud Layers** — Greg Zaal — [Poly Haven asset page](https://polyhaven.com/a/cloud_layers), CC0. Bundled as a 1K Radiance HDR for desktop PBR reflections. Mobile keeps the lighter procedural environment.
- **Cloud Layers sky panorama** — a cropped, tone-mapped upper-sky derivative of the bundled Cloud Layers HDR, used by the desktop high/cinematic sky shader. Original source: Greg Zaal, Poly Haven, CC0.
- **APEX race sky panorama** — AI-generated for this project with OpenAI image generation; the desktop version is used by the high/cinematic race sky shader, and a 1024 × 512 JPEG derivative feeds the lightweight mobile sky and reflection probe.
- **Zwartkops Curve Afternoon** — photographed by Dimitrios Savva and processed by Jarod Guest — [Poly Haven asset page](https://polyhaven.com/a/zwartkops_curve_afternoon), CC0. Bundled at 2K as the desktop race-scene reflection probe; the existing Cloud Layers HDR remains the offline fallback.
- Asphalt and grass PBR map sources and licenses are listed in [`pbr/SOURCES.md`](#pbr-surface-assets).

# PBR surface assets

These local texture maps are used by the race surface and infield. Poly Haven releases its assets under CC0; attribution is not required, but is recorded here for provenance.

- **Clean Asphalt** — Dimitrios Savva — [asset page](https://polyhaven.com/a/clean_asphalt), CC0. Diffuse, OpenGL normal, and roughness maps are bundled at 1K and 2K.
- **Leafy Grass** — author Charlotte Baglioni — [asset page](https://polyhaven.com/a/leafy_grass), CC0. Diffuse, OpenGL normal, and roughness maps are bundled at 1K and 2K.
- **Scuba Suede** — photography by colormass, processing by Rico Cilliers — [asset page](https://polyhaven.com/a/scuba_suede), CC0. Diffuse, OpenGL normal, and roughness maps are bundled at 1K and used for desktop high-quality cockpit upholstery.
- License details: [Poly Haven CC0 terms](https://polyhaven.com/license).
