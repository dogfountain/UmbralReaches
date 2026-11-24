extends RefCounted
## The three signature landmarks' lore (core/world/realm/landmarks/): what the stones, pages and plaques at the Falling Mountain,
## the Drowned Tower and the Moonbridge say. Entry shape: lore_db.gd; the shared table takes these in its `# --- landmarks ---` block,
## and PLACE_INFO (the codex's place pages) takes the three rows below.

const TEXTS := {
	# --- the Falling Mountain ---
	"fm_birth": {"region": "fallmtn", "kind": "tablet", "title": "The first stone",
		"text": "Cut by a hand that did not trust the mountain: HERE THE WATER STARTS. Under it, in a rougher hand: AND DOES NOT STOP. The pilgrims drank at this pool before the ash came down it grey."},
	"fm_hermit": {"region": "fallmtn", "kind": "page", "title": "A hermit's page, weighted with a stone",
		"text": "I came to the pool to be quiet and found the quiet was a roar. A month in I stopped hearing it. Then I heard what was under it: the mountain counting. It has not come to the end of its count. I have stopped counting along."},
	"fm_shrine": {"region": "fallmtn", "kind": "rune", "title": "Cut behind the water",
		"text": "WHAT FALLS ARRIVES. Two small hands are cut beside it, cupped, and the stone between them is worn smooth and holds a little rain. Someone has left a bead there, and a tooth."},
	# --- the Drowned Tower ---
	"dt_causeway": {"region": "drowned_tower", "kind": "plaque", "title": "Cut on the first stone",
		"text": "THE STONES ARE LAID FOR ONE LAMP-CARRIER AT A TIME. If the water is over them, wait for the dark to lower it. If it is not over them and you cannot see them, wait longer."},
	"dt_stair": {"region": "drowned_tower", "kind": "page", "title": "A page, pinned to the stair wall",
		"text": "Two hundred and twelve steps. I count them with the oil, each night, going up. The count is never the same coming down. Tonight it was two hundred and twelve up and two hundred and eleven down. I have stopped asking which one I left behind."},
	"dt_lamp": {"region": "drowned_tower", "kind": "letter", "title": "A letter on the table, to whoever relights the Spire",
		"text": "I am not the one who keeps this lamp, though my hands are black with it. I came up to see who was. The oil is warm. The wick is new. The chair faces the window and the window faces the Spire. I will sit a while. Do not wake me if I seem to sleep."},
	# --- the Moonbridge ---
	"mb_ring": {"region": "moonbridge", "kind": "rune", "title": "The ring's one carved stone",
		"text": "NINE STONES, NINE NIGHTS, NINE NAMES. Stand where the light falls and say the one you have forgotten. The stones keep the rest, and give it back to the next who stands there, in the wrong voice."},
	"mb_crest": {"region": "moonbridge", "kind": "tablet", "title": "On the crest, facing north",
		"text": "From here the shepherds watched every road their flocks took north. They cut a notch in this stone for each flock that left. The old notches are weathered to dimples. The last three are fresh."},
}

const PLACE_INFO := {
	"fallmtn": {"name": "The Falling Mountain", "line": "where the Sorrow is born",
		"text": "A peak at the Crowns' west end with a cleft in it, and out of the cleft a river that falls in two stages into a pool that has never been still. A ledge path climbs behind the water to a lookout cave; a hermit keeps the pool's bank. From the road it is a grey triangle and a white thread. At night the thread is the brightest cold thing in the west."},
	"drowned_tower": {"name": "The Drowned Tower", "line": "the lamp no one should be tending",
		"text": "A leaning tower on a rock island in Stillwater, the lamplighters' first watch before the Spire was raised. When the lake rose the keeper stayed. One window is lit every night. A causeway of stepping stones, half drowned, leads to the door."},
	"moonbridge": {"name": "The Moonbridge", "line": "the arch the moon keeps the key to",
		"text": "A natural arch of rock on the downs' south crest, cut by wind, thirty metres from foot to crown. On clear nights the moon shines through it onto a ring of nine standing stones. A stair climbs its back and a path runs along the crest to a view of every road the shepherds took."},
}
