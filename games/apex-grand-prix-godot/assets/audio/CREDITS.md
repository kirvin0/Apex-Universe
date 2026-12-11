# Audio assets

The six short engine loops in `engines/` are edited excerpts from the CC0 *Performance Cars* field-recording pack by muted.io. The pack page identifies the 68 recordings as CC0: <https://muted.io/performance-cars/>.

Source recordings used (original pack filenames): `002`, `006`, `016`, `029`, `039`, and `042`. The game copies are downmixed to mono, filtered, downsampled to 32 kHz, trimmed, and crossfaded for looping.

The tyre friction loops `tyres/scrub.wav` and `tyres/slide.wav` are edited excerpts from Dorian CLAIR's **Crissement de pneus #1** and **#4**, distributed by LaSonothèque under CC0:

- https://lasonotheque.org/crissement-de-pneus-1-s2368.html
- https://lasonotheque.org/crissement-de-pneus-4-s2371.html

The pages describe real car-tyre recordings, mono 48 kHz / 24-bit, and permit editing and redistribution in games including commercial projects. Bundled excerpts are filtered, normalized, crossfaded for looping and saved as mono 48 kHz / 16-bit PCM. Processing is reproducible with `tools/prepare_tyre_audio.py` from the original BWF downloads. They load locally and require no external audio service. The wind loop `environment/track-wind.ogg` uses Joseph Sardin’s **Vent fort #4** (LaSonothèque, CC0). The 19-second excerpt starts 6 seconds into the original. A high-pass at 67 Hz, low-pass at 5.2 kHz and 550 ms wrap crossfade prepare the stereo loop, encoded as Vorbis at 32 kHz. <https://lasonotheque.org/vent-fort-4-s0154.html>

These earlier engine loops remain available as a fallback. The Windows game now uses the recordings below as its primary bank.

## Windows recording bank

