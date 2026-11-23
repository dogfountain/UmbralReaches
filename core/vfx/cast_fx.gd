extends RefCounted
## Cast feedback in layers, shared by every skill and staff art, built the way modern action games
## build their abilities: a hard white-hot flash on the very frame something happens, a fast thin
## shockwave with a slower, softer one behind it, sharp sparks with streaks, slower embers that hang
## and drift, a dark puff for weight, a light that blooms and dies, and the camera punched by how
## close it was. Each piece takes the skill's own HDR colour; the white-hot core is shared, so every
## skill reads as one family. Bursts keep fixed presets (only the colour and `ratio` vary: see
## Vfx.burst on preset growth). Everything frees itself.
## Load by path (no class_name): const CastFx := preload("res://core/vfx/cast_fx.gd")

const ENERGY := preload("res://world/vfx/energy_fx.gdshader")
const DISTORT := preload("res://world/vfx/shock_distort.gdshader")
const WHITE_HOT := Color(3.4, 3.2, 3.6)
const SMOKE := Color(0.035, 0.025, 0.05, 0.7)
const DEBRIS := Color(0.09, 0.08, 0.085, 1.0)
const DUST := Color(0.2, 0.18, 0.2, 0.45)


## The staff head as a spell leaves it: a star, a tight white ring and a wider coloured one along the
## shot, a cone of sparks thrown after it, a light. `big` for the Lance and other heavy casts.
static func muzzle(at: Vector3, dir: Vector3, col: Color, big := false) -> void:
	var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	orb(at + d * 0.1, 0.05, 0.42 if big else 0.22, col, 0.16 if big else 0.1, 4.0)
	if big:
		# a heavy cast flashes a star; a held trigger's shots (every 0.28 s) keep to the flare, or the staff strobes
		Vfx.impact(at, col, d, true)
		pop(at + d * 0.3, 0.8, col, 0.18)
	Vfx.burst(at, col, {"count": 22, "life": 0.28, "speed": Vector2(5.0, 11.0), "size": 0.035, "dir": d, "spread": 16.0,
		"gravity": 0.0, "damping": 3.0, "trail": 0.06, "ratio": 1.0 if big else 0.55})
	Vfx.light(at, col, 3.6 if big else 2.2, 5.5 if big else 4.0, 0.12, 3)


## A blow or a shot landing on something: the flash and the sparks thrown off the surface (`n`), a
## ring on it, embers that drift up after, a puff of smoke. `k` 0.3 (a held trigger's small pops)
## to 1.5 (a finisher).
static func hit(at: Vector3, n: Vector3, col: Color, k := 1.0) -> void:
	var nn := n.normalized() if n.length_squared() > 0.0001 else Vector3.UP
	var r := clampf(k, 0.2, 1.0)
	Vfx.impact(at, col, nn, k >= 1.0)
	orb(at, 0.08, 0.3 + 0.45 * k, col, 0.2 + 0.08 * k, 3.6)
	if k >= 1.0:
		distort(at, 0.2, 1.1 * k, 0.3)
	surface_ring(at + nn * 0.04, nn, 0.25 + 0.45 * k, WHITE_HOT, 0.09, 0.04)
	Vfx.burst(at, col, {"count": 16, "life": 1.1, "speed": Vector2(0.3, 1.4), "size": 0.03, "gravity": 0.9, "radius": 0.2,
		"turbulence": true, "ratio": r})
	Vfx.burst(at + nn * 0.1, SMOKE, {"count": 6, "life": 0.7, "speed": Vector2(0.3, 1.0), "size": 0.35, "gravity": 0.5,
		"radius": 0.15, "additive": false, "ratio": r})


