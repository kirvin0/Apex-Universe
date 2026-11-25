# Audio assets

The six short engine loops in `engines/` are edited excerpts from the CC0 *Performance Cars* field-recording pack by muted.io. The pack page identifies the 68 recordings as CC0: <https://muted.io/performance-cars/>.

Source recordings used (original pack filenames): `002`, `006`, `016`, `029`, `039`, and `042`. The game copies are downmixed to mono, filtered, downsampled to 32 kHz, trimmed, and crossfaded for looping.

The tyre friction loops `tyres/scrub.wav` and `tyres/slide.wav` are edited excerpts from Dorian CLAIR's **Crissement de pneus #1** and **#4**, distributed by LaSonothèque under CC0:

- https://lasonotheque.org/crissement-de-pneus-1-s2368.html
- https://lasonotheque.org/crissement-de-pneus-4-s2371.html

The pages describe real car-tyre recordings, mono 48 kHz / 24-bit, and permit editing and redistribution in games including commercial projects. Bundled excerpts are filtered, normalized, crossfaded for looping and saved as mono 48 kHz / 16-bit PCM. Processing is reproducible with `tools/prepare_tyre_audio.py` from the original BWF downloads. They load locally and require no external audio service. The wind loop `environment/track-wind.ogg` uses Joseph Sardin’s **Vent fort #4** (LaSonothèque, CC0). The 19-second excerpt starts 6 seconds into the original. A high-pass at 67 Hz, low-pass at 5.2 kHz and 550 ms wrap crossfade prepare the stereo loop, encoded as Vorbis at 32 kHz. <https://lasonotheque.org/vent-fort-4-s0154.html>

These earlier engine loops remain available as a fallback. The Windows game now uses the recordings below as its primary bank.

## Windows recording bank

[The recording manifest](recorded/bank.json) lists the authors, original filenames, source collections and excerpt times. RPM values come from the recordist's label where provided. The other combustion values are estimates from the firing harmonics. Volt's entry identifies a playback reference for its electric mechanism recording.

| APEX car | Recorded references |
| --- | --- |
| Aurora S1 | BMW E30 and low-RPM material from Nox Sound |
| Veloce GT | Nissan GT-R R35, left valve microphone. Lower-energy passages on lift; upper RPM bands pitch-extended from the same recording (source RPM and excerpt times in the manifest). |
| Nord RS | BMW M4 driving and unloaded takes |
| Tempest X | Porsche Cayenne 4.8 V8 |
| Pinnacle V12 | Lamborghini Aventador and Aston Martin DB9 V12 |
| Kerbside | Ford Focus RS |
| Cinder | Dodge Challenger 426 Hemi and Ford Mustang Mach 1 |
| Stratos | BMW 3 Series E46 |
| Volt E-RS | 3maze electric motor for the drivetrain texture |
| APEX GT | BMW Z4 GT3 |

The native mixer fades between adjacent RPM anchors and blends in its procedural acoustics beyond the recorded range. The coast slot currently uses neutral or unloaded recordings. Actual overrun still follows the simulated throttle, torque and engine speed. Use independent measured on-throttle and off-throttle passes when they become available.

The game uses short, filtered and crossfaded mono PCM16 loops at 22.05 kHz. It loads the banks during audio setup and keeps them in memory during the race. To replace a loop, keep the anchors in ascending RPM order and record the source time, speed reference, microphone and load status. Maintain the loop boundary and check the mix between anchors and at the rev limiter.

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

Use original or redistribution-cleared PCM, typically mono 48 kHz, with a stable measured RPM, consistent recording gain and mic position, no gear change, no music, no wind or tyre sound. Capture idle and several steady anchors up to redline under power and on overrun. Document the source and licence before adding files. The example paths above illustrate the format. Run `node games/apex-grand-prix-godot/scripts/audio/tests/export_audio.mjs` from the repository root after copying the supplied mono PCM16 recordings into the Godot assets folder. Godot loads the compiled banks and matches pitch to crank RPM within the playback cap. The two nearest RPM anchors crossfade on each of the power and coast buses. The procedural engine remains available while files load or if decoding fails. The current Volt profile generates electrical layers without playback from the combustion bank.

Recordings most useful for the next content pass include separate close exhaust and induction takes, straight-cut gear whine, loaded EV motor/inverter and reduction gear, asphalt and gravel at different speeds, suspension and brake transients, and controlled wind recordings with cabin and exterior mics. The current CC0 field excerpts are not calibrated multi-RPM recordings of the in-game cars.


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