[The recording manifest](recorded/bank.json) gives the source collection, recording, microphone where labelled, and original excerpt time. The new driving recordings come from Pole Position Production through the [Sonniss GameAudioGDC archive](https://sonniss.com/gameaudiogdc/). The [licence](https://sonniss.com/gdc-bundle-license/) permits editing and synchronizing these sounds in games. The source recordings are available from the publisher.

| APEX car | Driving, steady and release references |
| --- | --- |
| Aurora S1 | Lancia Delta Integrale HF cabin, recorded steady-speed steps and lower-load intervals. The original BMW E30 cabin and Nox low-speed loop remain for the steady or idle range. |
| Veloce GT | Nissan GT-R R35 left valve microphone. Separate excerpts from several loaded pulls and the following deceleration cover both sides of the throttle. |
| Nord RS | BMW M4 engine-center microphone on driving and gear-change runs, with the original M4 exterior unloaded references at lower RPM. |
| Tempest X | Ferrari 458 intake on a high-revving V8 pull and release. Earlier Porsche Cayenne V8 steady references at 2,000 and 5,000 RPM. |
| Pinnacle V12 | Lamborghini Aventador right exhaust on the idle, pull and following lift. The partly isolated exhaust bank carries strong subharmonics whose order changes in prominence under load. |
| Kerbside | Citroën DS3 WRC onboard exhaust accelerating and lifting in the same gear. Ford Focus RS engine microphone in the steady bank. |
| Cinder | Dodge Challenger Shaker SRT8 left exhaust, independent rising and falling sections, alongside the steady Challenger Hemi and Mustang Mach 1 references. |
| Stratos | Nissan Skyline R33 inline-six exhaust on long acceleration and overrun passes. BMW E46 supplies the idle and lower-speed steady sound. |
| Volt E-RS | Kia Niro Hybrid, recorded during electric-only driving, motor/engine mix. Distinct excerpts capture held speeds and falling motor tones. |
| APEX GT | McLaren 720S twin-turbo V8 left exhaust under load and on release, with BMW Z4 GT3 material in the steady bank. |

For the new combustion loops, the preparation tool follows a crank-related harmonic over each excerpt and corrects small speed changes within the excerpt. It then finds a correlated wrap and overlaps the edges. This retains changes in air, exhaust and mechanical noise as the sample plays. Veloce's top loaded anchor comes directly from a high-speed interval of the GT-R run. Above the highest available RPM, playback pitch follows the simulated engine.

Recorded RPMs are estimates unless explicitly labelled by the recordist. The source files provide no synchronized torque, pedal or tachometer channel. Load and release labels describe the selected driving passage. Volt uses relative playback references derived from the electric tonal line. Its source provides neither shaft speed nor a regeneration measurement.

The banks use mono signed PCM16 at 22.05 kHz. From the repository root, run `python tools/audio/prepare_engine_banks.py ORIGINAL_WAV_DIRECTORY` to recreate the new driving loops. Pass `--car veloce` to rebuild one bank. The source basenames, order estimates and time intervals are in the preparation tool. Only edited game excerpts ship.

The shift-selector clips `selector-{road,dct,sequential,rally}-{up,down}.wav` use Ziph's interior gear-stick recordings from [Some sounds (CC0)](https://opengameart.org/content/some-sounds-0). Original WAV numbers are road 01/02, DCT 04/10, sequential 06/11 and rally 03/09. Each excerpt isolates and filters a single detent. The native mixer applies gearbox-specific gain and timing. Volt uses a single forward ratio.

Nox Sound also supplies the ignition and horn, a gravel texture, the handbrake and the forest, mountain and harbor ambience. The grandstand loop is from Game Audio Factory. SoundBits and BlueZone supply metal layers for barrier and body panel impacts. Rasterloom supplies the short skid transient. The steady tyre loops retain Dorian CLAIR's recordings. See the manifest for the exact takes and ambience excerpt times.

## Legacy bank export

Edit `ENGINE_RECORDINGS` in `src/audio-profiles.js`. A `texture` file is a low-level CC0 field texture with no known RPM. To replace it with calibrated loops, add `power` and `coast` arrays. Each entry specifies the loop's local file, measured crank RPM and optional relative gain. List each array in ascending RPM order.

```js
nord: {
  power: [
    { file: 'assets/audio/engines/nord-power-1800.wav', rpm: 1800 },
    { file: 'assets/audio/engines/nord-power-4200.wav', rpm: 4200, gain: .9 },
  ],
  coast: [
    { file: 'assets/audio/engines/nord-coast-1800.wav', rpm: 1800 },
    { file: 'assets/audio/engines/nord-coast-4200.wav', rpm: 4200 },
  ],
}
```

Use original or redistribution-cleared PCM, typically mono 48 kHz, with a stable measured RPM, consistent recording gain and mic position, no gear change, no music, no wind or tyre sound. Capture idle and several steady anchors up to redline under power and on overrun. Document the source and licence before adding files. The example paths above illustrate the format. Run `node games/apex-grand-prix-godot/scripts/audio/tests/export_audio.mjs` from the repository root after copying the supplied mono PCM16 recordings into the Godot assets folder. Godot loads the compiled banks and matches pitch to crank RPM within the playback cap. The two nearest RPM anchors crossfade on each of the power and coast buses. The procedural engine remains available while files load or if decoding fails. The native Volt profile adds electrical drive and regeneration synthesis to its recorded electric drive bank.

Recordings most useful for the next content pass include separate close exhaust and induction takes, straight-cut gear whine, separately metered EV traction, regeneration and reduction-gear channels, asphalt and gravel at different speeds, suspension and brake transients, and controlled wind recordings with cabin and exterior mics. The current CC0 field excerpts are not calibrated multi-RPM recordings of the in-game cars.


## Godot integration

- The drivetrain exports shaft torque after thermal and ECU limits. `NativeAudioVoice` uses the torque, RPM, throttle and configured acoustic profile, including the turbo's rise and decay. Volt uses electrical drive and regenerative power from the physics.
- `NativeAudioModel.gearbox_transition` reads the remaining torque cut and selects its depth by gearbox type. `NativeAudio` queues the mechanical engagement at the end of the cut. Its quiet upshift and downshift transients share the buffered mechanical stream with the gearbox whine. Road, DCT, sequential and rally boxes have separate envelopes. Volt has one forward ratio.
- Contact is simulated by axle. Four wheel positions classify the surface and apportioned load. Longitudinal slip, lateral angle, pressure, compound, temperature and wear influence scrub. Near opponents use their own slip and existing contact state in the spatial mix. Road materials currently include asphalt, kerb, gravel and grass.
- Listener position and facing follow the camera. Rival engine and tyre voices pan and attenuate with distance. Radial velocity alters engine playback for passes. Body and barrier impacts use different recorded layers and contact positions. Cockpit attenuation depends on the opening of the windows and the car's acoustic profile.
- APEX Park fades between the grandstand and the forest. Sierra Alta and Port Aurora use their respective outdoor beds. The wind layer grows with speed. Reflective locations and the garage audition change the short reverb.
- Brake modulation, actual road load, temperature and fan settings control the mechanical layer. The race exposes barrier and body contacts but has no component damage state, wind vector, wet grip, aquaplaning, engine stall or detachment simulation. Those effects need corresponding state before they can be enabled. Tunnel and obstruction acoustics need scene geometry or explicit acoustic zones. While the condensed network snapshots provide RPM, gear and drift, the exact remote shift cut and detailed remote wheel slip remain local-simulation features.
- **Settings → Sound → Check audio** opens a standalone audition using the production graph. Change car, RPM, throttle, speed, slip, brake, surface and camera. Use the two gear buttons after starting playback. Select a group to hear it alone. **F8** toggles diagnostic readings during a race.
- Streaming masks, priority and cache are local. There are eight synthesis streams, four of which are reserved for nearby opponents. Pausing or muting suspends their queues. Stop and scene exit release streams and remove their buses.

For a new surface, add the track classification or dispatch a material in `contact_mix`, then add the appropriate rolling profile and slip response in `_update_beds`. For a new compound, use the simulated grip and thermal window from the driving model. For a new powertrain, declare its acoustic geometry and pulse pattern in the profile exporter. Supply recorded RPM, load and mic placements with each calibrated bank. Wire new events at the point where the simulation emits the physical result.

Run the native audio regression by importing the project with Godot and running `res://tests/audio/test_native_audio.gd` as a headless script. It checks all ten profiles, fixture parity with the drivetrain, recorded loop level and wrap, both manual shift directions, automatic shift timing, engine cut versus mechanical engagement, EV behavior, camera attenuation, tyre contact, collision routing, volume controls and scene cleanup. The exported game should also be checked with an eight-car race in all four cameras and through the sound audition dialog.

## Other sources reviewed

- Nox Sound’s Essentials Series grants CC0. <https://nox-sound-design.itch.io/essentials-series-sfx-nox-sound>
- The listed Vehicle SFX Free page returned 404. <https://heyheythere.itch.io/vehicle-sfx-free>
- Rasterloom’s Lite pack contains synthesized clips, including four RPM regions from one sedan design. The licence permits use in games and restricts redistribution of standalone files. <https://rasterloom.itch.io/drive-destroy-sfx-lite>
- Sonniss GameAudioGDC permits use in finished games. Its licence prohibits AI/ML training. This repository keeps only the edited loops integrated with the game. <https://sonniss.com/gameaudiogdc/> · <https://sonniss.com/gdc-bundle-license/>
