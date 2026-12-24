class_name Interiors
extends RefCounted
## The rooms you can walk into. A room is an oriented box (the taproom, a cottage, the inn); while the
## camera is inside one the weather's Environment offsets give way: the outdoor night's blue ambient and the
## ground haze are swapped for a warm low fill (Weather._apply_env reads `at()`), so a room with a fire in it
## reads as the warmest place there is (docs/PILLARS.md: warmth is earned) against the cold night outside.
## A cold room (`warm` false: a crypt, a cellar) keeps its cold ambient and only loses the haze.
## Also builds a room's lights, so every interior is lit the same way (a hearth glow, candle pools, a soft fill).

const TickPhase := preload("res://core/util/tick_phase.gd")
const Hearth := preload("res://core/world/realm/cottage_hearth.gd")

const FILL := Color(0.80, 0.72, 0.64)       ## the indoor ambient: a soft warm-neutral bounce; the fire and lamps carry the colour (a hot fill turned plaster flat orange)
const FIRE := Color(1.0, 0.7, 0.4)
const CANDLE := Color(1.0, 0.8, 0.52)

static var _rooms: Dictionary = {}          ## id -> {inv: Transform3D, half: Vector3, warm: bool}


static func clear() -> void:
	_rooms.clear()


## Register (or replace) a room: `centre` and `yaw` place it, `half` is its half extents (inside the walls).
static func add(id: String, centre: Vector3, yaw: float, half: Vector3, warm := true) -> void:
	# c and r2: the room's bounding sphere (any point of the box is within |half| of its centre), so at() rejects a far room in three
	# multiplies and does the box test only for the one or two it is near
	_rooms[id] = {"inv": Transform3D(Basis(Vector3.UP, yaw), centre).affine_inverse(), "half": half, "warm": warm, "c": centre, "r2": half.length_squared() * 1.001 + 0.001}


## The registered rooms (id -> {inv, half, warm}): read-only (the night's light audit looks for fixtures in each).
static func rooms() -> Dictionary:
	return _rooms


## 1.0 inside a warm room, 0.5 inside a cold one, else 0.0.
static func at(pos: Vector3) -> float:
	for id: String in _rooms:
		var r: Dictionary = _rooms[id]
		if (r.c as Vector3).distance_squared_to(pos) > float(r.r2):
			continue
		var l: Vector3 = (r.inv as Transform3D) * pos
		var h: Vector3 = r.half
		if absf(l.x) <= h.x and absf(l.y) <= h.y and absf(l.z) <= h.z:
			return 1.0 if bool(r.warm) else 0.5
	return 0.0


## The longer half extent (m) of the room `pos` is in, 0 outside every room: how far a shadowless light in it should reach.
static func span(pos: Vector3) -> float:
	for id: String in _rooms:
		var r: Dictionary = _rooms[id]
		if (r.c as Vector3).distance_squared_to(pos) > float(r.r2):
			continue
		var l: Vector3 = (r.inv as Transform3D) * pos
		var h: Vector3 = r.half
		if absf(l.x) <= h.x and absf(l.y) <= h.y and absf(l.z) <= h.z:
			return maxf(h.x, h.z)
	return 0.0


## In a warm room the Environment's ambient colour eases to the fire's bounce and its sky share to nothing (the
## blue sky otherwise washes every stone); outside it eases back. `keep` holds the Environment's own values.
static func warm_ambient(env: Environment, indoor: float, keep: Dictionary) -> void:
	if keep.is_empty():
		keep["col"] = env.ambient_light_color
		keep["sky"] = env.ambient_light_sky_contribution
	var col: Color = keep.col
	if indoor == 0.0 and env.ambient_light_color.is_equal_approx(col):
		return
	env.ambient_light_color = col.lerp(FILL, indoor)
	env.ambient_light_sky_contribution = lerpf(LightingQuality.sky_ambient(), 0.0, indoor)   # (the tier's own, read live: `keep.sky` was the boot preset's)


