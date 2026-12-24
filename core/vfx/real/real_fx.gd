class_name RealFx
extends RefCounted
## THE REAL-FX KIT: the shared building blocks every skill's effect is made from (Luke, 9 Dec: "take inspiration from poe and
## how detailed they are, not like these fake particles"; docs/skills_aaa/basis.md has the research, docs/skills_aaa/kit.md the
## recipes). A skill is built the way Path of Exile builds one: PAINTED, TEXTURED SHAPES first (a ring, a dome, a pillar, a card,
## a strip: grey paint coloured by the element, scrolling, bent by noise and ERODED in and out), a mark left on the ground, a
## real light, simulated smoke, solid debris; and only then a FEW particles. It is timed with RealCurves (anticipation, a 1-3
## frame flash, impact, tail).
##
## Every call here is static, takes a world position first and the ELEMENT second (a RealPalette id such as &"ember", a palette
## Dictionary, or an HDR Color for a custom tint), and returns at once: the effect is a play on a POOLED node (RealHost). Nothing
## is allocated, compiled or instanced per cast, and the cost per frame is flat (a play steals the oldest slot when the pool is
## full). The pools are made by warm() behind the loading cover.
##
## LAYERS (position, element, then options; every `o` key is optional):
##   core(at, el, size, life, shape, peak, star)  an HDR over-bright point that blooms (shape: RealCurves.FLASH / PULSE / ...)
##   flash(at, el, size, frames)                  the 1-3 frame white-hot flash of an impact (a core, FLASH shape)
##   smoke(at, el, o)       lit, soft smoke (not additive): o.size Vector2, count 0..1, life, up Vector3, cone, speed Vector2,
##                          radius, lift, hot 0..1 (the puff glows from inside and burns out: a fireball), tint, grow, ground
##   dust(at, normal, el, radius, k, o)           a skirt of dust kicked outward from the ground
##   sparks(at, dir, el, o) streaks with gravity and a bounce: o.count 0..1, speed Vector2, cone, life, size Vector2, gravity,
##                          streak (s), energy, ground (world y of the floor), bounce, pull, ring
##   embers(at, el, o)      slow, flickering, rising: o.count, life, speed, cone, lift, ring, radius, energy
##   debris(at, normal, el, o)  chips on arcs that bounce: o.count, speed, life, size, ground
##   haze(at, el, radius, life, strength)         heat haze (refracts the screen, drifts up)
##   shock(at, normal, el, radius, life, strength) a refraction ring running out over a plane (Vector3.ZERO normal: face the camera)
##   light(at, el, energy, range, life, shape, o) a pooled OmniLight3D with an envelope: o.flicker, pri, negative, hue, follow, renew (asked for
##                          again on the node it follows before it is out, the same light burns on: a fire kept by a tick)
##   decal(at, normal, kind, radius, life, el, glow, o)   a painted mark (RealDecals.SETS: scorch, crack, frost, lichtenberg,
##                          sigil_lantern, sigil_umbral) with a normal map; its glow cools, then it fades. o.cool 0 holds the glow
##                          (a sigil), o.spin turns it, o.hue tints it, o.follow a node it rides and fades with when that
##                          leaves the tree, o.hold it waits at full strength while that node stands.
##   TEXTURED SHAPES (each returns a handle for layer_stop; `look` is a LOOKS id: &"fire", &"wisp", &"arc",
##   &"streak" scroll along the shape; &"star", &"crescent", &"tear", &"splat" are painted once; &"bolt" is lightning):
##   ring(at, normal, el, look, r0, r1, life, o)  a band lying on a plane, its outer edge running from r0 to r1 metres
##   dome(at, el, look, r0, r1, life, o)          a half sphere standing on `at`
##   pillar(at, el, look, r0, r1, h, life, o)     a tube or a cone: radius at its foot and at its top, height
##   surf(at, el, look, o)                        any surface of revolution: o.r0, r1, h, arc, bulge, twist, fresnel
##   card(at, el, look, size, life, o)            a quad facing the lens (o.stand 2: in the plane of o.normal / o.basis)
##   strip(a, b, el, look, width, life, o)        a band from a to b, turned to the lens: a beam, a trail, a slash
##   bolt(a, b, el, o)                            a stroke of lightning from a to b that re-strikes as it burns out
##     common o: size, to (it grows from one to the other), grow, tile, scroll, distort, erode Vector2 (threshold at birth, at
##     death), edge, depth, body (a floor under a flowing pattern: 0 rags, 0.3 a whole sheet), fade Vector3 (eaten ends: v0,
##     v1, u), taper, c_edge / c_mid / c_in, solid, energy, tin, tout
##     (shares of its life it appears and dissolves over), flash, hold (stays until layer_stop or until what it follows leaves the tree),
##     follow (a Node3D it rides, keeping the offset it was played at; it dissolves when that node leaves the tree), rot,
##     spin, normal, dir, basis, soft (depth fade in metres; 0 on the ground)
##   charge(at, el, c, over) / charge_end()       the held-charge rig on the staff head (call every rendered frame)
##   stream(follower, el, o) / stream_stop(slot)  a continuous trail that rides a moving node
##   later(delay, callable)                       a delayed call on the host clock (no SceneTreeTimer per cast)
##   ground(at)  kick(at, amount, range)          the floor under a point; the camera weight, falling off with distance
##   slope(at, r)                                 the lie of the ground under a shape `r` m in radius. A ring, a decal or a shock on a floor is laid on
##                          it by the kit itself (a level ring of 6 m was half under a 5 degree hill); a wall that stands on the ground asks for it
## Skills: core/vfx/real/skills/bolt_fx.gd, lance_fx.gd and nova_fx.gd are the three reference builds.

