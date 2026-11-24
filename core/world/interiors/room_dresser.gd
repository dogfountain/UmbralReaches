extends RefCounted
## Dresses a room (no class_name: preload by path). docs/world_aaa/interiors.md is the design; room_sets.gd the archetypes; room_props.gd the props.
## Given a room's footprint it lays an archetype's set by RULE: the focal piece first, its company round it, then the walls, the
## corners, the floor's small things; a walkway from the door and the hearth's apron are kept clear, and nothing overlaps what is
## already there (`taken`: the room's older, hand-placed furniture). Seeded by the room's id, so the room is the same every night.
## Everything in the room's frame, in DESIGN metres: x across, +z toward the door, the floor's top at y 0, a model's front toward -z
## (a house's own frame, scaled by `s` on the way out). The room is one MeshInstance3D per material set (jewel tints are vertex
## colour), drawn only inside VIS_END of the camera, plus one static body of boxes for the big pieces, plus a few warm lights.
##
## spec: id, archetype, origin (world: the room's centre on its floor), yaw, half (Vector2: inner half extents x, z), s (scale),
##       height (inner ceiling), door_x / door_w, hearth_x (INF when none), taken (Array[Rect2], room frame), lit (bool),
##       candles (Callable(world Vector3): a table's candle cluster; optional).
## Optional: lane (Rect2: replaces the walk in from the door), skip (logical names left out), mount_walls (the walls that may carry hung things).
## Returns {placed: n, lights: n, kinds: [..]}.

const Props := preload("res://core/world/interiors/room_props.gd")
const Sets := preload("res://core/world/interiors/room_sets.gd")
const StoneProps := preload("res://core/world/realm/lore/stone_props.gd")

const PAD := 0.14                     ## the gap kept round floor pieces (a body's width, near enough)
const VIS_END := 30.0                 ## a room's props are not drawn beyond this (plus its own size) from the camera
const MAX_LIGHTS := 3                 ## warm lights a room's dressing may add (the director budgets them further)
const TRIES := 10
const FACE := {"back": PI, "front": 0.0, "left": -PI * 0.5, "right": PI * 0.5}    ## the yaw that turns a model's front (-z) into the room


