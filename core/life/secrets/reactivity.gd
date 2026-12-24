extends RefCounted
## World reactivity (secrets): the valley answers each boss, and keeps the answer (it is re-applied
## from Travel.bosses_slain on every load; State "react" only says the live beat has been played).
##   thornwarden      the Thornwood's brambles wither (flora buffers scaled down and greyed, the
##                    henge's hedge goes dead and dark) and moonlight breaks through the canopy
##                    (soft shafts in the deep wood)
##   bone_abbot       the fen's pools clear and still (realm_water's calm_rect: the FenWater sheet is all the
##                    Realm's water, so only the fen's own rect of it) and the drowned graves rest: candles burn on them
##   (all three)      the vortex sky calms in stages: its spin, twist, intensity and rim are offset
##                    at runtime on the existing sky material from remembered base values (never
##                    saved; a reload starts from the shader's own values and re-applies)
##   seal marks       where a ward seal broke: a scorched ring and its debris (cut thorn, fallen bone
##                    bars, shattered light) stay on the ground
## What a live beat shows is built and looked up under the loading cover (build) and shown when its boss falls: it plays three
## seconds after the kill, inside the fall's own camera move, where one long frame is seen.

const Kit := preload("res://core/life/secrets/kit.gd")
const State := preload("res://core/life/secrets/state.gd")

const HENGE := Vector2(-129.0, -52.5)
const SHAFT_N := 7
const SHAFT_OFF := 66.0            ## the shafts stand this far from the henge at least: its raid floor (49.6 m) has no canopy to break
const CALM := {"thornwarden": 0.2, "bone_abbot": 0.2, "ascended_warden": 0.6}
const SKY_KEYS := ["spin_speed", "twist", "intensity", "col_hex"]

static var _sky_base := {}          ## sky material instance id -> {param: base value}
static var calm := 0.0              ## the sky's current calm (0 = as built, 1 = still)
static var _host: Node3D


static func release() -> void:
	_host = null
	_sky_base.clear()


static func build(root: Node, host: Node3D) -> void:
	_host = host
	host.set_meta(&"hedge", root.find_child("Brambles", true, false))
	host.set_meta(&"water", root.find_child("FenWater", true, false))
	host.set_meta(&"sky", _find_sky(root))
	for l in root.find_children("*", "DirectionalLight3D", true, false):
		if not l.has_meta(&"no_shadow"):               # (that one is the night's fill (atmosphere.gd), not the moon)
			host.set_meta(&"moon", l)
			break
	_shafts(root, host)
	_candles(root, host)
	var water := _water(host)
	if water != null:                                  # (the material is one resource, kept from night to night: a new game starts with the fen unstilled)
		water.set_shader_parameter("calm_k", 0.0)
	for id: String in CALM:
		if Travel.bosses_slain.has(id):
			apply(root, host, id, false)
	_sky(root, false)
	seal_marks(root, host, false)


## A node (or resource) build() looked up, null when it was not there or is gone.
static func _kept(host: Node3D, key: StringName) -> Object:
	var o: Variant = host.get_meta(key) if host.has_meta(key) else null
	return o as Object if is_instance_valid(o) else null


static func apply(root: Node, host: Node3D, id: String, animate: bool) -> void:
	match id:
		"thornwarden":
			_wither(root, host, animate)
			_reveal(host, "MoonShafts", animate)
		"bone_abbot":
			_still(host, animate)
			_reveal(host, "FenCandles", animate)
	_sky(root, animate)
	if animate:
		var line: String = {"thornwarden": "In the Thornwood the brambles let go, and the moon comes through.",
			"bone_abbot": "Out in the fen the water stills. Someone has lit candles on the drowned graves."}.get(id, "")
		# (the Warden's fall has no toast: story.gd says "The sky stops turning." while it does)
		if line != "":
			State.toast(line)


# --- the Thornwood ------------------------------------------------------------------------------------

static func _wood() -> Dictionary:
	for r: Dictionary in RealmLayout.REGIONS:
		if String(r.id) == "thornwood":
			return r
	return {}