## Something driven into the ground at `feet` (a staff butt, a heavy, a detonation): a white
## shockwave racing out ahead of a slower coloured one, debris thrown up and falling, a dust skirt
## rolling out, a spark fountain, a light, and the camera punched by distance. `power` 0.3..1.
static func slam(feet: Vector3, radius: float, col: Color, power := 1.0) -> void:
	var p := clampf(power, 0.3, 1.0)
	distort(feet + Vector3.UP * 0.4, 0.3, radius * 1.25, 0.45, 0.045)
	orb(feet, 0.2, radius * 0.7, col, 0.38, 1.2, Vector3(0.0, 1.6, 0.0))
	Vfx.ring(feet + Vector3.UP * 0.06, radius * 0.7, WHITE_HOT, 0.16, 0.06, Vector3.UP, 1.6)
	Vfx.ring(feet + Vector3.UP * 0.08, radius * 1.05, col, 0.5, 0.18, Vector3.UP, 1.0)
	Vfx.burst(feet + Vector3.UP * 0.1, DEBRIS, {"count": 26, "life": 0.9, "speed": Vector2(2.5, 6.5), "size": 0.06,
		"gravity": -12.0, "dir": Vector3.UP, "spread": 60.0, "radius": 0.4, "additive": false, "ratio": p})
	Vfx.burst(feet + Vector3.UP * 0.15, DUST, {"count": 18, "life": 1.1, "speed": Vector2(1.5, 3.5), "size": 0.5,
		"gravity": 0.25, "damping": 3.5, "ring": 0.5, "dir": Vector3.UP, "spread": 88.0, "additive": false, "ratio": p})
	Vfx.burst(feet + Vector3.UP * 0.1, col, {"count": 32, "life": 0.6, "speed": Vector2(4.0, 9.5), "size": 0.035,
		"gravity": -9.0, "dir": Vector3.UP, "spread": 40.0, "trail": 0.07, "ratio": p})
	Vfx.light(feet + Vector3.UP * 0.5, col, 5.0 * p, radius * 2.2, 0.35, 3)
	kick_near(feet, 0.7 * p, 10.0)


## The staff head's path through a swing as a glowing smear with a white-hot leading edge.
## `pts`: the path, oldest first (CharacterRig.staff_arc()).
static func swipe(pts: PackedVector3Array, col: Color, big := false) -> void:
	if pts.size() < 3:
		return
	Vfx.ribbon(pts, 0.03, 0.24 if big else 0.15, Color(col.r, col.g, col.b, 0.85), 0.22 if big else 0.16)
	Vfx.ribbon(pts, 0.01, 0.06, Color(WHITE_HOT.r, WHITE_HOT.g, WHITE_HOT.b, 0.9), 0.1)


## A ring that lies on the ground: drawn on `n` only when that surface faces up (a floor); on a body
## or a wall (where a ring along the normal stood up like a hoop) it is a round pop instead.
static func surface_ring(at: Vector3, n: Vector3, radius: float, col: Color, time: float, width: float, energy := 1.0) -> void:
	if n.normalized().y > 0.6:
		Vfx.ring(at, radius, col, time, width, n.normalized(), energy)
	else:
		pop(at, radius * 0.6, col, time)


## A flash of light that swells and fades: a star and a light, no sphere (a rim-lit shell or orb a
## metre across read as a hoop standing round the staff) and no flat disc to stand up wrong.
static func pop(at: Vector3, radius: float, col: Color, time: float) -> void:
	Vfx.impact(at, col, Vector3.ZERO, radius > 0.6)
	Vfx.light(at, col, 2.4, radius * 4.0 + 1.0, time, 2)


## A column of light rising from something planted (a ward, a well catching fire).
static func pillar(feet: Vector3, col: Color, height := 4.0) -> void:
	Vfx.burst(feet + Vector3.UP * 0.1, col, {"count": 40, "life": 0.7, "speed": Vector2(6.0, 12.0), "size": 0.04,
		"gravity": 0.0, "damping": 2.0, "dir": Vector3.UP, "spread": 5.0, "radius": 0.3, "trail": 0.12})
	Vfx.ring(feet + Vector3.UP * 0.06, 0.9, WHITE_HOT, 0.14, 0.05, Vector3.UP, 1.4)
	Vfx.light(feet + Vector3.UP * height * 0.4, col, 4.0, height * 1.8, 0.45, 3)


## The camera punch for an effect, falling off with the player's distance from it.
static func kick_near(at: Vector3, amount: float, rng: float) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var p := tree.get_first_node_in_group(Groups.PLAYER) as Player
	if p == null:
		return
	var d := p.global_position.distance_to(at)
	if d < rng:
		p.kick(amount * (1.0 - d / rng))


# --- shaped energy (world/vfx/energy_fx.gdshader) ---------------------------------------------------

static var _mats := {}
static var _sphere: SphereMesh
static var _cyl: CylinderMesh
static var _spike: ArrayMesh


## Drop the cached meshes and materials (night teardown, with SpellFx.release). Rebuilt on use.
static func release() -> void:
	_mats.clear()
	_sphere = null
	_cyl = null
	_spike = null