const AirPush := preload("res://core/weather/air_push.gd")

static var _host_id := 0
static var _slopes: Array = []            ## the last few slopes read: [place, radius, normal, msec]


## The host under the scene (made on first use). Null outside a scene.
static func host() -> RealHost:
	var h := Vfx.host()
	if h == null or not h.is_inside_tree():
		return null
	if _host_id != 0:
		var o := instance_from_id(_host_id) as RealHost
		if o != null and is_instance_valid(o) and o.get_parent() == h:
			return o
		_host_id = 0
	var n := RealHost.new()
	h.add_child(n)
	_host_id = n.get_instance_id()
	n.build()
	return n


## Forget the host and the generated textures (the night is torn down: SpellFx.release). Rebuilt on next use.
static func release() -> void:
	_host_id = 0
	_slopes.clear()
	OrbFx.release()                       # (its orb ids were never forgotten)


## Build every pool and draw every kit shader once, behind the loading cover (ui/loading_screen.gd _show_combat): the particle
## process and draw materials of all six kinds, the core, haze and shock quads, both light states, the three decal kinds. Call
## it with the warm camera's ground point and a metre of room to the right. Short lives: nothing lingers into the night.
static func warm(at: Vector3, right: Vector3) -> void:
	var h := host()
	if h == null:
		return
	for i in RealPalette.DATA.keys().size():
		var el: StringName = RealPalette.DATA.keys()[i]
		var p := at + right * (float(i) - 2.0) * 0.8
		smoke(p, el, {"life": 0.5, "count": 0.3, "hot": 1.0})
		dust(p, Vector3.UP, el, 1.0, 0.5, {"life": 0.5})
		sparks(p + Vector3.UP * 0.3, Vector3.UP, el, {"life": 0.4, "count": 0.3})
		embers(p, el, {"life": 0.5, "count": 0.3})
		debris(p, Vector3.UP, el, {"life": 0.5, "count": 0.3, "mesh": &"shard" if i % 2 == 1 else &"chunk"})
		core(p + Vector3.UP * 0.8, el, 0.6, 0.3)
		haze(p + Vector3.UP * 0.8, el, 0.6, 0.3, 0.02)
	shock(at + Vector3.UP * 0.1, Vector3.UP, &"ember", 1.2, 0.3, 0.03)
	light(at + Vector3.UP, &"ember", 0.5, 3.0, 0.3, RealCurves.PULSE)
	light(at + Vector3.UP, &"umbral", 0.5, 3.0, 0.3, RealCurves.PULSE, {"negative": true})
	for kind: StringName in RealDecals.SETS:
		decal(at, Vector3.UP, kind, 0.8, 0.5, &"ember")
	ring(at, Vector3.UP, &"ember", &"fire", 0.3, 1.0, 0.4)
	card(at + Vector3.UP, &"umbral", &"splat", 0.6, 0.4)
	bolt(at + Vector3.UP * 2.0, at, &"storm", {"life": 0.3})
	var s := h.play(RealHost.Kind.STREAM, at + Vector3.UP * 0.5, 0.4, 1.0, {}, _spark_draw(RealPalette.of(&"ember"), {}))
	h.stop_stream(s)
	charge(at + Vector3.UP * 1.2, &"ember", 1.0, 1.0)


