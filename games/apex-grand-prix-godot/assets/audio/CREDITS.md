# Audio assets

The six short engine loops in `engines/` are edited excerpts from the CC0 *Performance Cars* field-recording pack by muted.io. The pack page identifies the 68 recordings as CC0: <https://muted.io/performance-cars/>.

Source recordings used (original pack filenames): `002`, `006`, `016`, `029`, `039`, and `042`. The game copies are downmixed to mono, filtered, downsampled to 32 kHz, trimmed, and crossfaded for looping.

The tyre layers in `tyres/` use short waveform excerpts from Dorian CLAIR's **Crissement de pneus #1** and **#4**, distributed by LaSonothèque under CC0:

- https://lasonotheque.org/crissement-de-pneus-1-s2368.html
- https://lasonotheque.org/crissement-de-pneus-4-s2371.html

The edited mono 48 kHz PCM16 excerpts are retained in `tools/audio/tyre_sources/`. From the repository root, `python tools/audio/prepare_tyre_textures.py` reproducibly assembles overlapping grains, lower contact bands and filtered tread noise on a nine-second circular grid. All four outputs are mono PCM16 at 22.05 kHz. Keep Godot WAV compression disabled for these files.

- `scrub.wav` gives the onset of sliding.
- `slide.wav` carries lateral drift.
- `spin.wav` follows powered wheelspin.
- `lock.wav` follows a locked wheel under braking.

The mixer interpolates the four layers independently at each wheel. A shared, preloaded set also feeds the strongest nearby opponent. The sound test under Settings → Sound offers drift, wheelspin and lock presets without changing the saved setup.

The wind loop `environment/track-wind.ogg` uses Joseph Sardin’s **Vent fort #4** (LaSonothèque, CC0). The 19-second excerpt starts 6 seconds into the original. A high-pass at 67 Hz, low-pass at 5.2 kHz and 550 ms wrap crossfade prepare the stereo loop, encoded as Vorbis at 32 kHz. <https://lasonotheque.org/vent-fort-4-s0154.html>

The macOS and Windows builds use the processed recordings below as their primary bank and a procedural motor when they are unavailable.

## Native recording bank

