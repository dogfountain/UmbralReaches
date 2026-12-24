extends RefCounted
## The night's light sources, one shared table ("navigate the night by light"). Every landmark, settlement,
## window, fire and mystery that should be seen from far away is a row here; LightSignatures draws the far cards and
## the ground pools from it, FixturePool lends real lights to the nearest rows, LivingWindows and MysteryLights
## switch rows on and off. Parallel arrays (no node per source); a row is never removed, only switched off.
## Also the night clock (0 .. 1 over NIGHT_LEN seconds) every system reads.

enum Kind { FIRE, WINDOW, MYSTERY, TOWER, COLD }

const NIGHT_LEN := 1500.0                 ## s: one night, dusk to the grey before dawn, then it comes round again
const START_T := 0.1

static var enabled := true                ## Settings.night_life, mirrored once a second by NightLife
static var clock := START_T               ## 0 .. 1
static var moon_gain := 1.0               ## the moon's phase: its light scales by this (0.6 at a new moon, 1 at full; sky_life.gd)
static var fx := {"fogbound": 0.0, "windstorm": 0.0, "sleet": 0.0, "frost": 0.0}   ## 0..1 weights of the night's other weathers, eased as the front's own state is (weather_life.gd); the sound seat reads these
static var vis := 1.0                     ## how far the landmark cards carry (a fog takes the far land)
static var weather_dim := 1.0             ## the moon's light under fog and sleet
static var light_key := 1.0               ## x the moon's light: the weather's key (WxState.light.key_mul, eased by night_air.gd)
static var light_tint := Color.WHITE      ## x the moon's colour: the weather's key colour over the moon's own (a blood moon's crimson)
static var shaft_mul := 1.0               ## x the moon's fog energy: how strongly the beams read (mist up, blizzard down)
static var cloud_sky := 0.2             ## 0..1 the cover the sky's deck is drawn with (sky_life.gd)
static var cloud_land := -1.0           ## 0..1 the cover of the shadows it throws (sky_life.gd; read by night_air.gd); -1: the weather's own (Living Night off)
static var fire_mul := 1.0                ## x every fire's light (rain shrinks them, a gale or a fire sky feeds them)
static var lamp_flicker := 1.0            ## x the open fires' and lamps' flicker (a gale whips them, still air steadies them)
static var breathers: Array[Node3D] = [] ## the folk (set by the folk stage): the frost shows their breath. Dropped by SessionState.reset_night
                                          ## (14 Dec: code audit: it kept the last night's freed folk), not by clear(): NightLife's _ready may run after
                                          ## the folk stage's, and this is the stage's own list.
static var haze := 0.0                    ## 0..1 mist and rain in the air: far cards swell into halos (weather_life.gd)
static var rain := 0.0                    ## 0..1 rain falling: fires gutter and spit
static var gust := 0.0                    ## wind with its gusts: fires lean and flicker harder
static var indoor := 0.0                  ## 0..1 the camera is in a room (Interiors), eased: the outdoor night's mist, moths and pools fade out at the door
static var arena_dim := 1.0               ## a boss arena in use dims the moon to two thirds (arena_light.gd)
static var pulse := 0.0                   ## 0..1 a moment of light (a level, a boss phase) flaring every card; decays by itself
static var flash := 0.0                   ## 0..1 lightning: every landmark flares for the flash
static var gain_mul := 1.0                ## the whole landmark set's brightness: an eclipse raises it, the dark makes them shine
static var pos := PackedVector3Array()    ## where the light is (a metre or so above the ground)
static var ground := PackedFloat32Array() ## the ground's y under it (the pool)
static var kind := PackedInt32Array()
static var gain := PackedFloat32Array()   ## 0 .. 1.2 strength
static var phase := PackedFloat32Array()  ## flicker / pulse offset
static var real := PackedByteArray()      ## 1: a real light already stands there (a brazier): no pool, no lent light
static var on := PackedByteArray()
static var boost := PackedFloat32Array()  ## a transient surge (a fire catching): added to the row's brightness, decays
static var keys := {}                     ## key -> row
static var tinted := PackedColorArray()   ## per row: its kind's colour in its region's palette (alpha 0: not looked up yet; see row_colour)