# --- helpers --------------------------------------------------------------------------------------------------------------

## An element argument as a palette: an id, a palette Dictionary, or an HDR Color.
static func pal(element: Variant) -> Dictionary:
	if element is Dictionary:
		return element
	if element is Color:
		return RealPalette.custom(element)
	return RealPalette.of(StringName(element))


static func _v3(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


static func _pick(o: Dictionary, keys: Array) -> Dictionary:
	var r := {}
	for k: String in keys:
		if o.has(k):
			r[k] = o[k]
	return r


## The world height of the floor within a few metres under `at` (the bounce plane for sparks and chips); `fallback` when none.
static func ground(at: Vector3, fallback := -10000.0) -> float:
	var h := host()
	if h == null:
		return fallback
	var space := Phys.space(h)         # (the host is a plain Node: its viewport's world; null outside the physics window, as the Jolt server refuses the state in a rendered frame: the fallback)
	if space == null:
		return fallback
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at + Vector3.DOWN * 3.0, Layers.WORLD))
	if hit.is_empty():
		return fallback
	return float((hit.position as Vector3).y) + 0.02


const SLOPE_KEEP := 12000                 ## msec a slope is remembered (a ward or a well lays its rings on the one its cast read)
const SLOPE_MAX := 0.75                   ## rise over run past which it is a wall or a ledge, not the ground's lie

## The normal of the ground under a shape `r` m in radius at `at`: the plane through the floor there and at four points out on the shape.
## Rays, so it is read in the physics window (a cast, a delayed layer); off it, what the cast read for that place, else `known`.
static func slope(at: Vector3, r: float, known := Vector3.UP) -> Vector3:
	var now := Time.get_ticks_msec()
	var near := known
	for i in range(_slopes.size() - 1, -1, -1):
		var s: Array = _slopes[i]
		if now - int(s[3]) > SLOPE_KEEP:
			_slopes.remove_at(i)
		elif (s[0] as Vector3).distance_squared_to(at) < 0.5:
			if float(s[1]) > r * 0.6 and float(s[1]) < r * 2.0:
				s[3] = now                          # (a standing ward asks for its own all its life, off the tick: it is kept while it is used)
				_slopes.append(_slopes.pop_at(i))
				return s[2]
			near = s[2]
	var h := host()
	var space := Phys.try_space(h) if h != null else null
	if space == null:
		return near
	var mid: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at + Vector3.DOWN * 3.0, Layers.WORLD))
	var n := known
	if not mid.is_empty():
		var y := float((mid.position as Vector3).y)
		var d := clampf(r * 0.75, 0.35, 8.0)
		var up: Vector3 = mid.normal if float((mid.normal as Vector3).y) > 0.8 else Vector3.UP
		n = Vector3(-_grade(space, at, y, up, Vector3.RIGHT, d), 1.0, -_grade(space, at, y, up, Vector3.BACK, d)).normalized()
	_slopes.append([at, r, n, now])
	if _slopes.size() > 12:
		_slopes.pop_front()
	return n


## The normal a shape of radius `r` is laid on: a floor's is read across the whole shape (the hit's own is one triangle's), a wall's is kept.
static func _lie(at: Vector3, normal: Vector3, r: float) -> Vector3:
	return slope(at, r, normal) if normal == Vector3.UP or (normal.y > 0.6 and r > 0.8) else normal