static func dress(host: Node3D, spec: Dictionary) -> Dictionary:
	var arch := Sets.archetype(String(spec.archetype))
	if arch.is_empty():
		return {}
	var id := String(spec.id)
	var s := float(spec.get("s", 1.0))
	var half: Vector2 = spec.half
	var hx := half.x
	var hz := half.y
	var height := float(spec.get("height", 2.6))
	var door_x := float(spec.get("door_x", 0.0))
	var door_w := float(spec.get("door_w", 1.4))
	var hearth_x := float(spec.get("hearth_x", INF))
	var lit: bool = bool(spec.get("lit", true)) and bool(arch.get("lit", true))
	var wear := float(arch.get("wear", 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id + "|" + String(spec.archetype))
	var room := Rect2(-hx + 0.03, -hz + 0.03, hx * 2.0 - 0.06, hz * 2.0 - 0.06)
	var occ: Array[Rect2] = []
	occ.append(spec.get("lane", Rect2(door_x - door_w * 0.5 - 0.3, 0.0, door_w + 0.6, hz)))      # the walk in from the door
	if hearth_x != INF:
		occ.append(Rect2(hearth_x - 1.3, -hz, 2.6, 2.1))                                 # the hearth's apron
	for r: Rect2 in spec.get("taken", []):
		occ.append(r)
	var mounted: Array[Rect2] = []
	var placed: Array[Dictionary] = []
	var cloth_pal: Array = arch.get("cloth", [Color.WHITE])
	var paint_pal: Array = arch.get("paint", [])
	for e: Dictionary in arch.items:
		var n := _count(e, rng)
		for i in n:
			if rng.randf() > float(e.get("p", 1.0)):
				continue
			var cat := Props.resolve(String(e.k), rng.randi())
			if cat.is_empty() or (spec.get("skip", []) as Array).has(String(e.k)):
				continue
			var box := Props.aabb(cat)
			var tries := 0
			while tries < TRIES:
				tries += 1
				var c := _candidate(e, cat, box, rng, hx, hz, hearth_x, placed, spec.get("mount_walls", ["back", "left", "right"]))
				if c.is_empty():
					continue
				var rect: Rect2 = c.rect
				var is_mount: bool = cat.has("mount") and String(e.get("rule", "")) == "wall"
				if not room.grow(0.02).encloses(rect) and e.get("rule", "") != "on":
					continue
				if e.get("rule", "") == "on":
					pass                                                        # stands on a piece already placed
				elif is_mount:
					if _hits(rect, mounted, 0.05):
						continue
				elif cat.get("flat", false):
					pass                                                        # a rug lies under everything
				elif _hits(rect, occ, PAD):
					continue
				# accepted
				c["cat"] = cat
				c["tag"] = String(e.get("tag", ""))
				c["cloth"] = _wear(cloth_pal[rng.randi() % cloth_pal.size()] as Color, wear) if cat.get("cloth", false) else Color.WHITE
				var painted: bool = bool(cat.get("paint", false)) and not paint_pal.is_empty() and rng.randf() < float(arch.get("paint_p", 0.0))
				c["timber"] = _wear(paint_pal[rng.randi() % paint_pal.size()] as Color, wear * 0.7) if painted else _wear(Color.WHITE, wear)
				placed.append(c)
				if is_mount:
					mounted.append(rect)
				elif e.get("rule", "") != "on" and not cat.get("flat", false) and not cat.has("hang"):
					occ.append(rect)
				break
	return _commit(host, spec, s, height, lit, placed)


## The floor rect of a model already placed by hand in the room's frame (`xs`: its x stretch): what `taken` is made of.
static func footprint(file: String, x: float, z: float, yaw: float, xs := 1.0) -> Rect2:
	var box := Props.aabb({"file": file})
	box.position.x *= xs
	box.size.x *= xs
	return _rect(box, yaw, Vector2(x, z))


static func _count(e: Dictionary, rng: RandomNumberGenerator) -> int:
	var n: Variant = e.get("n", 1)
	if n is Array:
		return rng.randi_range(int((n as Array)[0]), int((n as Array)[1]))
	return int(n)


static func _hits(r: Rect2, list: Array[Rect2], pad: float) -> bool:
	var g := r.grow(pad)
	for o: Rect2 in list:
		if g.intersects(o):
			return true
	return false


## Cloth and paint dull toward grey-brown and dark as a room is neglected (wear 0..1).
static func _wear(c: Color, wear: float) -> Color:
	if wear <= 0.0:
		return c
	var g := (c.r + c.g + c.b) / 3.0
	var d := c.lerp(Color(g, g * 0.95, g * 0.88), wear * 0.55)
	return d * (1.0 - 0.38 * wear)


## The box of a model turned `yaw` about its origin, as a rect on the floor (the model's own corner offsets kept).
static func _rect(box: AABB, yaw: float, pos: Vector2, tipped := false) -> Rect2:
	var x0 := box.position.x
	var x1 := box.end.x
	var z0 := box.position.z
	var z1 := box.end.z
	if tipped:                                                  # on its back: the height lies along the floor
		z1 = z0 + maxf(box.size.y, box.size.z)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var cs := cos(yaw)
	var sn := sin(yaw)
	for p: Vector2 in [Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]:
		var q := Vector2(p.x * cs + p.y * sn, -p.x * sn + p.y * cs)
		lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
		hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	return Rect2(lo + pos, hi - lo)


## One candidate placement for an item by its rule: {pos, yaw, y, rect} or {} when the rule has nowhere to put it.
static func _candidate(e: Dictionary, cat: Dictionary, box: AABB, rng: RandomNumberGenerator, hx: float, hz: float, hearth_x: float, placed: Array[Dictionary], mount_walls: Array) -> Dictionary:
	var rule := String(e.get("rule", "scatter"))
	var tipped: bool = cat.get("tipped", false)
	var y := float(cat.get("dy", 0.0)) + float(cat.get("mount", 0.0))
	if cat.has("hang"):
		y = -1.0e6                                              # set by the caller's ceiling (see _commit)
	var yaw := 0.0
	var pos := Vector2.ZERO
	match rule:
		"wall":
			var wall := String(e.get("wall", "any"))
			if wall == "any":
				wall = ["back", "left", "right", "front"][rng.randi() % 4]
			if cat.has("mount") and not mount_walls.has(wall):
				if mount_walls.is_empty():
					return {}
				wall = String(mount_walls[rng.randi() % mount_walls.size()])      # the door's and the windows' walls carry nothing hung
			yaw = float(FACE[wall]) + (PI if cat.get("plus", false) else 0.0) + float(e.get("yaw", 0.0))
			var r0 := _rect(box, yaw, Vector2.ZERO, tipped)
			var f := float(e.get("at", rng.randf()))
			match wall:
				"back", "front":
					var lo := -hx + 0.05 - r0.position.x
					var hi := hx - 0.05 - r0.end.x
					if hi < lo:
						return {}
					pos.x = lerpf(lo, hi, f)
					if e.has("x_hearth"):
						if hearth_x == INF:
							return {}
						pos.x = clampf(hearth_x + float(e.x_hearth) - (r0.position.x + r0.end.x) * 0.5, lo, hi)
					pos.y = (-hz + 0.03 - r0.position.y) if wall == "back" else (hz - 0.03 - r0.end.y)
				_:
					var lo2 := -hz + 0.05 - r0.position.y
					var hi2 := hz - 0.05 - r0.end.y
					if hi2 < lo2:
						return {}
					pos.y = lerpf(lo2, hi2, f)
					pos.x = (-hx + 0.03 - r0.position.x) if wall == "left" else (hx - 0.03 - r0.end.x)
		"corner":
			var cn := String(e.get("corner", "any"))
			if cn == "any":
				cn = ["bl", "br", "fl", "fr"][rng.randi() % 4]
			var back := cn.begins_with("b")
			var left := cn.ends_with("l")
			yaw = float(e.get("yaw", rng.randf_range(-0.6, 0.6) + (PI if back else 0.0)))
			var r1 := _rect(box, yaw, Vector2.ZERO, tipped)
			var jit := rng.randf_range(0.0, 0.18)
			pos.x = (-hx + 0.04 + jit - r1.position.x) if left else (hx - 0.04 - jit - r1.end.x)
			pos.y = (-hz + 0.04 + jit - r1.position.y) if back else (hz - 0.04 - jit - r1.end.y)
		"centre":
			var at: Vector2 = e.get("at", Vector2.ZERO)
			pos = Vector2(at.x * hx, at.y * hz) + Vector2(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.12, 0.12))
			yaw = float(e.get("yaw", 0.0))
		"around":
			var host := _last(placed, String(e.get("around", "")))
			if host.is_empty():
				return {}
			var hr: Rect2 = host.rect
			var cr := _rect(box, 0.0, Vector2.ZERO)
			var side := rng.randi() % 4
			var gap := 0.3
			match side:                                         # a sitter faces the table: front (-z) toward it
				0:
					yaw = 0.0
					pos = Vector2(hr.get_center().x, hr.end.y + gap + cr.size.y * 0.5)
				1:
					yaw = PI
					pos = Vector2(hr.get_center().x, hr.position.y - gap - cr.size.y * 0.5)
				2:
					yaw = PI * 0.5
					pos = Vector2(hr.end.x + gap + cr.size.x * 0.5, hr.get_center().y)
				_:
					yaw = -PI * 0.5
					pos = Vector2(hr.position.x - gap - cr.size.x * 0.5, hr.get_center().y)
			pos -= Vector2((cr.position.x + cr.end.x) * 0.5, (cr.position.y + cr.end.y) * 0.5)
		"on":
			var host2 := _last(placed, String(e.get("on", "")))
			if host2.is_empty():
				return {}
			var hr2: Rect2 = host2.rect
			var topy := float((host2.cat as Dictionary).get("top", 0.5))
			if (host2.cat as Dictionary).get("key", "") == "bed":
				topy = 0.22
			pos = hr2.get_center() + Vector2(rng.randf_range(-0.3, 0.3) * hr2.size.x, rng.randf_range(-0.3, 0.3) * hr2.size.y)
			yaw = rng.randf() * TAU
			y += topy
		_:                                                      # scatter
			pos = Vector2(rng.randf_range(-hx + 0.6, hx - 0.6), rng.randf_range(-hz + 0.6, hz - 0.6))
			yaw = rng.randf() * TAU
	return {"pos": pos, "yaw": yaw, "y": y, "rect": _rect(box, yaw, pos, tipped), "tipped": tipped, "key": String(cat.key)}