## A warm light that flickers. `host` owns it; `shadow` gives it a soft shadow (keep these to a few).
static func light(host: Node3D, n: String, at_world: Vector3, col: Color, e: float, r: float, shadow := false, flick := 0.08) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.name = n
	l.light_color = col
	l.omni_range = r
	l.omni_attenuation = 1.5
	l.light_energy = e
	l.light_specular = 0.45
	l.shadow_enabled = false
	l.shadow_blur = 1.6
	l.set_meta(&"light_class", &"lamp")
	l.set_meta(&"base", {"e": e, "r": r, "a": 1.5})
	host.add_child(l)
	l.global_position = at_world
	LightPolicy.apply_fade(l)
	LightPolicy.apply_illumination(l)
	l.light_volumetric_fog_energy = 0.0       # a near-camera omni lights a froxel into a floating glow sphere
	l.shadow_enabled = shadow and Settings.shadow_quality > 0
	if shadow:
		l.distance_fade_shadow = 14.0
	if flick > 0.0:
		Flicker.on(l, l.light_energy, flick)
	return l


## A warm cone out of an opening: the trail on the ground and in the fog. `out_dir` points out of the
## room, slightly downward so the cone meets the yard. Not an omni (that reads as a floating sphere).
## Enshrouded read: soft ground pool + volumetric cone + bright-pane gobo (a dark-field gobo killed the trail).
static func shaft(host: Node3D, n: String, at_world: Vector3, out_dir: Vector3, col: Color, e: float, r: float, angle := 26.0, gobo: bool = true) -> SpotLight3D:
	if host == null:
		return null
	var dir := out_dir
	dir.y = minf(dir.y, -0.05)
	if dir.length() < 0.05:
		return null
	dir = dir.normalized()
	var l := SpotLight3D.new()
	l.name = n
	l.light_color = col
	l.light_energy = e
	l.spot_range = r
	l.spot_angle = angle
	l.spot_attenuation = 0.45
	l.spot_angle_attenuation = 0.75
	l.light_specular = 0.3
	l.light_size = 0.28
	l.shadow_enabled = false
	if gobo:
		l.light_projector = preload("res://art/textures/window_gobo.png")
	l.set_meta(&"light_class", &"shaft")
	l.set_meta(&"base", {"e": e, "r": r, "a": 1.0})
	host.add_child(l)
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	if host.is_inside_tree():
		l.global_position = at_world
		l.look_at(at_world + dir, up)
	else:
		l.set_meta(&"shaft_world", at_world)
		l.set_meta(&"shaft_dir", dir)
		l.position = Vector3.ZERO
		l.basis = Basis.looking_at(dir, up)
		l.ready.connect(_shaft_snap.bind(l), CONNECT_ONE_SHOT)
	LightPolicy.apply_fade(l)
	LightPolicy.apply_shadows(l)
	LightPolicy.apply_illumination(l)
	# (Luke, 9 Nov: no fog volume and no rim / spill omnis per pane: four lights and a fog box on every
	# window of the village cost the frame. The spot's own volumetric energy draws the cone.)
	Flicker.on(l, l.light_energy, 0.06)        # (the energy after apply_illumination)
	if gobo:
		if l.is_inside_tree():
			_gobo_watch(l)
		else:
			l.tree_entered.connect(_gobo_watch.bind(l), CONNECT_ONE_SHOT)
	return l


## (30 Nov, the tour's TOUR-7: an orange leaded lattice hung on the dark front of the next house in Hearthward's square) The
## pane gobo is cast with no shadow, so it lands on whatever stands in the cone. Once the street's walls are in the world (a
## moment after the light enters it), the cone's middle and its three upper and side edges are cast out to its range: a wall
## in any of them (a surface whose normal is mostly level, past the window's own sill) drops the gobo. The warm cone stays.
static func _gobo_watch(l: SpotLight3D) -> void:
	if l.is_inside_tree():
		# in the physics step: Jolt gives no direct space state outside it, and a typed call on that null crashed the release
		# build on every launch (30 Nov, W18/W19)
		l.get_tree().create_timer(0.6, true, true).timeout.connect(_gobo_check.bind(l), CONNECT_ONE_SHOT)