## The ground's rise over run along `dir`, from the points `d` m out on either side of `at` (its floor at `y`, tilted as `up`). A point counts only
## where it stands as high as the floor's tilt here and its tilt there lead to: a dais, a wall's top or a pit out there is not this ground's lie
## (a block a metre high would tip a ring on a flat floor). Where neither does, the floor's own tilt.
static func _grade(space: PhysicsDirectSpaceState3D, at: Vector3, y: float, up: Vector3, dir: Vector3, d: float) -> float:
	var here := -up.dot(dir) / up.y
	var sum := 0.0
	var got := 0
	for s: float in [-1.0, 1.0]:
		var p := Vector3(at.x, y, at.z) + dir * (d * s)
		var reach := Vector3.UP * (0.6 + d * SLOPE_MAX)
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(p + reach, p - reach, Layers.WORLD))
		if hit.is_empty():
			continue
		var rise := float((hit.position as Vector3).y) - y
		var hn: Vector3 = hit.normal
		if hn.y > 0.5 and absf(rise - d * s * 0.5 * (here - hn.dot(dir) / hn.y)) < 0.08 + 0.06 * d:
			sum += rise / (d * s)
			got += 1
	return sum / float(got) if got > 0 else here


## The camera weight of an effect, falling off with the player's distance (CastFx.kick_near).
static func kick(at: Vector3, amount: float, rng := 12.0) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var p := tree.get_first_node_in_group(Groups.PLAYER) as Player
	if p == null:
		return
	var d := p.global_position.distance_to(at)
	if d < rng:
		p.kick(amount * (1.0 - d / rng))


static func later(delay: float, call: Callable) -> void:
	var h := host()
	if h != null:
		h.later(delay, call)


# --- layers ---------------------------------------------------------------------------------------------------------------

## An HDR core: a tiny over-bright point that blooms through the locked glow. `star` 0..1 adds the anamorphic streak.
static func core(at: Vector3, element: Variant, size: float, life: float, shape := RealCurves.PULSE, peak := 2.2, star := 0.0, follow: Node3D = null) -> void:
	var h := host()
	if h == null:
		return
	var p := pal(element)
	h.play_core(at, p["hot"], p["core"], size, life, shape, peak, star, follow)


## The 1-3 frame white-hot flash on the frame something lands (life = frames / 60).
static func flash(at: Vector3, element: Variant, size: float, frames := 3, star := 0.5) -> void:
	core(at, element, size, float(frames) / 60.0, RealCurves.FLASH, 3.4, star)


static func smoke(at: Vector3, element: Variant, o := {}) -> void:
	var h := host()
	if h == null:
		return
	var p := pal(element)
	var proc := _pick(o, ["cone", "speed", "radius", "lift", "drag", "swirl", "size", "grow", "gravity", "ring", "ring_out", "flat_k", "pull", "life_var"])
	proc["aim"] = o.get("up", Vector3.UP)
	proc["ground_y"] = float(o.get("ground", -10000.0))
	var draw := {"tint": o.get("tint", p["smoke"]), "inner": _v3(p["inner"]), "inner_k": float(o.get("hot", 0.0)),
		"inner_decay": float(o.get("decay", 1.8)), "soft": float(o.get("soft", 0.7)), "erode": float(o.get("erode", 1.0))}
	h.play(RealHost.Kind.SMOKE, at, float(o.get("life", 2.4)), float(o.get("count", 1.0)), proc, draw)


static func dust(at: Vector3, normal: Vector3, element: Variant, radius: float, k := 1.0, o := {}) -> void:
	var h := host()
	if h == null:
		return
	var p := pal(element)
	var proc := _pick(o, ["size", "grow", "lift", "drag", "speed"])
	proc["aim"] = normal
	if not proc.has("size"):
		proc["size"] = Vector2(0.6, 1.1) * clampf(radius * 0.3, 0.7, 2.0)
	proc["ring"] = radius * 0.12
	proc["ring_out"] = radius * 1.9
	proc["ground_y"] = float(o.get("ground", -10000.0))
	var draw := {"tint": o.get("tint", p["dust"]), "inner": Vector3.ZERO, "inner_k": 0.0, "soft": 0.5, "erode": 0.9}
	h.play(RealHost.Kind.DUST, at + normal * 0.08, float(o.get("life", 1.4)), clampf(k, 0.05, 1.0), proc, draw)