## Brambles in the Thornwood shrink to dead stubs and grey (undergrowth buffers, edited from their
## CPU copy), less and less over the wood's own ragged edge, and the henge hedge goes dead. Idempotent.
static func _wither(root: Node, host: Node3D, animate: bool) -> void:
	var flora := root.get_node_or_null("RealmFlora")
	var wood := _wood()
	if flora and not wood.is_empty():
		# the batches as nodes (a build still under way, the tests) and as the Draws that draw them once the night is
		# built (core/world/static_draws.gd); each sits at its chunk's origin
		var batches: Array = []                   # (untyped: nodes and Draws)
		batches.append_array(flora.find_children("Flora_bramble*", "MultiMeshInstance3D", true, false))
		batches.append_array(StaticDraws.draws_in(flora, "Flora_bramble*"))
		var todo: Array = []
		for mmi: Object in batches:
			var mm: MultiMesh = mmi.multimesh
			if mm == null or not mm.has_meta("cpu_buffer") or mm.has_meta("secrets_withered"):
				continue
			var c3: Vector3 = mmi.global_transform.origin - (flora as Node3D).global_position
			if (wood.rect as Rect2).grow(40.0).has_point(Vector2(c3.x, c3.z)):
				todo.append([mmi, c3])
		if animate:
			_wither_live(host, todo, wood)
		else:
			for it: Array in todo:
				var mm: MultiMesh = (it[0] as Object).get("multimesh")
				var out := _dead(mm, it[1], wood)
				if not out.is_empty():
					mm.buffer = out
	var hedge := _kept(host, &"hedge") as MeshInstance3D
	if hedge and not hedge.has_meta("secrets_withered"):
		hedge.set_meta("secrets_withered", true)
		var m := (hedge.material_override as StandardMaterial3D)
		if m:
			var dead := m.duplicate() as StandardMaterial3D
			dead.emission_enabled = false
			dead.albedo_color = Color(0.55, 0.52, 0.5)
			hedge.material_override = dead
		elif hedge.material_override is ShaderMaterial:            # (in the tree it draws with the weather's cover: cover_materials.gd's copy)
			var gone := hedge.material_override.duplicate() as ShaderMaterial
			gone.set_shader_parameter("use_emission", false)
			gone.set_shader_parameter("albedo", Color(0.55, 0.52, 0.5))
			hedge.material_override = gone


## One batch's buffer withered ([] when none of it stands in the wood); kept as its CPU copy and marked done.
static func _dead(mm: MultiMesh, c3: Vector3, wood: Dictionary) -> PackedFloat32Array:
	var out := (mm.get_meta("cpu_buffer") as PackedFloat32Array).duplicate()
	mm.set_meta("secrets_withered", true)
	var stride := 16 if mm.use_colors else 12
	var any := false
	for i in mm.instance_count:
		var o := i * stride
		if out[o + 5] == 0.0:
			continue                              # (one a clearing took)
		var w := RealmLayout.region_weight(wood, out[o + 3] + c3.x, out[o + 11] + c3.z)
		if w < 0.02:
			continue
		any = true
		var thin := lerpf(1.0, 0.8, w)
		var low := lerpf(1.0, 0.35, w)            # down to stubs
		for k: int in [0, 4, 8, 2, 6, 10]:
			out[o + k] *= thin
		for k: int in [1, 5, 9]:
			out[o + k] *= low
		if stride == 16:
			var g := (out[o + 12] + out[o + 13] + out[o + 14]) / 3.0
			out[o + 12] = lerpf(out[o + 12], g * 0.95, w)
			out[o + 13] = lerpf(out[o + 13], g * 0.82, w)
			out[o + 14] = lerpf(out[o + 14], g * 0.68, w)
	if not any:
		return PackedFloat32Array()
	mm.set_meta("cpu_buffer", out)
	return out


