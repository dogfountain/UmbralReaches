extends RefCounted
## The gear-gap hint. Item level changes no number in a fight (the Paths, spells, vows and sets are the power; the one thing
## that asks for it is a great one's door, Acts.BOSSES through worn_level() below), but a wanderer in
## worn-out gear on deep ground is worth a word: the plate says when the average item level of the four slots (an empty slot
## counts nought) is well behind what a pawn of that ground's level calls for. A piece's item level is 8 + 7 per rarity +
## 3 per raise (+3 set, +4 named, +6 legend). Gear to expect at a pawn's level L is 10 + 1.2 L (level 6: 17, 18: 32, 38: 56):
## what the great ones and the tasks before that ground give, hardly raised. (23 Dec: 8 + L asked for 26 where everybody
## wears 35, so nobody was ever told.) Behind by BEHIND or more, on ground rated Even or worse, is a hint; never in a town.
## Pure and static; load by path. Read twice a second at most (the minimap's place scan).
const GearStats := preload("res://core/items/gear_stats.gd")
const GearDB := preload("res://core/items/gear_db.gd")
const BEHIND := 6


## The average item level of the four slots worn now (an empty slot is 0).
static func worn_level() -> int:
	var total := 0
	var pieces: Dictionary = GearStats.worn(GearStats.state())
	for slot: String in GearDB.SLOTS:
		if pieces.has(slot):
			total += GearDB.item_level(pieces[slot] as Dictionary)
	return roundi(float(total) / float(GearDB.SLOTS.size()))


## The item level a pawn of `level` calls for.
static func want(level: int) -> int:
	return 10 + roundi(1.2 * float(level))


## "" or a short note: `level` is the pawn's level where the wanderer stands, `band` Danger.band (0 haven .. 4 deadly).
static func note(level: int, band: int) -> String:
	if band < 2:
		return ""
	var have := worn_level()
	var need := want(level)
	if need - have < BEHIND:
		return ""
	if have == 0:
		return "No gear worn: ground like this wants item level %d" % need
	return "Gear behind: item level %d, ground like this wants %d" % [have, need]