static func _gobo_check(l: SpotLight3D) -> void:
	if not is_instance_valid(l) or not l.is_inside_tree() or l.light_projector == null:
		return
	var space := l.get_world_3d().direct_space_state
	if space == null:
		return
	var o := l.global_position
	var b := l.global_basis.orthonormalized()
	var a := deg_to_rad(l.spot_angle)
	var axis := -b.z
	for d: Vector3 in [axis, axis.rotated(b.x, a), axis.rotated(b.y, a), axis.rotated(b.y, -a)]:
		var q := PhysicsRayQueryParameters3D.create(o + d * 0.3, o + d * l.spot_range, Layers.WORLD)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		if absf((hit.normal as Vector3).y) < 0.6 and o.distance_to(hit.position as Vector3) > 0.8:
			l.light_projector = null
			return


## The window light for a lit pane inside a model (a glTF house whose `window_glass` surface is lit): every
## separate pane in surface `surf` (its triangles grouped within PANE_GAP) gets the same warm cone as the kit-built
## windows (shaft), pointing away from the building's middle. The one window light every builder uses: kit
## windows call shaft() per pane, model windows call this. Returns the panes lit.
const PANE_GAP := 0.9
static func pane_lights(mi: MeshInstance3D, surf: int, col: Color, e := 0.55, r := 8.0, angle := 14.0) -> int:
	if mi == null or mi.mesh == null or surf >= mi.mesh.get_surface_count() or not mi.is_inside_tree():
		return 0
	var a: Array = mi.mesh.surface_get_arrays(surf)
	if a.size() <= Mesh.ARRAY_INDEX or a[Mesh.ARRAY_VERTEX] == null:
		return 0                                 # no CPU copy of the surface (seen once under a loaded test run)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var tri := ix.size() / 3 if not ix.is_empty() else v.size() / 3
	var groups: Array = []                       # [sum of centres, count, sum of the faces' outward normals by area]
	var centre := mi.mesh.get_aabb().get_center()
	for t in tri:
		var p: Array[Vector3] = []
		for j in 3:
			p.append(v[ix[t * 3 + j] if not ix.is_empty() else t * 3 + j])
		var c := (p[0] + p[1] + p[2]) / 3.0
		var face := (p[1] - p[0]).cross(p[2] - p[0])
		if face.dot(c - centre) < 0.0:
			face = -face                          # (the mesh middle only says which side is out)
		var found := false
		for g: Array in groups:
			if ((g[0] as Vector3) / float(g[1])).distance_to(c) < PANE_GAP:
				g[0] = (g[0] as Vector3) + c
				g[1] = int(g[1]) + 1
				g[2] = (g[2] as Vector3) + face
				found = true
				break
		if not found:
			groups.append([c, 1, face])
	var n := 0
	for g: Array in groups:
		var at: Vector3 = mi.global_transform * ((g[0] as Vector3) / float(g[1]))
		var out := mi.global_basis * (g[2] as Vector3)     # square out of the pane's own wall (aimed from the mesh middle it raked 40 degrees along it)
		out.y = 0.0
		if out.is_zero_approx():
			continue
		var l := shaft(mi.get_parent() as Node3D, "%s_Pane%d" % [mi.name, n], at + out.normalized() * 0.05,
			out.normalized() + Vector3(0.0, -0.55, 0.0), col, e, r, angle)
		if l:
			n += 1
	return n


static func _shaft_snap(l: SpotLight3D) -> void:
	if l == null or not is_instance_valid(l) or not l.has_meta(&"shaft_world"):
		return
	var at_world: Vector3 = l.get_meta(&"shaft_world")
	var dir: Vector3 = l.get_meta(&"shaft_dir")
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	l.global_position = at_world
	l.look_at(at_world + dir, up)


## A room's warm fill: a long soft pool and, in a big room lit by its people, two more along its length.
static func room_lights(host: Node3D, id: String, centre: Vector3, yaw: float, half: Vector3, lit: bool, y_pad := 0.0) -> void:
	add(id, centre, yaw, half + Vector3(0, y_pad, 0), true)       # y_pad: a gabled roof and a floor that follows the ground
	var b := Basis(Vector3.UP, yaw)
	var r := maxf(minf(half.x, half.z) * 1.3, 3.5)        # by the short half: by the long one the lamps lit the road through the walls
	var up := Vector3(0, half.y * 0.45, 0)
	var lan := Hearth.lantern()                              # a hung lantern: the visible source of the room's light
	lan.name = id + "Lantern"
	host.add_child(lan)
	lan.global_position = centre + Vector3(0, half.y - 0.45, 0) - b * Vector3(half.x * 0.25, 0.0, 0.0)      # its chain's top reaches the ceiling (it hung in the air, 0.7 m short)
	light(host, id + "Glow", lan.global_position - Vector3(0, 0.2, 0), FIRE.lerp(CANDLE, 0.4), 1.6 if lit else 0.55, r, false, 0.07)
	if lit and half.x > 3.0:
		light(host, id + "GlowB", centre + b * Vector3(half.x * 0.5, 0.0, 0.0) + up, CANDLE, 0.9, r * 0.8, false, 0.06)
		light(host, id + "GlowC", centre - b * Vector3(half.x * 0.5, 0.0, 0.0) + up, CANDLE, 0.9, r * 0.8, false, 0.06)