static func _spark_draw(p: Dictionary, o: Dictionary) -> Dictionary:
	return {"hot": _v3(p["spark"]), "cool": _v3(p["spark_cool"]), "white": _v3(p["core"]) * 0.85,
		"energy": float(o.get("energy", 1.7)), "streak": float(o.get("streak", 0.035)), "flicker": float(o.get("flicker", 0.0))}


static func sparks(at: Vector3, dir: Vector3, element: Variant, o := {}) -> void:
	var h := host()
	if h == null:
		return
	var p := pal(element)
	var proc := _pick(o, ["cone", "speed", "size", "gravity", "drag", "bounce", "friction", "pull", "ring", "ring_out", "radius", "life_var"])
	proc["aim"] = dir
	proc["ground_y"] = float(o.get("ground", -10000.0))
	# (x 0.22: sparks are an accent on a shape, a few streaks, never the effect; the recipes' counts are from before the shapes.
	# It was 0.35 while a burst was born smeared off its mark: all on the mark, the same count was a dandelion)
	h.play(RealHost.Kind.SPARK, at, float(o.get("life", 0.9)), float(o.get("count", 1.0)) * 0.22, proc, _spark_draw(p, o))


static func embers(at: Vector3, element: Variant, o := {}) -> void:
	var h := host()
	if h == null:
		return
	var p := pal(element)
	var proc := _pick(o, ["cone", "speed", "size", "lift", "drag", "swirl", "ring", "ring_out", "radius", "gravity", "pull", "life_var"])
	proc["aim"] = o.get("up", Vector3.UP)
	var draw := {"hot": _v3(p["ember"]), "cool": _v3(p["spark_cool"]) * 0.6, "white": _v3(p["core"]) * 0.3,
		"energy": float(o.get("energy", 1.5)), "streak": 0.012, "flicker": 1.0}
	h.play(RealHost.Kind.EMBER, at, float(o.get("life", 2.4)), float(o.get("count", 1.0)), proc, draw)


static func debris(at: Vector3, normal: Vector3, element: Variant, o := {}) -> void:
	var h := host()
	if h == null:
		return
	var p := pal(element)
	var proc := _pick(o, ["cone", "speed", "size", "gravity", "bounce", "spin"])
	proc["aim"] = normal
	proc["ground_y"] = float(o.get("ground", -10000.0))
	# a sliver's facets are large and flat: at a stone's heat each one read as a glowing flat triangle, so it is dark glass with a sheen
	var heat: Color = p["debris_glow"] * (0.3 if o.get("mesh", &"chunk") == &"shard" else 1.0)
	var draw := {"tint": o.get("tint", p["debris"]), "glow": _v3(o.get("glow", heat)), "glow_decay": float(o.get("glow_decay", 3.0)),
		"rough": float(o.get("rough", 0.85)), "metal": float(o.get("metal", 0.0))}
	var s := h.play(RealHost.Kind.DEBRIS, at, float(o.get("life", 1.3)), float(o.get("count", 1.0)), proc, draw)
	s.node.draw_pass_1 = RealHost.MESHES[o.get("mesh", &"chunk")]          # a stone, or &"shard": a sliver of ice or crystal


static func haze(at: Vector3, element: Variant, radius: float, life: float, strength := 0.03, follow: Node3D = null) -> void:
	var h := host()
	if h == null:
		return
	h.play_haze(at, pal(element)["haze"], radius, life, strength, follow)


static func shock(at: Vector3, normal: Vector3, element: Variant, radius: float, life: float, strength := 0.05) -> void:
	var h := host()
	if h == null:
		return
	var p := pal(element)
	h.play_shock(at, _lie(at, normal, radius), radius, life, strength, p["hot"] * 0.5)
	AirPush.blast(at, radius, clampf(0.45 + 0.12 * radius, 0.5, 1.2))       # the rain, the snow and the embers part round it


