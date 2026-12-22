# MOTERRAIN Radio

The game uses the 15 finished Vorbis tracks in `games/apex-grand-prix-godot/assets/audio/radio`. They are local files. Leave Godot looping disabled. Offline the receiver advances on the audio player's finished signal. In a room the shared timeline advances independently of mute or decoder state. Update the decoded lengths in `scripts/network/radio_air.gd` when replacing music and run `tests/audio/test_car_radio.gd`.

| Bank | Station | Music |
| --- | --- | --- |
| 01–05 | Blue Mile | Table for Two, Paloma, Amber Booth, The Long Way, Tail Lights |
| 06–10 | Tape Deck | Rain Check, VHS Summer, Underpass, Polaroid, Platform 6 |
| 11–15 | Redline | Cold Start, Countersteer, Sector Purple, Overtake, Daybreak Run |

The song order in `charts.py` matches `scripts/audio/car_radio.gd`. The charts supply tempo, key, the two chord sequences, melodic phrases and the order of eight-bar sections. The offline arranger plays the rhythm sections, variations and solos with a fixed seed per song. Mastering measures the full song before applying one gain and a soft peak limit.

## Instrument credits

The original compositions combine synthesis with individual instrument recordings from the [Versilian Community Sample Library](https://github.com/sgossner/VCSL/tree/c1ea7bcc3c7309650ab0da9d15c9cd1fbc4a4c7e), published under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The recordings include close piano, saxello, vibraphone, snares, hi-hats, suspended cymbal and shaker. The source manifest lists each recording with its pinned URL and checksum.

## Rebuilding

Run from the repository root with Python 3.12, NumPy, SciPy, SoundFile and FFmpeg with libvorbis and libmp3lame. Only the initial download requires network access. The working directory holds the raw samples, uncompressed stereo mixes and MP3 listening copies. Keep it outside the game.

```sh
work="$(mktemp -d)"
tools=tools/godot-assets/radio
python3 "$tools/arrange.py" "$work" --fetch
python3 "$tools/master.py" "$work" games/apex-grand-prix-godot/assets/audio/radio "$work/listen"
```

Append track numbers from 1 to 15 to both commands to render a subset. Run `arrange.py` with `--excerpt` for eight-bar sketches in the clips subfolder. Run the full render before mastering.

Import in Godot 4.7.2. Run `tests/audio/test_car_radio.gd` with an isolated HOME and APEX_ISOLATED_ROOT. The test validates all 15 streams, playback, rapid station changes, mixer controls, focus, natural rollover, preview and profile settings. Keyboard race and Valley tests cover both driving modes.