static var _wx: Variant = null
static var _wx_ms := -100000


## The Weather node (core/life/wildlife/weather.gd), found by name once it exists: at most one search every twenty seconds
## (a find over the whole tree is not for every half second), shared by every system that reads the fronts.
static func weather(tree: SceneTree) -> Variant:
	if _wx != null and is_instance_valid(_wx):
		return _wx
	_wx = null
	var now := Time.get_ticks_msec()
	if now - _wx_ms < 20000:
		return null
	_wx_ms = now
	var root := tree.current_scene
	if root != null:
		_wx = root.find_child("Weather", true, false)
	return _wx


## The nearest lit fire (a row of kind FIRE that is on) within `reach` metres of `p`, or Vector3.INF (the owls watch the moths round it).
static func nearest_fire(p: Vector3, reach: float) -> Vector3:
	var best := reach * reach
	var at := Vector3.INF
	for i in pos.size():
		if on[i] == 0 or kind[i] != Kind.FIRE:
			continue
		var d2 := p.distance_squared_to(pos[i])
		if d2 < best:
			best = d2
			at = pos[i]
	return at


## The rows within reach of a point, from a coarse grid over the rows' positions (kept as rows are put; rebuilt only when a row moves):
## every row whose position lies within `r` of `p` is in the answer, with some a little farther (the caller still tests its own distance
## and on/kind); ascending, so a loop over it visits rows in the order a loop over all of them would. The scans that ask for the rows near
## one point (the lent lights, the moths, the banks, the sky's fires, the puddles) walked the whole registry, a few times a second each.
const GRID := 48.0
static var _cells := {}                   ## Vector2i -> PackedInt32Array of rows
static var _indexed := 0
static var _moved := false


static func rows_near(p: Vector3, r: float) -> PackedInt32Array:
	if _moved or _indexed > pos.size():
		_cells.clear()
		_indexed = 0
		_moved = false
	var n := pos.size()
	while _indexed < n:
		var q: Vector3 = pos[_indexed]
		var c := Vector2i(floori(q.x / GRID), floori(q.z / GRID))
		var a: PackedInt32Array = _cells.get(c, PackedInt32Array())
		a.append(_indexed)
		_cells[c] = a
		_indexed += 1
	var out := PackedInt32Array()
	var x0 := floori((p.x - r) / GRID)
	var x1 := floori((p.x + r) / GRID)
	var z0 := floori((p.z - r) / GRID)
	var z1 := floori((p.z + r) / GRID)
	for cx in range(x0, x1 + 1):
		for cz in range(z0, z1 + 1):
			var bucket: Variant = _cells.get(Vector2i(cx, cz))
			if bucket != null:
				out.append_array(bucket as PackedInt32Array)
	out.sort()
	return out


static func clear() -> void:
	_cells.clear()
	_indexed = 0
	pos.clear()
	ground.clear()
	kind.clear()
	gain.clear()
	phase.clear()
	real.clear()
	on.clear()
	boost.clear()
	keys.clear()
	tinted.clear()
	clock = START_T
	gain_mul = 1.0


static func size() -> int:
	return pos.size()


## Add or update a row by `key`. Returns its index.
static func put(key: String, p: Vector3, k: int, g: float, ground_y: float, has_real := false, lit := true) -> int:
	var i: int = keys.get(key, -1)
	if i < 0:
		i = pos.size()
		keys[key] = i
		pos.append(p)
		ground.append(ground_y)
		kind.append(k)
		gain.append(g)
		phase.append(float(absi(hash(key)) % 1000) * 0.0063)
		real.append(1 if has_real else 0)
		on.append(1 if lit else 0)
		boost.append(0.0)
		tinted.append(Color(0, 0, 0, 0))
	else:
		if pos[i] != p:
			_moved = true
		pos[i] = p
		ground[i] = ground_y
		kind[i] = k
		tinted[i] = Color(0, 0, 0, 0)
		gain[i] = g
		real[i] = 1 if has_real else 0
		on[i] = 1 if lit else 0
	return i