## The withering as it is seen, WITHER_US of a frame at most: every batch near the eye goes down over a few seconds in steps, the
## rest (past the undergrowth's range, or still to come) in one write each.
const WITHER_US := 700
const WITHER_STEPS := 10
static func _wither_live(host: Node3D, todo: Array, wood: Dictionary) -> void:
	var tree := host.get_tree()
	var cam := host.get_viewport().get_camera_3d()
	var eye := cam.global_position if cam != null else Vector3.INF
	var seen: Array = []                          # [draw, from, to]
	var t0 := Time.get_ticks_usec()
	for it: Array in todo:
		if Time.get_ticks_usec() - t0 > WITHER_US:
			await tree.process_frame
			t0 = Time.get_ticks_usec()
		if not is_instance_valid(it[0]):
			continue
		var mm: MultiMesh = (it[0] as Object).get("multimesh")
		if mm == null:
			continue
		var from: PackedFloat32Array = mm.get_meta("cpu_buffer")
		var out := _dead(mm, it[1], wood)
		if out.is_empty():
			continue
		if eye.distance_to((it[1] as Vector3)) < 75.0:
			seen.append([it[0], from, out])
		else:
			mm.buffer = out
	for step in WITHER_STEPS:
		var k := smoothstep(0.0, 1.0, float(step + 1) / float(WITHER_STEPS))
		var next := Time.get_ticks_msec() + 350
		for s: Array in seen:
			if Time.get_ticks_usec() - t0 > WITHER_US:
				await tree.process_frame
				t0 = Time.get_ticks_usec()
			if not is_instance_valid(s[0]) or (s[0] as Object).get("multimesh") == null:
				continue
			var a: PackedFloat32Array = s[1]
			var b: PackedFloat32Array = s[2]
			var mix := b
			if step < WITHER_STEPS - 1:
				mix = PackedFloat32Array()
				mix.resize(a.size())
				for i in a.size():
					mix[i] = lerpf(a[i], b[i], k)
			((s[0] as Object).get("multimesh") as MultiMesh).buffer = mix
		while Time.get_ticks_msec() < next and not seen.is_empty():
			await tree.process_frame
			t0 = Time.get_ticks_usec()


## Where the moonlight breaks through: the thickest stands of the deep wood, off the henge and off the ways, well apart.
static func _shaft_spots() -> Array[Vector2]:
	var cells := {}                               # 12 m cell -> [trees, sum of their feet]
	var rect: Rect2 = (_wood().get("rect", Rect2()) as Rect2).grow(-10.0)
	for t: Array in Kit.Flora.trees:
		var b: Vector3 = t[0]
		var p := Vector2(b.x, b.z)
		if float(t[3]) < 6.0 or not rect.has_point(p) or p.distance_to(HENGE) < SHAFT_OFF:
			continue
		var c := Vector2i(floori(p.x / 12.0), floori(p.y / 12.0))
		var e: Array = cells.get(c, [0, Vector2.ZERO])
		cells[c] = [int(e[0]) + 1, (e[1] as Vector2) + p]
	var keys := cells.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return int(cells[a][0]) > int(cells[b][0]) if int(cells[a][0]) != int(cells[b][0]) else (a.x < b.x or (a.x == b.x and a.y < b.y)))
	var out: Array[Vector2] = []
	for c: Vector2i in keys:
		var p: Vector2 = (cells[c][1] as Vector2) / float(cells[c][0])
		if RealmLayout.path_dist(p) < 5.0 or not WorldLanes.site_at(p, 2.0).is_empty() or out.any(func(q: Vector2) -> bool: return q.distance_to(p) < 26.0):
			continue
		out.append(p)
		if out.size() >= SHAFT_N:
			break
	return out


## Moonlight through the opened canopy: soft shafts (one camera-facing card each, along the moon's direction),
## with a slow drift of motes. Additive, faint, no lights. Hidden until the Thornwarden is down.
static func _shafts(root: Node, host: Node3D) -> void:
	var node := Node3D.new()
	node.name = "MoonShafts"
	node.visible = false
	host.add_child(node)
	var sp := Kit.space(root)
	var moon := _kept(host, &"moon") as DirectionalLight3D
	var moon_dir := -moon.global_basis.z if moon != null else Vector3(0.35, -0.85, 0.4).normalized()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(3.4, 16.0)
	mesh.center_offset = Vector3(0, 8.0, 0)
	var mat := Kit.shader_mat("shaft")
	for p in _shaft_spots():
		var g := Kit.gy(sp, p.x, p.y)
		var up := -moon_dir
		if up.y < 0.3:
			up = (up + Vector3.UP).normalized()
		# one card: the shaft shader turns it to the camera (secrets/kit.gd)
		var side := Vector3.RIGHT.cross(up).normalized()
		var fwd := side.cross(up).normalized()
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.extra_cull_margin = 3.0        # (turned to the camera in its shader: off the flat quad's box)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 70.0
		mi.visibility_range_end_margin = 10.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		node.add_child(mi)
		mi.global_transform = Transform3D(Basis(side, up, fwd), Vector3(p.x, g - 0.5, p.y))
		var e := Vfx.emitter(Color(0.5, 0.65, 1.0, 0.6), {"count": 14, "life": 6.0, "speed": Vector2(0.02, 0.12), "size": 0.035, "gravity": 0.01, "radius": 1.4, "turbulence": true, "explosive": 0.0})
		if e:
			e.name = "Motes"
			node.add_child(e)
			e.global_position = Vector3(p.x, g + 2.5, p.y)
			e.visibility_range_end = 40.0