static func light(at: Vector3, element: Variant, energy: float, rng: float, life: float, shape := RealCurves.PULSE, o := {}) -> void:
	var h := host()
	if h == null:
		return
	var p := pal(element)
	var hue: Color = o.get("hue", p["light"])
	var neg := bool(o.get("negative", false))
	h.play_light(at, hue, energy, rng, life, shape, float(o.get("flicker", 0.0)), int(o.get("pri", 2)), neg, o.get("follow"), bool(o.get("renew", false)))


static func decal(at: Vector3, normal: Vector3, kind: StringName, radius: float, life: float, element: Variant, glow := 1.0, o := {}) -> RealHost.DecalAnim:
	var h := host()
	if h == null:
		return null
	var g: Color = pal(element)["decal_glow"]
	var peak := maxf(g.r, maxf(g.g, maxf(g.b, 0.001)))
	var hue: Color = o.get("hue", Color(g.r / peak, g.g / peak, g.b / peak))
	return h.play_decal(at, _lie(at, normal, radius), kind, radius, life, hue, peak * glow, float(o.get("cool", 9.0)), float(o.get("spin", 0.0)), o.get("follow"),
		bool(o.get("hold", false)))


# --- textured shapes -----------------------------------------------------------------------------------------------------

## What a shape wears (RealDecals.FLOW / SHAPE / BOLT): the paint, how it tiles and runs, how it is bent and eaten.
const LOOKS := {
	&"fire": {"src": 0, "chan": 0, "tile": Vector2(2.0, 1.0), "scroll": Vector2(0.0, -0.9), "distort": 0.06, "erode": Vector2(0.1, 0.55), "depth": 0.35},
	&"wisp": {"src": 0, "chan": 1, "tile": Vector2(2.0, 1.0), "scroll": Vector2(0.04, -0.5), "distort": 0.08, "erode": Vector2(0.12, 0.6)},
	&"arc": {"src": 0, "chan": 2, "tile": Vector2(2.0, 1.0), "scroll": Vector2(0.0, -1.5), "distort": 0.04, "erode": Vector2(0.14, 0.6)},
	&"streak": {"src": 0, "chan": 3, "tile": Vector2(3.0, 1.0), "scroll": Vector2(0.0, -2.0), "distort": 0.02, "erode": Vector2(0.1, 0.6), "depth": 0.4},
	&"star": {"src": 1, "chan": 0, "distort": 0.012, "erode": Vector2(0.04, 0.5), "fade": Vector3.ZERO, "depth": 0.5},
	&"crescent": {"src": 1, "chan": 1, "distort": 0.012, "erode": Vector2(0.06, 0.55), "fade": Vector3.ZERO, "depth": 0.4},
	&"tear": {"src": 1, "chan": 2, "distort": 0.02, "erode": Vector2(0.08, 0.6), "fade": Vector3.ZERO, "depth": 0.4},
	&"splat": {"src": 1, "chan": 3, "distort": 0.02, "erode": Vector2(0.08, 0.7), "fade": Vector3.ZERO, "depth": 0.4},
	&"bolt": {"src": 2, "distort": 0.0, "erode": Vector2(0.05, 0.5), "fade": Vector3(0.02, 0.02, 0.0), "depth": 0.8, "tin": 0.0, "tout": 0.5},
}


## `base` is the shape's own defaults; the look fills what it leaves open, the play's `o` overrides both.
static func _layer(card: bool, at: Vector3, element: Variant, look: StringName, o: Dictionary, base: Dictionary) -> int:
	var h := host()
	if h == null:
		return 0
	base.merge(LOOKS[look])
	base.merge(o, true)
	return h.play_layer(card, at, pal(element), base)


static func surf(at: Vector3, element: Variant, look: StringName, o := {}) -> int:
	return _layer(false, at, element, look, o, {})


