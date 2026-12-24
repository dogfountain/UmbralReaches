extends RefCounted
## What the guide (core/story/guide.gd) says, per step of the story's spine: the banner's "where" line, what Hearthward's
## people call out when the wanderer walks past (a bark: one line, once per person per step), and what they answer
## when asked "Which way?" in a conversation. House style (docs/LORE.md): terse, concrete; nobody explains the
## world, they point at it and complain. Directions are from Hearthward (the spawn fire, 0, 33): the meadow fire is
## north, the Ring west up the Thornwood's hill, the Ossuary south under the Waiting Field, the Keg east; the Anchorholds
## north-east in the Crowns' face past Stillwater, the Siege Lines south of Weirford in the west, the summit far east past
## Lastlight. The barks and answers are Hearthward's (the first two acts, while the guide is on); every step has a banner.
## Load by path (no class_name): const GuideLines := preload("res://core/story/guide_lines.gd")

## step id -> the banner's name for the step (the tracker keeps the whole sentence)
const SHORT := {
	"arrive": "Find the keep",
	"first_fire": "Kindle the meadow fire",
	"errands": "Earn Hearthward's trust",
	"thorn_seal": "Break the thorn seal",
	"thornwarden": "Cut the Thorn Heart",
	"oss_seal": "Break the gallery seal",
	"bone_abbot": "Take the Abbot's crown",
	"peal": "Brannoc's bells",
	"anchoress": "End the Anchoress's prayer",
	"crown": "Silence the Speaking Crown",
	"summit_seal": "The road to the door",
	"warden": "Shut the door",
	"return": "Back to the Keg",
	"walk": "The Long Walk",
}

## step id -> the banner's second line (where it is)
const WHERE := {
	"arrive": "The Kindled Keg, east of the fire. The keep is behind the bar.",
	"first_fire": "North, up the lane past the last house. Light is somewhere to stand.",
	"errands": "Hearthward's people, where the gold marks are. Three tasks handed in, a fire lit, and the doors are yours.",
	"thorn_seal": "West, past the glade, up the hill in the Thornwood.",
	"thornwarden": "The Ring, on the Thornwood's hill.",
	"oss_seal": "South, under the Waiting Field: down the Lych Way to the Landing, over the bridge.",
	"bone_abbot": "The Abbot's hall, at the bottom of the Ossuary.",
	"peal": "Brannoc drinks at the Kindled Keg.",
	"anchoress": "North-east, past Stillwater, up the cliff road into the Crowns' face. Tamsin Hale walks it with bread.",
	"crown": "West along the road to Weirford, then south into the Siege Lines. The skull lies in the middle of the earthworks.",
	"summit_seal": "East along the road, past Saltmarket to Lastlight, then north to the Rift's lip and down the Cinder Way.",
	"warden": "Through the ward, up the summit's stairs, onto the dais under the sky.",
	"return": "The Kindled Keg. The keep is behind the bar.",
	"walk": "The forty-first stone first, then the Chapel, the Glade, Maud's door and the first lamp-post, one after another.",
}

## step id -> lines a passer-by calls out (one is picked per person)
const BARKS := {
	"arrive": [
		"The keep's in the Keg. Lit door, east of the fire. He's been waiting on somebody with a lantern.",
		"You'll want the keep. The Kindled Keg, the big house with the lamps in it.",
		"Keg's that way. East. Follow the noise and don't touch the dice.",
		"Lantern-bearer. The keep said one would come. Kindled Keg, behind the bar.",
	],
	"first_fire": [
		"Meadow fire's gone cold. North up the lane, where the oaks start.",
		"North, out in the meadow. That brazier's not been fed since the sky went.",
		"You've a lantern. The meadow brazier needs it more than we do.",
	],
	"errands": [
		"Nobody walks to the Ring on the keep's say-so. Do a turn for us first. Anyone with a mark over them.",
		"You want the doors? Prove you'll come back from them. Start with the yard. Somebody's always lost something.",
		"The keep trusts lanterns that have done some carrying. Ask round the yard.",
	],
	"thorn_seal": [
		"The thorn seal's west, on the Thornwood's hill. Mind the roots.",
		"West, past the glade. The hedge has a mouth. Something's stopped it.",
	],
	"thornwarden": [
		"The Ring's up the western hill. Don't stand where the stones lean.",
		"Thornwarden keeps the Ring. West, uphill. Cut its heart out and the wood forgets you.",
	],
	"oss_seal": [
		"The gallery's under the Waiting Field. Follow the coffin stones down the Lych Way.",
		"South, down the Waiting Field's road. The bridge, then the gate.",
	],
	"bone_abbot": [
		"The Abbot's at the bottom of the pit, counting. Don't answer him.",
		"Down the Counting Stair. All the way. He'll be the one with the crown.",
	],
	"peal": [
		"Brannoc's at the Keg, talking bells into his cup. Go and let him.",
		"The bellwright's son is at the Keg. He's been waiting on you to come back with both.",
	],
	"anchoress": [
		"There's a woman in the Crowns' face who prays and won't stop. North-east, past Stillwater. Tamsin feeds her.",
		"Up the cliff road past Stillwater. Somebody walled herself in there. She answered that bell. I heard it.",
	],
	"crown": [
		"The skull in the Siege Lines is still talking. West to Weirford, then south. You'll hear it before you see it.",
		"South of Weirford, in the earthworks. The Marches pulled him down and he's been reading at them since.",
	],
}

## step id -> the answer to "Which way?" in a conversation
const ANSWER := {
	"arrive": "The keep. The Kindled Keg, east of the fire: the lit door. He'll tell you what the night wants.",
	"first_fire": "Kindle the brazier in the north meadow, up the lane past the last house. A lit fire is somewhere to stand.",
	"errands": "Not to the doors, not yet. Help the yard first: anyone with a gold mark over them has work. Three done and a fire lit, and the thorn seal's yours.",
	"thorn_seal": "West, past the Glimmer Glade, up the hill in the Thornwood. The seal is in the hedge's mouth.",
	"thornwarden": "The Ring on the western hill. The Thornwarden's in it, and the heart's in him.",
	"oss_seal": "South, down the Waiting Field's road and along the brow, past the tomb, down the Lych Way. A stone bridge crosses the quarry to the gate.",
	"bone_abbot": "The bottom of the Ossuary. The Abbot's hall. Take his crown and don't let him count you.",
	"peal": "Back to the Keg. Brannoc knows what the door wants now.",
	"anchoress": "North-east, past Stillwater, up the cliff road into the Crowns' face. The Anchorholds. She is in the last cell.",
	"crown": "West along the road to Weirford, then south into the Siege Lines. The skull in the middle of the earthworks.",
}

## The choice villagers offer while the guide is on.
const ASK := "Which way?"
