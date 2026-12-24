extends RefCounted
## Keep original filenames and saved station slots stable across releases.
## Durations are in milliseconds. Only the currently tuned file is loaded.
const SONGS := [
	[ # Blue Mile
		{"file": 1, "title": "Table for Two", "ms": 137483},
		{"file": 2, "title": "Paloma", "ms": 131590},
		{"file": 3, "title": "Amber Booth", "ms": 156619},
		{"file": 4, "title": "The Long Way", "ms": 132514},
		{"file": 5, "title": "Tail Lights", "ms": 144340},
		{"file": 16, "title": "Velvet Exit", "ms": 144000},
		{"file": 17, "title": "Saltwater Drive", "ms": 144000},
	],
	[ # Tape Deck
		{"file": 6, "title": "Rain Check", "ms": 151919},
		{"file": 7, "title": "VHS Summer", "ms": 150701},
		{"file": 8, "title": "Underpass", "ms": 164911},
		{"file": 9, "title": "Polaroid", "ms": 158582},
		{"file": 10, "title": "Platform 6", "ms": 135725},
		{"file": 18, "title": "Window Seat", "ms": 145000},
		{"file": 19, "title": "After the Rain", "ms": 147000},
	],
	[ # Redline
		{"file": 11, "title": "Cold Start", "ms": 147437},
		{"file": 12, "title": "Countersteer", "ms": 148575},
		{"file": 13, "title": "Sector Purple", "ms": 140648},
		{"file": 14, "title": "Overtake", "ms": 151038},
		{"file": 15, "title": "Daybreak Run", "ms": 154916},
		{"file": 20, "title": "Vector Coast", "ms": 144000},
		{"file": 21, "title": "Brake Lights", "ms": 144000},
	],
]

static func valid_index(slot: int, index) -> bool:
	return (index is float or index is int) and is_finite(index) and index >= 0 and index < SONGS[slot].size() and index == int(index)