static func ring(at: Vector3, normal: Vector3, element: Variant, look: StringName, r0: float, r1: float, life: float, o := {}) -> int:
	normal = _lie(at, normal, maxf(r0, r1))
	return _layer(false, at + normal * 0.07, element, look, o, {"normal": normal, "r0": 1.0 - float(o.get("width", 0.45)), "r1": 1.0, "size": r0, "to": r1,
		"life": life, "soft": 0.0})


static func dome(at: Vector3, element: Variant, look: StringName, r0: float, r1: float, life: float, o := {}) -> int:
	return _layer(false, at, element, look, o, {"r0": 1.0, "r1": 0.03, "h": 1.0, "bulge": 1.0, "size": r0, "to": r1, "life": life, "fresnel": -0.6,
		"tile": Vector2(3.0, 1.0), "fade": Vector3(0.05, 0.3, 0.0)})


static func pillar(at: Vector3, element: Variant, look: StringName, r0: float, r1: float, h: float, life: float, o := {}) -> int:
	return _layer(false, at, element, look, o, {"r0": r0, "r1": r1, "h": h, "life": life, "fresnel": 0.6})


static func card(at: Vector3, element: Variant, look: StringName, size: float, life: float, o := {}) -> int:
	return _layer(true, at, element, look, o, {"size": size, "life": life, "roll": randf() * TAU})


static func strip(a: Vector3, b: Vector3, element: Variant, look: StringName, width: float, life: float, o := {}) -> int:
	return _layer(true, a, element, look, o, {"stand": 1.0, "axis": b - a, "size": Vector3(width, 1.0, 1.0), "life": life,
		"tile": Vector2(1.0, maxf(a.distance_to(b) / (width * 4.0), 0.1))})


## Lightning from `a` to `b`: a painted stroke, white inside its glow, that re-strikes (another stroke every `strobe` seconds)
## while it burns out. o.width (m), life, glow 0..1.
static func bolt(a: Vector3, b: Vector3, element: Variant, o := {}) -> int:
	var w := float(o.get("width", 0.7))
	return _layer(true, a, element, &"bolt", o, {"stand": 1.0, "axis": b - a, "size": Vector3(w, 1.0, 1.0), "life": 0.24, "strobe": 0.05, "flash": 1.0,
		"tile": Vector2(1.0, maxf(a.distance_to(b) / (w * 8.0), 0.04))})


static func layer_stop(handle: int) -> void:
	var h := host()
	if h != null:
		h.stop_layer(handle)


# --- the held charge and the trails ---------------------------------------------------------------------------------------

## The held-charge rig on the staff head, every rendered frame while a spell gathers: `c` 0..1 the charge, `over` 0..1 the
## overcharge (the throw is about to fire itself). A core that swells and goes white-hot, a growing heat haze, and sparks drawn
## in from the air round it (the anticipation). Light is the caller's (the player's own lantern-class charge light).
static func charge(at: Vector3, element: Variant, c: float, over := 0.0, delta := 0.0166) -> void:
	var h := host()
	if h == null:
		return
	var p := pal(element)
	var t := Time.get_ticks_msec() * 0.001
	var fl := RealCurves.flicker(t, 0.0, 0.22 + 0.2 * over)
	var size := lerpf(0.1, 0.34, RealCurves.ease_out(c, 1.6)) * (1.0 + 0.25 * over)
	var k := (0.5 + 1.9 * RealCurves.ease_in(c, 1.5) + 1.5 * over) * fl
	h.charge(at, p["hot"], p["core"], size, k, 0.5 + 0.5 * c, 0.4 + 0.6 * c)
	if h.charge_tick(delta, lerpf(0.16, 0.05, c) - 0.02 * over):
		var r := lerpf(0.55, 1.0, c)
		sparks(at, Vector3.UP, element, {"count": 0.2 + 0.3 * c, "life": 0.28, "cone": PI, "speed": Vector2(0.2, 0.8), "gravity": Vector3.ZERO,
			"ring": 0.0, "radius": r * 0.5, "pull": 10.0 + 14.0 * c, "drag": 0.4, "size": Vector2(0.018, 0.035), "streak": 0.05, "energy": 1.2 + c})


static func charge_end() -> void:
	var h := host()
	if h != null:
		h.charge_end()