## Show what build() laid out hidden, all at once or faded in: a shaft by its own strength, wax and flames by their transparency.
static func _reveal(host: Node3D, nm: String, animate: bool) -> void:
	var node := host.get_node_or_null(nm) as Node3D
	if node == null or node.visible:
		return
	node.visible = true
	if not animate:
		return
	for c in node.get_children():
		if not (c is GeometryInstance3D) or String(c.name).begins_with("Motes"):
			continue
		var gi := c as GeometryInstance3D
		if nm == "MoonShafts":
			gi.set_instance_shader_parameter(&"strength", 0.0)
			gi.create_tween().tween_method(func(v: float) -> void: gi.set_instance_shader_parameter(&"strength", v), 0.0, 1.0, 6.0)
		else:
			gi.transparency = 1.0
			gi.create_tween().tween_property(gi, "transparency", 0.0, 5.0)


# --- the fen ---------------------------------------------------------------------------------------------

static func _water(host: Node3D) -> ShaderMaterial:
	var sheet := _kept(host, &"water") as MeshInstance3D
	return sheet.material_override as ShaderMaterial if sheet != null else null


## The fen's own rect of the water goes clear and still (realm_water.gdshaderinc calm_k).
static func _still(host: Node3D, animate: bool) -> void:
	var m := _water(host)
	var sheet := _kept(host, &"water") as MeshInstance3D
	if m == null or sheet.has_meta("secrets_clear"):
		return
	sheet.set_meta("secrets_clear", true)
	for r: Dictionary in RealmLayout.REGIONS:
		if String(r.id) == "fen":
			var f: Rect2 = r.rect
			m.set_shader_parameter("calm_rect", Vector4(f.position.x, f.position.y, f.size.x, f.size.y))
	if animate:
		sheet.create_tween().tween_method(func(t: float) -> void: m.set_shader_parameter("calm_k", t), 0.0, 1.0, 8.0)
	else:
		m.set_shader_parameter("calm_k", 1.0)


## Candles on the drowned graves: on each grave ground the lore laid (barrows.gd, its WorldLanes site), wherever it stands now.
## Hidden until the Bone Abbot is down.
static func _candles(root: Node, host: Node3D) -> void:
	var node := Node3D.new()
	node.name = "FenCandles"
	node.visible = false
	host.add_child(node)
	var sp := Kit.space(root)
	var k := OssKit.new()
	k.keep_lanes = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 1340
	for st: Dictionary in WorldLanes.sites:
		if not String(st.name).begins_with("fen_graves_"):
			continue
		var r: Rect2 = st.rect
		var placed := 0
		for i in 40:
			if placed >= 10:
				break
			var p := r.position + Vector2(rng.randf() * r.size.x, rng.randf() * r.size.y)
			var g := Kit.gy(sp, p.x, p.y)
			if g < -0.86:                      # under the water line: no candle
				continue
			k.candle_cluster(Vector3(p.x, g, p.y), rng.randi_range(3, 5), 0.2, rng)
			placed += 1
		if placed > 0:
			var c := r.get_center()
			Kit.omni(node, Vector3(c.x, Kit.gy(sp, c.x, c.y) + 1.2, c.y), Color(1.0, 0.6, 0.3), 1.1, 7.0)
	k.commit(node, "CandleBody")


# --- the sky -------------------------------------------------------------------------------------------

static func target_calm() -> float:
	var c := 0.0
	for id: String in CALM:
		if Travel.bosses_slain.has(id):
			c += float(CALM[id])
	return clampf(c, 0.0, 1.0)


static func sky_material(root: Node) -> ShaderMaterial:
	var kept: Object = _kept(_host, &"sky") if is_instance_valid(_host) else null
	return kept as ShaderMaterial if kept != null else _find_sky(root)


static func _find_sky(root: Node) -> ShaderMaterial:
	for n in root.get_tree().root.find_children("*", "WorldEnvironment", true, false):
		var env := (n as WorldEnvironment).environment
		if env and env.sky and env.sky.sky_material is ShaderMaterial:
			var m := env.sky.sky_material as ShaderMaterial
			if m.shader and String(m.shader.resource_path).ends_with("vortex.gdshader"):
				return m
	return null