## The fringe a colour burns out to: the same hue, dark and saturated.
static func deep_of(col: Color) -> Color:
	return Color(col.r * 0.14, col.g * 0.07, col.b * 0.14)


static func _emat(style: int, col: Color, energy := 3.0, flow := Vector3(0.0, 0.8, 0.0), ns := 2.5, core := 1.0) -> ShaderMaterial:
	var key := "%d|%.2f,%.2f,%.2f|%.2f|%.2f,%.2f,%.2f|%.2f|%.1f" % [style, col.r, col.g, col.b, energy, flow.x, flow.y, flow.z, ns, core]
	if _mats.has(key):
		return _mats[key]
	if _mats.size() > 256:
		_mats.clear()
	var m := ShaderMaterial.new()
	m.shader = ENERGY
	m.set_shader_parameter("style", style)
	m.set_shader_parameter("color", Vector3(col.r, col.g, col.b) / maxf(maxf(col.r, maxf(col.g, col.b)), 0.001))
	var d := deep_of(col)
	m.set_shader_parameter("deep", Vector3(d.r, d.g, d.b))
	m.set_shader_parameter("energy", energy * maxf(col.r, maxf(col.g, col.b)) / 2.5)
	m.set_shader_parameter("flow", flow)
	m.set_shader_parameter("noise_scale", ns)
	m.set_shader_parameter("core", core)
	_mats[key] = m
	return m


static func _dmat(strength: float) -> ShaderMaterial:
	var key := "distort|%.3f" % strength
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = DISTORT
	m.set_shader_parameter("strength", strength)
	_mats[key] = m
	return m


static func _meshes() -> void:
	if _sphere != null:
		return
	_sphere = SphereMesh.new()
	_sphere.radius = 1.0
	_sphere.height = 2.0
	_sphere.radial_segments = 32
	_sphere.rings = 16
	_cyl = CylinderMesh.new()
	_cyl.top_radius = 1.0
	_cyl.bottom_radius = 1.0
	_cyl.height = 1.0
	_cyl.radial_segments = 16
	_cyl.cap_top = false
	_cyl.cap_bottom = false
	_spike = _spike_mesh()


static func _spawn(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var h := Vfx.host()
	if h == null:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4.0
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	h.add_child(mi)
	mi.set_instance_shader_parameter(&"seed", randf() * 10.0)
	return mi


static func _life(mi: MeshInstance3D, life: float, delay := 0.0) -> Tween:
	var tw := mi.create_tween()
	# held solid, then dissolving late (a linear dissolve ate a 0.2 s slash before it read)
	tw.tween_method(func(v: float) -> void: mi.set_instance_shader_parameter(&"progress", v), 0.0, 1.0, life).set_delay(delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)
	return tw


## An energy sphere blooming from r0 to r1 and dissolving over `life`: a blast, a flare, a dome. A big
## one (r1 over 1.5 m) has no white birth core: it reads by its rim and the turbulence inside.
static func orb(at: Vector3, r0: float, r1: float, col: Color, life: float, energy := 3.0, flow := Vector3(0.0, 0.8, 0.0)) -> MeshInstance3D:
	_meshes()
	var mi := _spawn(_sphere, _emat(0, col, energy, flow, 2.5, 1.0 if r1 <= 1.5 else 0.0))
	if mi == null:
		return null
	mi.global_position = at
	mi.scale = Vector3.ONE * maxf(r0, 0.01)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * r1, life * 0.6).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_life(mi, life)
	return mi


## The air bending round a blast: a refraction ripple growing from r0 to r1.
static func distort(at: Vector3, r0: float, r1: float, life: float, strength := 0.035) -> void:
	_meshes()
	var mi := _spawn(_sphere, _dmat(strength))
	if mi == null:
		return
	mi.global_position = at
	mi.scale = Vector3.ONE * maxf(r0, 0.01)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * r1, life).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_life(mi, life)