## Eases lights' energy about their authored values: the shimmer of a flame. One per night drives every
## flickering light (a node each, 74 of them, cost ~0.15 ms a frame); a light past its fade distance from
## the camera is not drawn, so it waits (its flame's clock with it) until the camera comes back in reach.
class Flicker extends Node:
	## How a light moves: FLAME (a fire or a candle indoors), WEATHER (a fire in the open: it flickers harder in the wind's
	## gusts and gutters lower in rain, as the night's far cards do: night_registry shimmer), BREATH (a cold mystery light:
	## a slow swell and ebb, never a flicker).
	enum { FLAME, WEATHER, BREATH }
	const Reg := preload("res://core/world/night_life/night_registry.gd")

	var lights: Array = []                    ## Light3D (untyped: a freed one is tested, not assigned)
	var base := PackedFloat64Array()
	var amount := PackedFloat64Array()
	var mode := PackedByteArray()
	var clock := PackedFloat64Array()
	var reach2 := PackedFloat64Array()        ## the light's fade end (+ a margin), squared; INF: never fades
	var share := PackedFloat32Array()         ## 0..1 of its light each gives now, eased to `share_to` (dim(): a window going to bed)
	var share_to := PackedFloat32Array()
	const DIM_RATE := 1.0                     ## per second
	var _near := PackedInt32Array()           ## the lights within reach of the camera, looked for 4 times a second
	var _scan := 0.07

	## Flicker `l` about `b` by `amount`, driven by the one driver of the scene the light is in (the
	## top node under the root that holds it: it goes when that scene goes).
	static func on(l: Light3D, b: float, amt: float, how := FLAME) -> void:
		if l.is_inside_tree():
			_register(l, b, amt, how)
		else:
			l.tree_entered.connect(_register.bind(l, b, amt, how), CONNECT_ONE_SHOT)

	## A light a builder made and nothing else drives, moved by what it is: a warm one (a fire, a candle, a lamp behind
	## glass) flickers, harder the bigger the fire; a cold one (a barrow's seal, a shrine's glint) breathes. A white or
	## mixed light stays steady. `open`: a fire under the sky (the wind and the rain reach it). Call after the builder has
	## set the light's energy (the authored value after LightPolicy's table): the flicker moves about it.
	static func auto(l: Light3D, open := false) -> void:
		if l == null or l.has_meta(&"flicker"):
			return
		var c := l.light_color
		var o := l as OmniLight3D
		var reach := o.omni_range if o != null else 6.0
		if c.r >= 0.9 and c.b <= 0.5 and c.g <= 0.8:
			# a candle shivers, a hearth or camp fire flickers; a great lamp lighting the land round it (over 20 m) only
			# shimmers, or the whole hillside would pulse with it
			var amt := 0.04 if reach < 5.0 else (0.06 if reach < 8.0 else (0.08 if reach <= 20.0 else 0.03))
			l.set_meta(&"flicker", true)
			on(l, l.light_energy, amt, WEATHER if open else FLAME)
		elif c.b > c.r + 0.15:
			l.set_meta(&"flicker", true)
			on(l, l.light_energy, 0.12, BREATH)

	## Bring `l` to `k` (0..1) of its light, eased. The flicker owns the energy, so a lamp that is put out goes through here; a
	## hidden one is put down at once (it comes up from there). Nothing for a light no driver has.
	static func dim(l: Light3D, k: float) -> void:
		if not l.is_inside_tree():
			return
		var root := l.get_tree().root
		var host: Node = l
		while host.get_parent() != null and host.get_parent() != root:
			host = host.get_parent()
		var d: Variant = host.get_meta(&"flicker_driver") if host.has_meta(&"flicker_driver") else null
		if not (d is Flicker and is_instance_valid(d)):
			return
		var f := d as Flicker
		var i := f.lights.find(l)
		if i >= 0:
			f.share_to[i] = k
			if not l.visible and k < f.share[i]:
				f.share[i] = k

	static func _register(l: Light3D, b: float, amt: float, how := FLAME) -> void:
		var root := l.get_tree().root
		var host: Node = l
		while host.get_parent() != null and host.get_parent() != root:
			host = host.get_parent()
		var d: Variant = host.get_meta(&"flicker_driver") if host.has_meta(&"flicker_driver") else null
		if not (d is Flicker and is_instance_valid(d)):
			d = Flicker.new()
			(d as Node).name = "InteriorFlicker"
			host.set_meta(&"flicker_driver", d)
			host.add_child.call_deferred(d)
		(d as Flicker).add(l, b, amt, how)

	func add(l: Light3D, b: float, amt: float, how := FLAME) -> void:
		lights.append(l)
		base.append(b)
		amount.append(amt)
		mode.append(how)
		clock.append(randf() * 40.0)
		share.append(1.0)
		share_to.append(1.0)
		var r := INF
		if l.distance_fade_enabled:
			r = l.distance_fade_begin + l.distance_fade_length + 4.0
			r *= r
		reach2.append(r)
		_scan = 0.0

	func _rescan() -> void:
		_near.clear()
		var cam := get_viewport().get_camera_3d()
		var cp := cam.global_position if cam != null else Vector3.ZERO
		var i := 0
		while i < lights.size():
			var l: Variant = lights[i]
			if not is_instance_valid(l):
				lights.remove_at(i)
				base.remove_at(i)
				amount.remove_at(i)
				mode.remove_at(i)
				clock.remove_at(i)
				reach2.remove_at(i)
				share.remove_at(i)
				share_to.remove_at(i)
				continue
			var lt := l as Light3D
			if cam == null or not lt.is_inside_tree() or cp.distance_squared_to(lt.global_position) <= reach2[i]:
				_near.append(i)
				base[i] = _target(lt, base[i])
			i += 1

	## The energy a light moves about: its authored `base` times its class's row of LightPolicy's table when it has both
	## (the table may be applied after the builder registered it, or again on a settings change, and the flicker owns
	## the energy from then on), else what it was given.
	static func _target(l: Light3D, given: float) -> float:
		if not l.has_meta(&"base") or not l.has_meta(&"light_class"):
			return given
		var kind := StringName(str(l.get_meta(&"light_class")))
		if not LightPolicy.ILLUM.has(kind):
			return given
		var b: Variant = l.get_meta(&"base")
		if not (b is Dictionary and (b as Dictionary).has("e")):
			return given
		return float((b as Dictionary)["e"]) * LightPolicy.energy_mult(kind)

	func _process(delta: float) -> void:
		_scan -= delta
		if _scan <= 0.0:
			_scan = TickPhase.next(_scan, 0.25)
			_rescan()
		for i in _near:
			var l: Variant = lights[i]
			if not is_instance_valid(l) or not (l as Light3D).is_visible_in_tree():
				continue
			var t := clock[i] + delta
			clock[i] = t
			var amt := amount[i]
			var k: float
			match mode[i]:
				BREATH:
					k = 1.0 + amt * sin(t * 0.9) * (0.7 + 0.3 * sin(t * 0.23 + 1.7))
				WEATHER:
					var a := amt * (1.0 + 0.9 * Reg.gust) * Reg.lamp_flicker
					k = (1.0 - 0.08 * Reg.rain + a * (sin(t * 9.1) * 0.6 + sin(t * 23.7 + 1.3) * 0.4) + a * 0.5 * sin(t * 3.3)) * Reg.fire_mul
				_:
					k = 1.0 + amt * (sin(t * 9.1) * 0.6 + sin(t * 23.7 + 1.3) * 0.4) + amt * 0.5 * sin(t * 3.3)
			if share[i] != share_to[i]:
				share[i] = move_toward(share[i], share_to[i], delta * DIM_RATE)
			(l as Light3D).light_energy = base[i] * k * share[i]