[The recording manifest](recorded/bank.json) gives the source collection, recording, microphone where labelled, and original excerpt time. The new driving recordings come from Pole Position Production through the [Sonniss GameAudioGDC archive](https://sonniss.com/gameaudiogdc/). The [licence](https://sonniss.com/gdc-bundle-license/) permits editing and synchronizing these sounds in games. The source recordings are available from the publisher.

| APEX car | Driving, steady and release references |
| --- | --- |
| Aurora S1 | Lancia Delta Integrale HF cabin, recorded steady-speed steps and lower-load intervals. The BMW E30 cabin contributes additional steady references. |
| Veloce GT | Nissan GT-R R35 left valve microphone. Separate excerpts from several loaded pulls and the following deceleration cover both sides of the throttle. |
| Nord RS | BMW M4 engine-center microphone on driving and gear-change runs, with the original M4 exterior unloaded references at lower RPM. |
| Tempest X | Ferrari 458 intake on a high-revving V8 pull and release. Earlier Porsche Cayenne V8 steady references at 2,000 and 5,000 RPM. |
| Pinnacle V12 | Lamborghini Aventador right exhaust on the idle, pull and following lift. The partly isolated exhaust bank carries strong subharmonics whose order changes in prominence under load. |
| Kerbside | Citroën DS3 WRC onboard exhaust accelerating and lifting in the same gear. Ford Focus RS engine microphone in the steady bank. |
| Cinder | Dodge Challenger Shaker SRT8 left exhaust, independent rising and falling sections, with its own low-speed exhaust and additional steady Mustang Mach 1 references. |
| Stratos | Nissan Skyline R33 inline-six exhaust on long acceleration and overrun passes. The Skyline supplies the low-speed reference and a BMW E46 supplies two additional steady references. |
| Volt E-RS | Kia Niro Hybrid, recorded during electric-only driving, motor/engine mix. Distinct excerpts capture held speeds and falling motor tones. |
| APEX GT | McLaren 720S twin-turbo V8 left exhaust under load and on release, with BMW Z4 GT3 material in the steady bank. |

The 141 primary motor loops use order tracking. The tool measures harmonics across repeated two-revolution combustion cycles and retains the median amplitudes and representative pulse phases. Each loop has a new time sequence with small variations in pulse timing and level. The broadband exhaust component uses fresh noise shaped by the take’s long-term spectral colour. Field speech, road noise and incidental cabin sounds have no playback channel in these loops. Electric loops use harmonics of the measured winding tone and have their own drive and release references.

Recorded RPMs are estimates unless explicitly labelled by the recordist. The source files provide no synchronized torque, pedal or tachometer channel. Load and release labels describe the selected driving passage. Volt uses relative playback references derived from the electric tonal line. Its source provides neither shaft speed nor a regeneration measurement.

The banks use mono signed PCM16 at 22.05 kHz. From the repository root, run `python tools/audio/prepare_engine_banks.py ORIGINAL_WAV_DIRECTORY` to recreate all 141 primary motor loops. The directory must include the secondary steady-reference WAVs named in the manifest. Pass `--car veloce` to rebuild one bank. The source basenames, order estimates and time intervals are in the preparation tool. Only the prepared game loops ship.

The shift-selector clips `selector-{road,dct,sequential,rally}-{up,down}.wav` use Ziph's interior gear-stick recordings from [Some sounds (CC0)](https://opengameart.org/content/some-sounds-0). Original WAV numbers are road 01/02, DCT 04/10, sequential 06/11 and rally 03/09. Each excerpt isolates and filters a single detent. The native mixer applies gearbox-specific gain and timing. Volt uses a single forward ratio.

Nox Sound also supplies the ignition and horn, a gravel texture, the handbrake and the forest, mountain and harbor ambience. The start area uses reflections of the live vehicle buses near the stands. SoundBits and BlueZone supply metal layers for barrier and body panel impacts. The legacy short skid transient by Rasterloom remains in the sample bank. The new tyre mixer handles braking continuously. The continuous tyre layers use the CC0 references above. See the manifest for the exact takes and ambience excerpt times.

## Native engine and track layers

Run `python tools/audio/prepare_race_sound.py` from the repository root with NumPy 1.26.4 and SciPy 1.13.1. The generator produces the 22 WAV files in `race/`. It needs the local car profiles and Nox Sound’s CC0 ignition clip already in `recorded/`. The microphone banks remain unchanged. The new timbres are artistic approximations for APEX cars.

- Each `*-intake.wav` contains 72 four-stroke cycles at a reference speed of 3600 RPM. The engine voice follows crank speed and Doppler, varying the inlet level with pedal attack, load, engine position and installed intake. The Volt layer uses reduction tones and airflow instead of cylinder pulses. It also brings out braking energy recovery.
- Each combustion `*-start.wav` combines that starter recording with a model-specific run-up, compression and firing envelope. Volt uses a synthesized contactor and inverter wake-up. These 20 vehicle clips require uncompressed mono PCM16 at 22050 Hz.
- `stands.wav` is original synthesized spectator ambience with group formants, cheering and scattered handclaps. It has no recorded speech. Its two gain zones follow the two groups of spectator meshes in APEX Park. `staging.wav` is an original synthesized drag paddock with fans and air tools. Both are looping stereo PCM16.
- Stereo taps return the live car mix with different delays and damping in the garage, stands, port, drag strip and mountains. Wind level responds to road speed and window opening. Air displaced by a close car follows relative speed, distance and pan. The in-game audition uses the live gearbox at a prescribed road speed and restores the manual controls after 12 seconds.

## Updating the native bank

The playback anchors and source credits are in `recorded/bank.json`. Provide original or redistribution-cleared recordings with consistent microphone placement. Capture idle and several stable speeds under power and on release. Include measured RPM and load when available. Run `node games/apex-grand-prix-godot/scripts/audio/tests/export_audio.mjs` from the repository root to regenerate the procedural fallback and control fixtures after an acoustic profile change. Native PCM is imported directly by Godot.

## Godot integration

- The drivetrain exports shaft torque after thermal and ECU limits. `NativeAudioVoice` uses the torque, RPM, throttle and configured acoustic profile, including the turbo's rise and decay. Volt uses electrical drive and regenerative power from the physics.
- `NativeAudioModel.gearbox_transition` reads the remaining torque cut and selects its depth by gearbox type. `NativeAudio` queues the mechanical engagement at the end of the cut. Its quiet upshift and downshift transients share the buffered mechanical stream with the gearbox whine. Road, DCT, sequential and rally boxes have separate envelopes. Volt has one forward ratio.
- Contact is simulated by axle. Four wheel positions classify the surface and apportioned load. Longitudinal slip, lateral angle, pressure, compound, temperature and wear influence scrub. Near opponents use their own slip and existing contact state in the spatial mix. Road materials currently include asphalt, kerb, gravel and grass.
- Listener position and facing follow the camera. Rival engine and tyre voices pan and attenuate with distance. Radial velocity alters engine playback for passes. Body and barrier impacts use different recorded layers and contact positions. Cockpit attenuation depends on the opening of the windows and the car's acoustic profile.
- APEX Park has a forest bed away from the stands. The grandstands add a localized crowd and reflections of passing vehicles. Sierra Alta and Port Aurora use their own outdoor beds. The wind layer grows with speed. Track reflections apply to sound sources on the track; wind, outdoor beds and menu cues remain dry.
- Brake modulation, actual road load, temperature and fan settings control the mechanical layer. The race exposes barrier and body contacts but has no component damage state, wind vector, wet grip, aquaplaning, engine stall or detachment simulation. Those effects need corresponding state before they can be enabled. Tunnel and obstruction acoustics need scene geometry or explicit acoustic zones. While the condensed network snapshots provide RPM, gear and drift, the exact remote shift cut and detailed remote wheel slip remain local-simulation features.
- **Settings → Sound → Check audio** opens a standalone audition using the production graph. Change car, RPM, throttle, speed, slip, brake, surface, circuit and camera. Use the two gear buttons after starting playback. Select a group to hear it alone. **F8** toggles diagnostic readings during a race.
- Streaming masks, priority and cache are local. There are eight synthesis streams, four of which are reserved for nearby opponents. Pausing or muting suspends their queues. Stop and scene exit release streams and remove their buses.

For a new surface, add the track classification or dispatch a material in `contact_mix`, then add the appropriate rolling profile and slip response in `_update_beds`. For a new compound, use the simulated grip and thermal window from the driving model. For a new powertrain, declare its acoustic geometry and pulse pattern in the profile exporter. Supply recorded RPM, load and mic placements with each calibrated bank. Wire new events at the point where the simulation emits the physical result.

Run the native audio regression by importing the project with Godot and running `res://tests/audio/test_native_audio.gd` as a headless script. It checks all ten profiles, fixture parity with the drivetrain, recorded loop level and wrap, both manual shift directions, automatic shift timing, engine cut versus mechanical engagement, EV behavior, camera attenuation, tyre contact, collision routing, volume controls and scene cleanup. The exported game should also be checked with an eight-car race in all four cameras and through the sound audition dialog.

## Other sources reviewed

- Nox Sound’s Essentials Series grants CC0. <https://nox-sound-design.itch.io/essentials-series-sfx-nox-sound>
- The listed Vehicle SFX Free page returned 404. <https://heyheythere.itch.io/vehicle-sfx-free>
- Rasterloom’s Lite pack contains synthesized clips, including four RPM regions from one sedan design. The licence permits use in games and restricts redistribution of standalone files. <https://rasterloom.itch.io/drive-destroy-sfx-lite>
- Sonniss GameAudioGDC permits use in finished games. Its licence prohibits AI/ML training. This repository keeps only the edited loops integrated with the game. <https://sonniss.com/gameaudiogdc/> · <https://sonniss.com/gdc-bundle-license/>