static func _sky(root: Node, animate: bool) -> void:
	var m := sky_material(root)
	if m == null:
		return
	var key := m.get_instance_id()
	if not _sky_base.has(key):
		var b := {}
		for p: String in SKY_KEYS:
			var v: Variant = m.get_shader_parameter(p)
			if v == null:
				v = RenderingServer.shader_get_parameter_default(m.shader.get_rid(), p)
			b[p] = v
		_sky_base[key] = b
	var to := target_calm()
	if animate and absf(to - calm) > 0.01 and _host and _host.is_inside_tree():
		var tw := _host.create_tween()
		# the last calm (the Warden) stops the spin under the ending's first lines (story.gd)
		tw.tween_method(func(c: float) -> void: _set_sky(m, c), calm, to, 9.0 if to >= 0.99 else 18.0).set_trans(Tween.TRANS_SINE)
	else:
		_set_sky(m, to)


static func _set_sky(m: ShaderMaterial, c: float) -> void:
	calm = c
	var b: Dictionary = _sky_base.get(m.get_instance_id(), {})
	if b.is_empty():
		return
	if b.spin_speed != null:
		# 1 - 0.82c for the first two calms; the Warden's last 0.6 takes it the rest of the way to
		# still: "The sky stops turning." (r30 story). The shader's angle is sky_time * spin_speed,
		# so spin_phase absorbs each change: the arms ease to a stop instead of sweeping back.
		var s := float(b.spin_speed) * (1.0 - 0.82 * c) * (1.0 - smoothstep(0.4, 1.0, c))
		var was: Variant = m.get_shader_parameter("spin_speed")
		var ph: Variant = m.get_shader_parameter("spin_phase")
		if was != null:
			var t := Time.get_ticks_msec() * 0.001          # = the sky_time global (zone.gd)
			m.set_shader_parameter("spin_phase", (float(ph) if ph != null else 0.0) + t * (float(was) - s))
		m.set_shader_parameter("spin_speed", s)
	if b.twist != null:
		m.set_shader_parameter("twist", float(b.twist) - 1.6 * c)
	if b.intensity != null:
		m.set_shader_parameter("intensity", float(b.intensity) * (1.0 - 0.28 * c))
	if b.col_hex != null:
		var h: Variant = b.col_hex
		if h is Vector3:
			m.set_shader_parameter("col_hex", (h as Vector3) * (1.0 - 0.6 * c))
		elif h is Color:
			m.set_shader_parameter("col_hex", (h as Color) * (1.0 - 0.6 * c))


# --- seal marks ---------------------------------------------------------------------------------------

static func seal_marks(root: Node, host: Node3D, animate: bool) -> void:
	if root == null or not root.is_inside_tree():
		return
	for n in root.get_tree().get_nodes_in_group(&"ward_seal"):
		var s := n as Node3D
		if s == null or s.has_meta("secrets_marked") or not s.has_method("is_open") or not bool(s.call("is_open")):
			continue
		s.set_meta("secrets_marked", true)
		var sid := String(s.get("seal_id"))
		State.mark("marks", sid, false)
		_mark(s, String(s.get("look")), Vector2(s.get("size")), animate)


## The reveals' pieces (the three seal marks, a fen candle cluster, the withered hedge's material) under `host` at `at`,
## every part at instance transparency `fade`, as a reveal fades them in (zz/perf_moments.gd "fades" measures that first
## blended draw: 10 Dec, no draw compile and no frame over 10.5 ms at 4K, so the loading cover does not show it).
static func sample(host: Node3D, at: Vector3, fade: float) -> Node3D:
	var node := Node3D.new()
	node.name = "RevealSample"
	host.add_child(node)
	node.global_position = at
	for look: String in ["bone", "thorn", "light"]:
		_mark(node, look, Vector2(1.0, 1.0), false)
	var k := OssKit.new()
	k.keep_lanes = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 1340
	k.candle_cluster(at, 4, 0.2, rng)
	k.commit(node, "CandleBody")
	var hedge := host.get_tree().root.find_child("Brambles", true, false) as MeshInstance3D
	if hedge != null and hedge.material_override is StandardMaterial3D:
		var dead := hedge.material_override.duplicate() as StandardMaterial3D
		dead.emission_enabled = false
		var box := MeshInstance3D.new()
		box.mesh = BoxMesh.new()
		box.material_override = dead
		node.add_child(box)
	for c in node.find_children("*", "GeometryInstance3D", true, false):
		(c as GeometryInstance3D).transparency = fade
	return node