## A crescent of energy cut across the view in front of a blow, the way melee arcs read from behind the
## player: its plane faces along `fwd` (so it is never seen edge-on), the arc's apex points up rolled by
## `roll` round `fwd` (0 an overhead arch, about +-1 a diagonal, +-1.4 a flat sweep), `centre` the arc's
## middle, `radius` out to the edge, `width` the band, `arc` its sweep (rad). It runs on through `sweep`
## radians as it burns out, the way it was swung (`dir` +-1).
static func slash(centre: Vector3, fwd: Vector3, roll: float, radius: float, width: float, arc: float, col: Color, life: float, dir := 1.0, sweep := 0.5) -> void:
	var f := fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD
	var up := (Vector3.UP - f * f.dot(Vector3.UP))
	up = up.normalized() if up.length_squared() > 0.0001 else Vector3.BACK
	var c := Basis(f, roll) * up                   # the arc's apex
	var b := Basis(f.cross(-c), f, -c).orthonormalized()
	var xf := Transform3D(b, centre - c * radius * 0.55)
	var mi := _spawn(_crescent(radius, width, arc, dir), _emat(1, col, 3.4, Vector3(0.0, 0.0, -2.0), 3.0))
	if mi == null:
		return
	mi.global_transform = xf
	var tw := mi.create_tween()
	tw.tween_property(mi, "global_transform", xf * Transform3D(Basis(Vector3.UP, -sweep * dir), Vector3.ZERO), life).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_life(mi, life)


## Lightning from `a` to `b`: a jagged white-hot core in a coloured glow with forks branching off it,
## struck again `strikes` times over `life` with a new path each time, so it flickers like real arcs.
static func lightning(a: Vector3, b: Vector3, col: Color, life := 0.24, strikes := 4, forks := 3) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	for s in strikes:
		var draw := func() -> void:
			var pts := _jagged(a, b, 14, 0.06 + a.distance_to(b) * 0.035)
			var t := life / float(strikes) * 1.6
			var hue := Color(col.r, col.g, col.b) / maxf(maxf(col.r, col.g), col.b)
			Vfx.ribbon(pts, 0.07, 0.05, Color(1.0, 1.0, 1.0, 1.0), t, true, 2.2)
			Vfx.ribbon(pts, 0.26, 0.16, Color(hue.r, hue.g, hue.b, 0.55), t * 1.2, true, 1.6)
			for k in forks:
				var from := pts[randi_range(2, pts.size() - 3)]
				var away := (b - a).normalized().slerp(Vector3(randf_range(-1, 1), randf_range(-0.6, 0.8), randf_range(-1, 1)).normalized(), 0.65)
				var fp := _jagged(from, from + away * randf_range(0.8, 2.2), 6, 0.18)
				Vfx.ribbon(fp, 0.045, 0.01, Color(lerpf(hue.r, 1.0, 0.5), lerpf(hue.g, 1.0, 0.5), lerpf(hue.b, 1.0, 0.5), 0.9), t, true, 1.8)
		if s == 0:
			draw.call()
		else:
			tree.create_timer(life * float(s) / float(strikes), false, true).timeout.connect(draw)
	Vfx.light(a.lerp(b, 0.5), col, 5.0, a.distance_to(b) * 0.6 + 5.0, life, 3)


static func _jagged(a: Vector3, b: Vector3, n: int, jag: float) -> PackedVector3Array:
	var d := b - a
	var side := d.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT
	var up2 := side.cross(d.normalized())
	var pts := PackedVector3Array()
	for i in n:
		var t := float(i) / float(n - 1)
		var j := sin(t * PI) * jag
		pts.append(a + d * t + side * randf_range(-j, j) + up2 * randf_range(-j, j))
	return pts


