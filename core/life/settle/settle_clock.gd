extends RefCounted
## THE SETTLEMENTS' HOURS (docs/world_aaa/settlements.md): who works, who gathers, who sleeps, read from the night clock
## (night_registry.gd `clock`, 0 .. 1 over one night; the Moon Course and the eclipse move it, so the routines follow).
##   0.00 .. 0.55  WORK    the market calls, the smith hammers, the sweeper sweeps (the children play till 0.48)
##   0.55 .. 0.72  GATHER  the settlement comes to its fire (Hearthward: to the Keg, in at the door); a third stay on till 0.90
##   0.72 .. 0.97  SLEEP   doors close, the lamp goes out (settle_hearths.gd), only the watch is up; the early risers
##                         (the porter, the water-bearer, the net-mender, the smith, the woodcutter) wake at 0.93
## Each person shifts their own hours by up to +-0.025 of the night (a hash of their id), so a street empties over a few
## minutes, not in one frame. A boss falling calls everyone awake out to the fire (`cheer`).
## (30 Nov, NPC-2) The rain is one rule for every settlement's people, the named ones included (village.gd reads `wet` too): at
## RAIN_IN of rain falling (night_registry.gd `rain`: the fronts, sleet and the land-wetting weathers) the work stops and the
## street goes in, to the inn or home, and the watch keeps its round; below RAIN_OUT they come out. The village (village.gd)
## reads its four phases (village_cast.gd PHASES) off this same clock, so the named cast, the folk, the crowd, the windows and
## the smoke keep one night.
## Static, no state of its own beyond the cheer; nothing allocates.

enum { WORK, GATHER, SLEEP }

const GATHER_FROM := 0.55
const SLEEP_FROM := 0.72
const SLEEP_TO := 0.97
const EARLY_TO := 0.93
const KIDS_IN := 0.48
const JITTER := 0.05

const RAIN_IN := 0.5
const RAIN_OUT := 0.3

## The watch and the night's own people: no sleep, no gathering, no going in from the rain (their roles keep their rounds).
const WATCH := ["watchman", "lamplighter", "shepherd", "priest", "drunk", "guard"]
## Those who are at the fire's music at the gather hour (they stay on their marks) and sleep late like the rest.
const MUSIC := ["fiddler", "dancer", "talk_a", "talk_b"]
## Those who rise before the grey.
const EARLY := ["porter", "waterbearer", "netmender", "smith", "woodcutter", "washer"]
## Those who stay where they are for the gather (their work is the evening).
const STAY := ["mourner", "kneeler", "kid", "romp"]

static var cheer_until := 0


static func cheer(secs: float) -> void:
	cheer_until = Time.get_ticks_msec() + int(secs * 1000.0)


static func cheering() -> bool:
	return Time.get_ticks_msec() < cheer_until


## The person's personal offset on the clock.
static func jitter(id: String) -> float:
	return (float(absi(hash(id)) % 1000) / 1000.0 - 0.5) * JITTER


## What this person does now: WORK, GATHER or SLEEP.
static func shift(id: String, role: String, c: float) -> int:
	if WATCH.has(role):
		return WORK
	var t := c + jitter(id)
	if role == "kid" or role == "romp":
		return SLEEP if (t >= KIDS_IN and t < SLEEP_TO) else WORK
	if cheering() and t < SLEEP_TO:
		return GATHER
	if t >= SLEEP_FROM and t < (EARLY_TO if EARLY.has(role) else SLEEP_TO):
		if absi(hash(id)) % 3 == 0 and t < 0.90 and not MUSIC.has(role) and not STAY.has(role):
			return GATHER                    # a third keep the fire company till late
		return SLEEP
	if t >= GATHER_FROM and t < SLEEP_FROM and not STAY.has(role) and not MUSIC.has(role):
		return GATHER
	return WORK


## Does this role come to the fire (or the inn) at the gather hour?
static func gathers(role: String) -> bool:
	return not (WATCH.has(role) or MUSIC.has(role) or STAY.has(role))


## Rain enough to send people in: `was` is whether they had already gone in for it (so they do not dither at the threshold).
static func wet(rain: float, was: bool) -> bool:
	return rain >= RAIN_IN or (was and rain > RAIN_OUT)


## A house's bedtime: its lamp opens at dusk and closes 0.74 .. 0.96, so it goes dark about when its people have gone in.
static func house_close(key: String) -> float:
	return 0.74 + 0.22 * float(absi(hash(key)) % 100) / 100.0


static func house_open(key: String) -> float:
	return 0.02 + 0.12 * float(absi(hash(key + "o")) % 100) / 100.0


static func lit(key: String, c: float) -> bool:
	return c >= house_open(key) and c < house_close(key)
