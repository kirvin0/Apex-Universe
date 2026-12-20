# MOTERRAIN menu audio

Stillwater, Satin and Contours are original compositions for MOTERRAIN. The two three-note gestures in `SIGN` return with different voicings, spacing and accents. The short isolated piano example is for listening only. It never interrupts playback.

The synthesizer adds a sampled close-miked piano to the score. The interface bank combines 24 rendered stereo sounds from short mechanical contacts and pressure noise. Press, page, pick, focus, step and latch each rotate between three takes. Mouse hover is silent.

## Recording credits

The source recordings are offered under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The piano recording uses the soft close pair without pedal. For the controls, the public high-quality audio clips linked by the recording pages were trimmed, layered, filtered and time-scaled.

- [Versilian Community Sample Library](https://github.com/sgossner/VCSL/tree/c1ea7bcc3c7309650ab0da9d15c9cd1fbc4a4c7e) by Versilian Studios, Steinway B, NoSus Close, vl2.
- [ASMR Keyboard Clicks](https://freesound.org/people/ASMR_Tingles/sounds/530427/) by ASMR_Tingles.
- [Button click wheel](https://freesound.org/people/Audy_Leonard/sounds/431818/) by Audy_Leonard.
- [Turn radio knob](https://freesound.org/people/greatsoundstube/sounds/629305/) by greatsoundstube.
- [Digital Radio Rack Unit Button Snap](https://freesound.org/people/Joao_Janz/sounds/477614/) by Joao_Janz.

## Offline rendering

Run from the repository root with Python 3.12, NumPy, SciPy, SoundFile and FFmpeg with libvorbis installed. Only the optional source preparation step uses the network. The game loads the finished Ogg and PCM files locally.

```sh
out="$(mktemp -d)"
bank=games/apex-grand-prix-godot/assets/audio/menu
gen=tools/godot-assets/menu_audio
python3 "$gen/sources.py" "$out/raw"
python3 "$gen/score.py" "$out" "$out/raw/notes"
python3 "$gen/switches.py" "$out/keys" "$out/raw"
cp "$out"/keys/*.wav "$bank/"
for track in stillwater satin contours
do
    ffmpeg -y -i "$out/$track.wav" -c:a libvorbis -q:a 5.55 \
      -metadata artist=MOTERRAIN -metadata title="$track" "$bank/$track.ogg"
done
```

| Section | Theme | BPM | Bars |
| --- | --- | --- | --- |
| Home and pilot | Stillwater | 72 | 64 |
| Garage and workshop | Satin | 80 | 48 |
| Race selection, career, briefing and Valley planner | Contours | 66 | 48 |

Keep each song at its exact rendered length. Notes, delays and the reverberation tail wrap around the boundary. Trimming, fading the file or padding it with silence will break the loop. Each Ogg uses the Godot loop flag at zero. The game handles fades and remembers playback positions while it is open.

Reimport with Godot 4.7.2 and run `tests/audio/test_menu_audio.gd` under an isolated test profile. The test decodes across the actual Vorbis loop and checks input, faders, settings, muting and bus lifetime.