static func has(key: String) -> bool:
	return keys.has(key)


static func set_on(key: String, lit: bool) -> void:
	var i: int = keys.get(key, -1)
	if i >= 0:
		on[i] = 1 if lit else 0


static func is_on(key: String) -> bool:
	var i: int = keys.get(key, -1)
	return i >= 0 and on[i] == 1


## The colour a kind of source burns.
static func colour(k: int) -> Color:
	match k:
		Kind.FIRE:
			return Color(1.0, 0.56, 0.2)
		Kind.WINDOW:
			return Color(1.0, 0.74, 0.38)
		Kind.MYSTERY:
			return Color(0.42, 0.82, 1.0)
		Kind.TOWER:
			return Color(1.0, 0.9, 0.66)
	return Color(0.62, 0.78, 1.0)               # COLD: an unkindled fire, a pale beckoning glint


## 0 .. 1 brightness of a row at time `t` (seconds): a fire gutters, a window is steady, a mystery breathes.
static func shimmer(i: int, t: float) -> float:
	var ph: float = phase[i]
	match int(kind[i]):
		Kind.FIRE:
			var wind := 1.0 + 0.9 * gust
			return 0.86 - 0.08 * rain + (0.09 * sin(t * 7.3 + ph) + 0.05 * sin(t * 17.1 + ph * 2.0)) * wind
		Kind.MYSTERY:
			return 0.55 + 0.45 * (0.5 + 0.5 * sin(t * 0.9 + ph)) * (0.7 + 0.3 * sin(t * 0.23 + ph * 3.0))
		Kind.COLD:
			return 0.45 + 0.35 * (0.5 + 0.5 * sin(t * 1.3 + ph))
		Kind.TOWER:
			return 0.9 + 0.1 * sin(t * 0.5 + ph)
	return 0.94 + 0.06 * sin(t * 3.1 + ph)


