class_name RealFx
extends RefCounted
## THE REAL-FX KIT: the shared building blocks every skill's effect is made from (Luke, 24 Nov: skills must read like Destiny 2,
## "5x more realistic"; docs/skills_aaa/basis.md has the research, docs/skills_aaa/kit.md the recipes). A skill builds its cast
## from LAYERS, never from one shape: an HDR core, a lit-smoke body, sparks and embers, dust and debris, refraction, a light, a
## decal, a long tail; and it times them with RealCurves (anticipation, a 1-3 frame flash, impact, tail).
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
##   light(at, el, energy, range, life, shape, o) a pooled OmniLight3D with an envelope: o.flicker, pri, negative, hue
##   decal(at, normal, kind, radius, life, el)    &"scorch", &"crack" or &"frost", fading over seconds (glow cools, then the mark)
##   charge(at, el, c, over) / charge_end()       the held-charge rig on the staff head (call every rendered frame)
##   stream(follower, el, o) / stream_stop(slot)  a continuous trail that rides a moving node
##   later(delay, callable)                       a delayed call on the host clock (no SceneTreeTimer per cast)
##   ground(at)  kick(at, amount, range)          the floor under a point; the camera weight, falling off with distance
## Skills: core/vfx/real/skills/bolt_fx.gd, lance_fx.gd and nova_fx.gd are the three reference builds.

static var _host_id := 0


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
	RealDecals.release()
	OrbFx.release()                       # (its orb ids were never forgotten)


## Build every pool and draw every kit shader once, behind the loading cover (ui/loading_screen.gd _show_combat): the particle
## process and draw materials of all six kinds, the core, haze and shock quads, both light states, the three decal kinds. Call
## it with the warm camera's ground point and a metre of room to the right. Short lives: nothing lingers into the night.
static func warm(at: Vector3, right: Vector3) -> void:
	var h := host()
	if h == null:
		return
	RealDecals.noise()
	for i in RealPalette.DATA.keys().size():
		var el: StringName = RealPalette.DATA.keys()[i]
		var p := at + right * (float(i) - 2.0) * 0.8
		smoke(p, el, {"life": 0.5, "count": 0.3, "hot": 1.0})
		dust(p, Vector3.UP, el, 1.0, 0.5, {"life": 0.5})
		sparks(p + Vector3.UP * 0.3, Vector3.UP, el, {"life": 0.4, "count": 0.3})
		embers(p, el, {"life": 0.5, "count": 0.3})
		debris(p, Vector3.UP, el, {"life": 0.5, "count": 0.3})
		core(p + Vector3.UP * 0.8, el, 0.6, 0.3)
		haze(p + Vector3.UP * 0.8, el, 0.6, 0.3, 0.02)
	shock(at + Vector3.UP * 0.1, Vector3.UP, &"ember", 1.2, 0.3, 0.03)
	light(at + Vector3.UP, &"ember", 0.5, 3.0, 0.3, RealCurves.PULSE)
	light(at + Vector3.UP, &"umbral", 0.5, 3.0, 0.3, RealCurves.PULSE, {"negative": true})
	for kind: StringName in [&"scorch", &"crack", &"frost"]:
		decal(at, Vector3.UP, kind, 0.8, 0.5, &"umbral")
		for el2: StringName in RealPalette.DATA:          # every element's tinted pair now: each is a 128 x 128 per-pixel pass in
			var p2 := RealPalette.of(el2)                 # script (10-20 ms), which landed on the first cast of an element mid-fight
			RealDecals.textures(kind, String(el2), p2["decal"], p2["decal_glow"])
	decal(at, Vector3.UP, &"scorch", 0.8, 0.5, &"ember")
	decal(at, Vector3.UP, &"crack", 0.8, 0.5, &"ember")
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
static func core(at: Vector3, element: Variant, size: float, life: float, shape := RealCurves.PULSE, peak := 2.2, star := 0.0) -> void:
	var h := host()
	if h == null:
		return
	var p := pal(element)
	h.play_core(at, p["hot"], p["core"], size, life, shape, peak, star)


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
	h.play(RealHost.Kind.SPARK, at, float(o.get("life", 0.9)), float(o.get("count", 1.0)), proc, _spark_draw(p, o))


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
	var draw := {"tint": o.get("tint", p["debris"]), "glow": _v3(p["debris_glow"]), "glow_decay": float(o.get("glow_decay", 3.0))}
	h.play(RealHost.Kind.DEBRIS, at, float(o.get("life", 1.3)), float(o.get("count", 1.0)), proc, draw)


static func haze(at: Vector3, element: Variant, radius: float, life: float, strength := 0.03) -> void:
	var h := host()
	if h == null:
		return
	h.play_haze(at, pal(element)["haze"], radius, life, strength)


static func shock(at: Vector3, normal: Vector3, element: Variant, radius: float, life: float, strength := 0.05) -> void:
	var h := host()
	if h == null:
		return
	var p := pal(element)
	h.play_shock(at, normal, radius, life, strength, p["hot"] * 0.5)


static func light(at: Vector3, element: Variant, energy: float, rng: float, life: float, shape := RealCurves.PULSE, o := {}) -> void:
	var h := host()
	if h == null:
		return
	var p := pal(element)
	var hue: Color = o.get("hue", p["light"])
	var neg := bool(o.get("negative", false))
	h.play_light(at, hue, energy, rng, life, shape, float(o.get("flicker", 0.0)), int(o.get("pri", 2)), neg)


static func decal(at: Vector3, normal: Vector3, kind: StringName, radius: float, life: float, element: Variant, glow := 1.0) -> void:
	var h := host()
	if h == null:
		return
	var el: StringName = StringName(element) if (element is StringName or element is String) else &"custom"
	h.play_decal(at, normal, kind, radius, life, el, pal(element), glow)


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


static func stream_stop(slot: RealHost.Slot) -> void:
	var h := host()
	if h != null and slot != null:
		h.stop_stream(slot)