static func _mark(seal: Node3D, look: String, size: Vector2, animate: bool) -> void:
	var node := Node3D.new()
	node.name = "SealMark"
	seal.add_child(node)            # rides with the seal (the Ossuary's streams in and out)
	node.top_level = true
	node.global_transform = Transform3D(seal.global_basis, seal.global_position)
	var q := QuadMesh.new()
	q.size = Vector2(size.x + 2.6, size.x + 2.6)
	q.orientation = PlaneMesh.FACE_Y
	var ring := MeshInstance3D.new()
	ring.mesh = q
	ring.material_override = Kit.shader_mat("scorch")
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tint := {"bone": Color(0.85, 0.75, 0.55), "thorn": Color(0.7, 0.15, 0.12), "light": Color(0.55, 0.45, 1.0)}.get(look, Color(0.6, 0.5, 1.0)) as Color
	ring.set_instance_shader_parameter(&"tint", tint)
	ring.set_instance_shader_parameter(&"glow", 0.35 if look == "light" else 0.18)
	node.add_child(ring)
	ring.position = Vector3(0, 0.035, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(seal.global_position.x * 13.0 + seal.global_position.z * 7.0))
	var k := OssKit.new()
	k.keep_lanes = false
	match look:
		"bone":
			for i in 7:
				var p := Vector3(rng.randf_range(-size.x * 0.6, size.x * 0.6), 0.05, rng.randf_range(-1.2, 1.2))
				k.bone(seal.global_transform * p, Basis(Vector3.UP, rng.randf() * TAU).rotated(Vector3.FORWARD, PI * 0.5), 0, false)
			for i in 3:
				var p2 := Vector3(rng.randf_range(-size.x * 0.5, size.x * 0.5), 0.05, rng.randf_range(-0.8, 0.8))
				k.box("iron", seal.global_transform * p2, Vector3(rng.randf_range(0.6, 1.4), 0.07, 0.06), seal.global_basis.rotated(Vector3.UP, rng.randf_range(-0.6, 0.6)), false)
		"thorn":
			var cm := CreatureMesh.new(13)
			for i in 9:
				var a := rng.randf() * TAU
				var o := Vector3(rng.randf_range(-size.x * 0.6, size.x * 0.6), 0.06, rng.randf_range(-1.4, 1.4))
				var pts := PackedVector3Array()
				var rad := PackedFloat32Array()
				for qq in 5:
					var t := float(qq) / 4.0
					pts.append(o + Vector3(cos(a) * t * 1.6, 0.05 + sin(t * 3.0) * 0.08, sin(a) * t * 1.6 + sin(t * 6.0) * 0.2))
					rad.append(lerpf(0.06, 0.02, t))
				cm.tube(pts, rad, 5, Color(0.3, 0.26, 0.22), 0.0, 0.2)
			var tm := MeshInstance3D.new()
			tm.mesh = cm.commit()
			tm.material_override = Kit.mat("thorn_dead")
			node.add_child(tm)
		"light":
			for i in 12:
				var p3 := Vector3(rng.randf_range(-size.x * 0.6, size.x * 0.6), 0.05, rng.randf_range(-1.5, 1.5))
				k.box("slate", seal.global_transform * p3, Vector3(rng.randf_range(0.1, 0.35), 0.04, rng.randf_range(0.06, 0.2)), Basis(Vector3.UP, rng.randf() * TAU), false, 0.6)
			var shards := Node3D.new()
			node.add_child(shards)
			for i in 6:
				var p4 := Vector3(rng.randf_range(-size.x * 0.5, size.x * 0.5), 0.06, rng.randf_range(-1.0, 1.0))
				var sm := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.05, 0.02, rng.randf_range(0.15, 0.4))
				sm.mesh = bm
				sm.material_override = Kit.mat("rune_lit")
				sm.transparency = 0.55
				shards.add_child(sm)
				sm.global_transform = Transform3D(Basis(Vector3.UP, rng.randf() * TAU), seal.global_transform * p4)
	var tmp := Node3D.new()
	tmp.top_level = true
	node.add_child(tmp)
	k.commit(tmp, "MarkBody")
	if animate:
		for c in node.find_children("*", "GeometryInstance3D", true, false):
			var gi := c as GeometryInstance3D
			var t0 := gi.transparency
			gi.transparency = 1.0
			gi.create_tween().tween_property(gi, "transparency", t0, 3.0)