static func _crescent(radius: float, width: float, arc: float, dir: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 28
	var r0 := maxf(radius - width, 0.05)
	for i in segs:
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var a0 := (u0 - 0.5) * arc * dir
		var a1 := (u1 - 0.5) * arc * dir
		# thick just behind the leading edge (where the white-hot lead burns), thinning to a wisp at the tail
		var w0 := (0.35 + 0.65 * smoothstep(0.0, 0.6, u0)) * (1.0 - 0.55 * smoothstep(0.93, 1.0, u0))
		var w1 := (0.35 + 0.65 * smoothstep(0.0, 0.6, u1)) * (1.0 - 0.55 * smoothstep(0.93, 1.0, u1))
		var o0 := Vector3(sin(a0), 0.0, -cos(a0))
		var o1 := Vector3(sin(a1), 0.0, -cos(a1))
		var in0 := o0 * lerpf(radius, r0, w0)
		var in1 := o1 * lerpf(radius, r0, w1)
		var out0 := o0 * radius
		var out1 := o1 * radius
		for v: Array in [[in0, Vector2(u0, 0.0)], [out0, Vector2(u0, 1.0)], [out1, Vector2(u1, 1.0)], [in0, Vector2(u0, 0.0)], [out1, Vector2(u1, 1.0)], [in1, Vector2(u1, 0.0)]]:
			st.set_normal(Vector3.UP)
			st.set_uv(v[1])
			st.add_vertex(v[0])
	return st.commit()


## Crystals bursting out of the ground round `feet` (a ring between 55% and 100% of `radius`), tilted
## outward, then dissolving: the Void's broken ground.
static func shards(feet: Vector3, radius: float, count: int, col: Color, life: float, height := 1.2) -> void:
	_meshes()
	var mat := _emat(2, col, 1.7, Vector3(0.0, 0.4, 0.0), 3.5)
	for i in count:
		var a := TAU * (float(i) + randf_range(-0.3, 0.3)) / float(count)
		var r := radius * randf_range(0.55, 1.0)
		var out := Vector3(cos(a), 0.0, sin(a))
		var mi := _spawn(_spike, mat)
		if mi == null:
			return
		var tilt := Basis(out.cross(Vector3.UP).normalized(), -deg_to_rad(randf_range(18.0, 38.0)))
		var b := tilt * Basis(Vector3.UP, randf() * TAU)
		var hgt := height * randf_range(0.55, 1.15)
		var wid := randf_range(0.16, 0.28) * hgt
		mi.global_transform = Transform3D(b * Basis.from_scale(Vector3(wid, 0.02, wid)), feet + out * r)
		var tw := mi.create_tween()
		tw.tween_property(mi, "global_transform", Transform3D(b * Basis.from_scale(Vector3(wid, hgt, wid)), feet + out * r), 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(randf() * 0.05)
		tw.tween_property(mi, "global_transform", Transform3D(b * Basis.from_scale(Vector3(wid, hgt * 0.4, wid)), feet + out * r - Vector3.UP * hgt * 0.2), life * 0.6).set_delay(life * 0.3)
		_life(mi, life, life * 0.25)


static func _spike_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 5
	var tip := Vector3(0.0, 1.0, 0.0)
	var low := Vector3(0.0, -0.25, 0.0)
	var ring: Array[Vector3] = []
	for i in sides:
		var a := TAU * float(i) / float(sides)
		ring.append(Vector3(cos(a), 0.22, sin(a)) * Vector3(1.0, 1.0, 1.0))
	for i in sides:
		var p0 := ring[i]
		var p1 := ring[(i + 1) % sides]
		for tri: Array in [[tip, p1, p0], [low, p0, p1]]:
			var n := ((tri[1] as Vector3) - (tri[0] as Vector3)).cross((tri[2] as Vector3) - (tri[0] as Vector3)).normalized()
			for v: Vector3 in tri:
				st.set_normal(n)
				st.set_uv(Vector2(float(i) / float(sides), v.y))
				st.add_vertex(v)
	return st.commit()


## A shot's burning heart (MagicBolt), added under `parent`: a sphere of shaped energy round the core, dressed per shot.
static func heart(parent: Node) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Energy"
	var sm := SphereMesh.new()
	sm.radial_segments = 16
	sm.rings = 8
	mi.mesh = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## A fat comet head in `col`, `size` across, streaming back along the flight (+Z behind the shot).
static func dress_heart(mi: MeshInstance3D, col: Color, size: float) -> void:
	if mi == null:
		return
	mi.material_override = _emat(0, col, 3.2, Vector3(0.0, 0.0, 6.0), 3.0)
	mi.scale = Vector3(size * 0.8, size * 0.8, size * 5.0)          # a tracer: long, slim, streaming back
	mi.position = Vector3(0.0, 0.0, size * 2.2)


## A line of energy from `from` to `to` (a tether, a lightning lance, a pillar), `width` across.
static func beam(from: Vector3, to: Vector3, width: float, col: Color, life: float, energy := 3.2) -> MeshInstance3D:
	_meshes()
	var d := to - from
	var l := d.length()
	if l < 0.05:
		return null
	var mi := _spawn(_cyl, _emat(3, col, energy, Vector3(0.0, -4.0, 0.0), 2.0))
	if mi == null:
		return null
	var y := d / l
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	mi.global_transform = Transform3D(Basis(x * width, y * l, z * width), from + d * 0.5)
	_life(mi, life)
	return mi
