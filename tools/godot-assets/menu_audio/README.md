# MOTERRAIN menu audio

The original score and switch sounds are synthesized offline. There are no sampled instruments or third-party recordings in this bank. Only the rendered Ogg and PCM files and their Godot import settings ship with the game. Existing driving sounds are independent.

Run from the repository root with Python 3.12, NumPy, SciPy, SoundFile and FFmpeg with libvorbis installed. Use a temporary directory for the lossless masters.

```sh
out="$(mktemp -d)"
bank=games/apex-grand-prix-godot/assets/audio/menu
python3 tools/godot-assets/menu_audio/score.py "$out"
python3 tools/godot-assets/menu_audio/switches.py "$out/keys"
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
