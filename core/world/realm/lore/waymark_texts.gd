extends RefCounted
## What is cut, left and chalked at the waymarks (realm_waymarks.gd): terse, concrete, dark (docs/LORE.md). Each function draws
## one line from its pool with the caller's rng, so the same Realm reads the same every build. Colours are named in the
## text because they are in the world: crimson ribbons, saffron cloth, indigo banners, amber candles. A pool is dealt out whole
## before any of it comes again (the same dead lay buried in two countries).

const SCRATCH := [
	"Somebody has scratched a tally under the arrow: one stroke for each night they walked it. The strokes stop.",
	"A crimson ribbon is tied round the stone's neck. It has been renewed this month.",
	"Under the arrow, small: the ground is kinder than the sky.",
	"Saffron paint in the cut of every letter. Someone climbs here to keep it bright.",
	"A pebble on the capstone for every traveller who came back to leave one.",
	"The count was re-cut deeper by a steadier hand than the first mason's.",
]
const SHRINES := [
	"Candle ends in a ring of wax, amber still soft. A saffron cloth tied to the post, an indigo one under it, a crimson one over. Someone prays here every dusk and nobody has seen her.",
	"A tooth, a button, a ring with the stone prised out, set in a niche. The candle is lit. The wick is new.",
	"Offered: bread gone to stone, a child's shoe, a lock of red hair in a cord. Scratched into the base: FOR THE ONES WHO WALK AT NIGHT.",
	"Wax down the whole face of the post, layer on layer, years of it. The flame has never been seen to gutter, and there is no wind here that does not.",
	"An indigo banner, faded to the colour of a bruise, hangs from the arm. Beneath it the candles are lit in threes, always threes.",
]
const MENHIRS := [
	"A stone older than the road, ringed with cold fungus that gives its light in violet. The carvings on its face are not the Order's. Put a hand to them and the glow moves.",
	"Spirals cut in a stone no mason could have raised alone. The fungus ring round the foot is brighter on the side that faces the nearest grave.",
	"Moss, then a ring of pale caps, then a lean in the stone toward something under the hill. The carving is a door, drawn very small.",
	"The stone hums if you press an ear to it. The cyan light in the caps keeps the beat.",
]
const GRAVES := [
	["Wenna Hart", "WENNA HART, WHO CARRIED THE WATER. A crimson ribbon on the cairn, and a cup upturned so the rain cannot fill it."],
	["Tobyn Reeve", "TOBYN REEVE. HE KNEW THE ROAD. Under it, in a child's hand: he did not know this part."],
	["Old Marl", "OLD MARL, DROVER. HIS OXEN WALKED ON WITHOUT HIM AND WERE NEVER FOUND."],
	["Isolde Penn", "ISOLDE PENN, FIFTEEN. SHE SAID THE LIGHTS WERE KIND. THE LIGHTS ARE ON THE STONE NOW, AND SO IS SHE."],
	["Gareth Vane", "GARETH VANE, WHO WENT BACK FOR HIS DOG. The dog's bowl is still full."],
	["Sister Alma", "SISTER ALMA OF THE ORDER, WHO DID NOT ASCEND. A saffron cloth, tied by someone who loved her anyway."],
	["Hob and Hesta", "HOB AND HESTA. THEY WALKED TOGETHER. The cairn is built as one stone, and two."],
	["A Nameless Pilgrim", "NAME UNKNOWN. THE STONES WERE LAID BY SOMEONE WHO HAD NO TIME FOR LETTERS."],
	["Corin Ash", "CORIN ASH, SMITH. His hammer is wedged in the cairn. Nobody has dared to take it out."],
	["Maud Tilley", "MAUD TILLEY, MIDWIFE TO THE ROAD. SHE BROUGHT FORTY-ONE INTO THE DARK AND SEEMED TO BELIEVE IT WAS BETTER."],
]
const SIGNS := [
	"The arm points to %s, and has been turned to point somewhere else, and turned back. The nails have been prised out and hammered in again.",
	"The post is split by the cold. The arm on the ground says %s, and under it, chalked: not any more.",
	"A broken signpost. What is left of the arm points on toward %s. Someone has hung a crimson rag from it, a knot for every night they walked.",
]
const WARNINGS := [
	"TURN BACK, cut deep into the post. The lantern burns crimson, a colour no oil gives. Whoever keeps it is not afraid, and you should be.",
	"A lantern on a pole, the glass red. Hung with the Order's rope, and the rope cut. The warning has been scratched out, and cut again.",
	"The pole is black with soot to the height of a man. Under the red lantern, a notice: THE ROAD ENDS FOR SOME. IT HAS BEEN DECIDED WHICH.",
]
const CRUMBS := [
	"Three stones laid as an arrow, and each pointing at a smaller three. They lead toward %s. Whoever laid them wanted to be found, by the right person.",
	"A tablet leaning on a cairn, the arrow cut so deep it holds rain. The trail of cairns beyond runs to %s, each nearer than the last, and the last one glows.",
	"A hand cut in the stone, one finger out. The cairns that follow it go toward %s. A saffron cloth is tied to every second one.",
]


static var _left := {}                  ## a pool's name -> the indices not yet dealt
static var _dealer := 0                 ## the build's rng (instance id): another build deals afresh


static func _deal(rng: RandomNumberGenerator, pool: String, n: int) -> int:
	if _dealer != rng.get_instance_id():
		_dealer = rng.get_instance_id()
		_left.clear()
	if not _left.has(pool) or (_left[pool] as Array).is_empty():
		_left[pool] = range(n)
	return (_left[pool] as Array).pop_at(rng.randi() % (_left[pool] as Array).size())


static func scratch(rng: RandomNumberGenerator) -> String:
	return SCRATCH[_deal(rng, "scratch", SCRATCH.size())]


static func shrine(rng: RandomNumberGenerator) -> String:
	return SHRINES[_deal(rng, "shrine", SHRINES.size())]


static func menhir(rng: RandomNumberGenerator) -> String:
	return MENHIRS[_deal(rng, "menhir", MENHIRS.size())]


static func grave(rng: RandomNumberGenerator) -> Array:
	return GRAVES[_deal(rng, "grave", GRAVES.size())]


static func sign(rng: RandomNumberGenerator, where: String) -> String:
	return String(SIGNS[_deal(rng, "sign", SIGNS.size())]) % where


static func warning(rng: RandomNumberGenerator) -> String:
	return WARNINGS[_deal(rng, "warning", WARNINGS.size())]


static func crumb(rng: RandomNumberGenerator, title: String) -> String:
	return String(CRUMBS[_deal(rng, "crumb", CRUMBS.size())]) % title.to_lower()
