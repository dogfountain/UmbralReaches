extends RefCounted
## The mix's priority table, as data (docs/sound_aaa/basis.md, "the mix"). Dialogue > combat > music > ambience, in an HDR spirit:
## what matters most sits at the top of a fixed loudness window and pushes the rest down for as long as it speaks, then lets them back
## slowly. The window is stated in LU relative to dialogue (0): a category is never made louder than its place, and a lower one is
## ducked only by as much as keeps the gap (so two loud things never stack into silence: MixDirector keeps the smallest request).
## MixDirector.priority(kind) turns a kind into ducks on the buses it owns (Music and Ambience); the SFX buses are balanced by their
## own level and compressor. No class_name.

## where each category sits in the window (LU below dialogue). Authoring target for the buses' levels and the rendered stems.
const WINDOW := {"dialogue": 0.0, "boss_stinger": -3.0, "combat": -6.0, "stinger": -8.0, "music": -14.0, "ambience_spots": -17.0, "ambience_beds": -22.0}

## kind -> {bus: duck dB, hold s, release s}: what a thing speaking at its place does to the ones beneath it.
const DUCKS := {
	"dialogue": {"Music": [-10.0, 1.0, 1.6], "Ambience": [-7.0, 1.0, 1.6]},
	"boss_stinger": {"Music": [-14.0, 6.0, 3.0], "Ambience": [-9.0, 6.0, 3.0]},
	"stinger": {"Music": [-10.0, 3.0, 2.5], "Ambience": [-6.0, 3.0, 2.5]},
	"combat": {"Ambience": [-4.5, 6.0, 4.0]},
	"menu": {"Ambience": [-6.0, 0.5, 0.8], "Music": [-4.0, 0.5, 0.8]},
}


static func ducks(kind: String) -> Dictionary:
	return DUCKS.get(kind, {})