## Each region's light colour by kind (Luke, 24 Nov: "extremely vibrant but still dark fantasy"; basis.md "Colour and meaning"): a row's
## kind keeps its job (a fire is the brightest warm thing) and takes its place's hue. Region id first, then biome; a kind a place does not
## name burns its plain colour(). The brightness table (LightPolicy, the gains) is untouched: only the hue moves.
const REGION_LIGHT := {
	"fen": {Kind.MYSTERY: Color(0.35, 1.0, 0.42), Kind.COLD: Color(0.3, 0.95, 0.62)},          # will-o'-wisp green
	"mere": {Kind.MYSTERY: Color(0.3, 0.95, 0.7), Kind.COLD: Color(0.3, 0.85, 0.8)},
	"reedmere": {Kind.MYSTERY: Color(0.35, 1.0, 0.5), Kind.COLD: Color(0.4, 0.95, 0.6)},
	"stillwater": {Kind.MYSTERY: Color(0.3, 0.9, 0.8), Kind.COLD: Color(0.35, 0.85, 0.9)},
	"barrows": {Kind.MYSTERY: Color(0.3, 0.5, 1.0), Kind.COLD: Color(0.35, 0.55, 1.0), Kind.FIRE: Color(1.0, 0.78, 0.3), Kind.WINDOW: Color(1.0, 0.8, 0.35)},   # grave blue, candle gold
	"kingsbarrows": {Kind.MYSTERY: Color(0.3, 0.5, 1.0), Kind.COLD: Color(0.35, 0.55, 1.0), Kind.FIRE: Color(1.0, 0.78, 0.3)},
	"necropolis": {Kind.MYSTERY: Color(0.32, 0.52, 1.0), Kind.COLD: Color(0.35, 0.55, 1.0), Kind.FIRE: Color(1.0, 0.78, 0.3), Kind.WINDOW: Color(1.0, 0.8, 0.35)},
	"ossuary": {Kind.MYSTERY: Color(0.3, 0.5, 1.0), Kind.COLD: Color(0.4, 0.55, 1.0), Kind.FIRE: Color(1.0, 0.8, 0.32), Kind.WINDOW: Color(1.0, 0.82, 0.38)},
	"nave": {Kind.MYSTERY: Color(0.3, 0.95, 0.85), Kind.COLD: Color(0.35, 0.8, 0.95)},
	"thornwood": {Kind.MYSTERY: Color(0.66, 0.38, 1.0), Kind.COLD: Color(0.55, 0.4, 1.0)},                                          # amethyst
	"henge": {Kind.MYSTERY: Color(0.9, 0.3, 0.25), Kind.COLD: Color(0.85, 0.3, 0.4), Kind.FIRE: Color(1.0, 0.36, 0.12)},                # ember red
	"glade": {Kind.MYSTERY: Color(0.3, 0.95, 0.88), Kind.COLD: Color(0.35, 0.9, 0.85)},
	"orchard": {Kind.MYSTERY: Color(0.95, 0.55, 0.85), Kind.COLD: Color(0.85, 0.6, 0.95)},
	"downs": {Kind.MYSTERY: Color(0.78, 0.88, 1.0), Kind.COLD: Color(0.72, 0.84, 1.0)},                                             # cold silver at the stones
	"cairns": {Kind.MYSTERY: Color(0.78, 0.88, 1.0), Kind.COLD: Color(0.72, 0.84, 1.0)},
	"plinth": {Kind.MYSTERY: Color(0.78, 0.88, 1.0), Kind.COLD: Color(0.72, 0.84, 1.0)},
	"moor": {Kind.MYSTERY: Color(1.0, 0.78, 0.25), Kind.COLD: Color(0.85, 0.7, 1.0)},
	"foundry": {Kind.FIRE: Color(1.0, 0.48, 0.07), Kind.WINDOW: Color(1.0, 0.58, 0.12), Kind.MYSTERY: Color(1.0, 0.8, 0.14), Kind.COLD: Color(1.0, 0.45, 0.2)},   # sulphur-orange
	"rift": {Kind.FIRE: Color(1.0, 0.44, 0.06), Kind.MYSTERY: Color(1.0, 0.78, 0.12), Kind.COLD: Color(1.0, 0.42, 0.18)},
}
const BIOME_LIGHT := {
	"fen": {Kind.MYSTERY: Color(0.35, 1.0, 0.45), Kind.COLD: Color(0.3, 0.92, 0.65)},
	"ash": {Kind.FIRE: Color(1.0, 0.46, 0.08), Kind.MYSTERY: Color(1.0, 0.78, 0.14), Kind.COLD: Color(1.0, 0.45, 0.2)},
	"oldforest": {Kind.MYSTERY: Color(0.62, 0.4, 1.0), Kind.COLD: Color(0.5, 0.45, 1.0)},
	"ruin": {Kind.MYSTERY: Color(0.35, 0.55, 1.0), Kind.COLD: Color(0.4, 0.6, 1.0)},
	"glade": {Kind.MYSTERY: Color(0.3, 0.95, 0.88)},
	"crag": {Kind.MYSTERY: Color(0.6, 0.8, 1.0), Kind.COLD: Color(0.65, 0.82, 1.0)},
}


static func _region_colour(p: Vector3, k: int) -> Color:
	var r := RealmLayout.region_at(p.x, p.z)
	if not r.is_empty():
		var row: Dictionary = REGION_LIGHT.get(String(r.get("id", "")), {})
		if row.has(k):
			return row[k]
		var b: Dictionary = BIOME_LIGHT.get(String(r.get("biome", "")), {})
		if b.has(k):
			return b[k]
	return colour(k)


## Row `i`'s light colour: its kind's colour in its region's palette, looked up once per row (not per frame).
static func row_colour(i: int) -> Color:
	var c: Color = tinted[i]
	if c.a <= 0.0:
		c = _region_colour(pos[i], int(kind[i]))
		c.a = 1.0
		tinted[i] = c
	return c