static func _last(placed: Array[Dictionary], tag: String) -> Dictionary:
	for i in range(placed.size() - 1, -1, -1):
		if String(placed[i].tag) == tag:
			return placed[i]
	return {}


## Merge the placed pieces into one mesh per material set, add the body and the lights.
static func _commit(host: Node3D, spec: Dictionary, s: float, height: float, lit: bool, placed: Array[Dictionary]) -> Dictionary:
	var id := String(spec.id)
	var b := Basis(Vector3.UP, float(spec.yaw))
	var origin: Vector3 = spec.origin
	var inv := host.global_transform.affine_inverse() if host.is_inside_tree() else Transform3D.IDENTITY
	var st := {}                                                # set -> SurfaceTool
	var body := StaticBody3D.new()
	body.name = "Dress_%s_Body" % id
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var lights := 0
	var kinds: Array = []
	var span := maxf(float((spec.half as Vector2).x), float((spec.half as Vector2).y)) * s
	for c: Dictionary in placed:
		var cat: Dictionary = c.cat
		var pos: Vector2 = c.pos
		var y := float(c.y)
		if cat.has("hang"):
			y = height - float(cat.hang)
		var lb := b * Basis(Vector3.UP, float(c.yaw))
		if bool(c.tipped):
			lb = lb * Basis(Vector3.RIGHT, PI * 0.5)
			y += 0.28
		var world := origin + b * (Vector3(pos.x, y, pos.y) * s)
		var xf := inv * Transform3D(lb.scaled(Vector3.ONE * s), world)
		kinds.append(String(c.key))
		for p: Dictionary in Props.parts(cat):
			var set_name := String(p.set)
			var m: Mesh = p.mesh
			if set_name == "cloth" and c.cloth != Color.WHITE:
				m = Props.tinted(m, c.cloth)
			elif set_name == "timber" and c.timber != Color.WHITE:
				m = Props.tinted(m, c.timber)
			if not st.has(set_name):
				var t := SurfaceTool.new()
				t.begin(Mesh.PRIMITIVE_TRIANGLES)
				st[set_name] = t
			(st[set_name] as SurfaceTool).append_from(m, 0, xf)
		var ch := float(cat.get("col", 0.0))
		if ch > 0.0 and not cat.has("mount"):
			var rect: Rect2 = c.rect
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(rect.size.x, ch, rect.size.y) * s
			cs.shape = bs
			var cw := origin + b * (Vector3(rect.get_center().x, ch * 0.5, rect.get_center().y) * s)
			cs.transform = inv * Transform3D(b, cw)
			body.add_child(cs)
		if cat.has("light") and lit and lights < MAX_LIGHTS:
			var lc: Dictionary = cat.light
			var lw := world + Vector3(0, float(lc.y) * s + (0.6 * s if not cat.has("mount") and not cat.has("hang") else 0.0), 0)
			if cat.has("mount"):
				lw += lb * Vector3(0.0, 0.0, 0.5 * s)         # off the plate, out in the room
			Interiors.light(host, "Dress_%s_%s_%d" % [id, c.key, lights], lw, Interiors.CANDLE, float(lc.e), float(lc.r) * s, false, 0.09)
			lights += 1
		if cat.get("candles", false) and spec.get("candles") is Callable:
			(spec.candles as Callable).call(world + Vector3(0, float(cat.get("top", 0.8)) * s, 0))
	if body.get_child_count() > 0:
		host.add_child(body)
	else:
		body.free()
	var vis := VIS_END + span
	for set_name: String in st:
		var mi := MeshInstance3D.new()
		mi.name = "Dress_%s_%s" % [id, set_name]
		mi.mesh = (st[set_name] as SurfaceTool).commit()
		mi.material_override = StoneProps.mat(set_name)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = vis
		mi.visibility_range_end_margin = 4.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		host.add_child(mi)
	return {"placed": placed.size(), "lights": lights, "kinds": kinds}