## A continuous trail riding `follower` until stream_stop (it also stops itself when the follower leaves the tree): embers shed
## from a bolt. o: life, size Vector2, speed Vector2, energy, lift. Null when the streams are all in use (the look degrades, the
## shot does not).
static func stream(follower: Node3D, element: Variant, o := {}) -> RealHost.Slot:
	var h := host()
	if h == null:
		return null
	var p := pal(element)
	var proc := _pick(o, ["cone", "speed", "size", "lift", "drag", "gravity", "swirl"])
	var draw := _spark_draw(p, {"energy": float(o.get("energy", 1.4)), "streak": float(o.get("streak", 0.02)), "flicker": float(o.get("flicker", 0.5))})
	return h.start_stream(follower, proc, draw, float(o.get("life", 0.5)))


## Tie a textured shape to a stream: it is let go (it dissolves) when the stream stops. With no stream it is let go now.
static func stream_layer(slot: RealHost.Slot, handle: int) -> void:
	if slot != null:
		slot.layers.append(handle)
	else:
		layer_stop(handle)


static func stream_stop(slot: RealHost.Slot) -> void:
	var h := host()
	if h != null and slot != null:
		h.stop_stream(slot)


# --- the skill scripts' old Vfx / CastFx / SpellFx calls, redrawn on shapes ------------------------------------------------
# (the same arguments, so a call site changed only its class; the old calls stay as they were for everything that is not a skill)

## Was Vfx.burst (a spray of additive dots): a starburst the size the spray reached and a few short streaks. A dark
## (non-additive) spray is dust.
static func burst(at: Vector3, color: Color, o := {}) -> void:
	var sp: Vector2 = o.get("speed", Vector2(1.0, 3.0))
	var life := minf(float(o.get("life", 0.4)), 0.35)
	var reach := clampf(sp.y * 0.16 + float(o.get("radius", 0.0)), 0.35, 2.4)
	if not bool(o.get("additive", true)):
		dust(at, Vector3.UP, &"grave", reach, 0.3, {"life": 0.9})
		return
	card(at, color, &"star", reach * 0.6, life, {"to": reach * 1.7, "erode": Vector2(0.02, 0.5), "tin": 0.0, "tout": 0.7})
	sparks(at, o.get("dir", Vector3.UP), color, {"count": 0.25, "cone": deg_to_rad(float(o.get("spread", 180.0))), "speed": sp, "life": life,
		"gravity": Vector3(0.0, float(o.get("gravity", -4.0)), 0.0)})


## Was Vfx.ring / SpellFx.disc / CastFx.surface_ring (a flat ring wave): a band of flowing light run out over the surface to
## `radius` (`inward`: drawn in from it).
static func wave(at: Vector3, radius: float, color: Variant, time := 0.45, up := Vector3.UP, inward := false) -> void:
	ring(at, up, color, &"wisp", radius if inward else radius * 0.2, radius * 0.2 if inward else radius, time, {"body": 0.14, "width": 0.5,
		"tile": Vector2(maxf(3.0, radius * 1.4), 0.6), "scroll": Vector2(0.0, 1.6 if inward else -1.4), "tin": 0.2 if inward else 0.0, "tout": 0.55,
		"distort": 0.08, "edge": 0.2, "depth": 0.6})


## Was Vfx.arc (a jagged ribbon): a strand of crackling light strung between two points.
static func strand(from: Vector3, to: Vector3, color: Color, time := 0.22) -> void:
	var l := from.distance_to(to)
	strip(from, to, color, &"arc", clampf(l * 0.1, 0.3, 0.7), time, {"tile": Vector2(1.0, maxf(1.0, l * 0.3)), "scroll": Vector2(0.0, -3.0),
		"fade": Vector3(0.06, 0.06, 0.4), "tin": 0.0, "tout": 0.6})


## Was CastFx.pop (a ball of light swelling): a starburst.
static func pop(at: Vector3, radius: float, color: Variant, time: float) -> void:
	card(at, color, &"star", radius * 0.8, time, {"to": radius * 2.0, "erode": Vector2(0.02, 0.5), "tin": 0.0, "tout": 0.7})

