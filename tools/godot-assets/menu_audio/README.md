# MOTERRAIN · Menu score and interface sounds

Three original electronic instrumentals. All instruments and drums are synthesized offline. The music renderer uses no recordings, soundfonts or network services. The game loads the finished Ogg and PCM files locally.

| Section | Music | BPM | Bars |
| --- | --- | --- | --- |
| Home and pilot | Offset | 103 | 64 |
| Garage and workshop | Relay | 108 | 64 |
| Race selection, career, briefing and Valley planner | Vector | 97 | 64 |

Offset uses a syncopated two-bar phrase with two short C-sharps leading into E. Relay moves the accents around the bass line on a steady four-beat kick. Vector leaves longer spaces between phrases. Settings keep the previous theme playing. When changing tracks the outgoing beat fades faster than the incoming one.

## Interface sounds

The existing 24 stereo control sounds remain unchanged. The four mechanical recordings used for interface sounds are offered under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).

- [ASMR Keyboard Clicks](https://freesound.org/people/ASMR_Tingles/sounds/530427/) by ASMR_Tingles.
- [Button click wheel](https://freesound.org/people/Audy_Leonard/sounds/431818/) by Audy_Leonard.
- [Turn radio knob](https://freesound.org/people/greatsoundstube/sounds/629305/) by greatsoundstube.
- [Digital Radio Rack Unit Button Snap](https://freesound.org/people/Joao_Janz/sounds/477614/) by Joao_Janz.

## Rendering

From the repository root with Python 3.12, NumPy, SciPy, SoundFile and FFmpeg with libvorbis installed, run the following.

```sh
out="$(mktemp -d)"
bank=games/apex-grand-prix-godot/assets/audio/menu
gen=tools/godot-assets/menu_audio
python3 "$gen/score.py" "$out"
for track in offset relay vector
do
    ffmpeg -y -i "$out/$track.wav" -c:a libvorbis -q:a 5.55 \
      -metadata artist=MOTERRAIN -metadata title="$track" "$bank/$track.ogg"
done
```

Pass `--sketch` after the output directory to audition only the first eight bars. Keep the complete 64-bar files for release. Delays, drum tails and groove envelopes wrap at the exact bar length. The render rotates the seam away from drum transients. The importer must loop each Ogg from zero, with no fade or added silence.

Reimport with Godot 4.7.2 and run `tests/audio/test_menu_audio.gd` under an isolated test profile to check the Vorbis loop, transitions, key variants, mixer and resource lifetime.

The optional interface-only preparation step downloads the four credited recordings.

```sh
python3 "$gen/sources.py" "$out/raw"
python3 "$gen/switches.py" "$out/keys" "$out/raw"
cp "$out"/keys/*.wav "$bank/"
```
