# MOTERRAIN Radio

The release ships 21 local Vorbis files in `games/apex-grand-prix-godot/assets/audio/radio`. Each station has its own live programme in multiplayer. Keep Godot looping disabled. Offline the receiver follows the player's finished signal. The file IDs, titles and decoded durations live together in `scripts/audio/radio_catalog.gd`. Append new entries to preserve each pilot's saved indices. Check the files with `tests/audio/test_car_radio.gd` and the network rotation with `scripts/network/tests/test_radio.gd`.

| Files | Station | Music |
| --- | --- | --- |
| 01–05, 16–17 | Blue Mile | Table for Two, Paloma, Amber Booth, The Long Way, Tail Lights, Velvet Exit, Saltwater Drive |
| 06–10, 18–19 | Tape Deck | Rain Check, VHS Summer, Underpass, Polaroid, Platform 6, Window Seat, After the Rain |
| 11–15, 20–21 | Redline | Cold Start, Countersteer, Sector Purple, Overtake, Daybreak Run, Vector Coast, Brake Lights |

The release masters are the checked-in Ogg files. In 2.2.29, 02 cuts two quiet bars at the break. Tracks 04, 05, 07 and 09–15 cut four bars there. These are beat-aligned edits of the previous stereo masters with short crossfades before the returning attack. Files 01, 03, 06 and 08 are unchanged. Tracks 16–21 are original instrumental recordings generated with OpenAI Sound for MOTERRAIN, level matched and faded for the station transitions. The 21 masters run for 51 min 15 s.

## Instrument credits

The original 15 compositions combine synthesis with individual instrument recordings from the [Versilian Community Sample Library](https://github.com/sgossner/VCSL/tree/c1ea7bcc3c7309650ab0da9d15c9cd1fbc4a4c7e), published under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The recordings include close piano, saxello, vibraphone, snares, hi-hats, suspended cymbal and shaker. The source manifest lists each recording with its pinned URL and checksum.

## Before replacing a master

Keep any exports from the original arrangement tools in a scratch directory. Those tools predate the radio edits and the six new recordings. They cannot rebuild the current bank. Import finished audio in Godot 4.7.2 and verify duration, peak levels, rhythm and joins before updating the catalog. Keep raw takes and intermediate files outside the game.
