extends "res://tools/tour/tour_shot.gd"
## Review-only (shots/ is gitignored): tour_shot's four eye-height views for a list of places (--only=126,98,...), and for
## --probe=<place>:<ESWN>,... every drawn thing whose box the view's centre ray crosses (name, class, material), printed as PROBE.

var _only: Array[int] = []
var _henge := false
var _tornado := false
var _wdbg: PackedStringArray = []      ## --wdbg=96:N;183:E;wye:...: each view three times, the water's dbg_view 0, 1, 2
var _keyspec := {}
var _dbg_at := {}                     ## shot -> dbg_view
var _dbg_done := -1
var _torn_at := -1                    ## the shot the weather's tornado is forced at (it stands 230 m ahead of the camera)
var _near: Array[int] = []            ## places whose drawn things within 8 m of the centre are printed (NEAR)
var _switch := -1                     ## the first "after" shot of the henge pair (the old shaft cards are shown before it)
var _clones: Array[Node] = []
var _new_code := ""
const OLD_SHAFT := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
instance uniform float strength = 1.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	float across = sin(UV.x * 3.14159);
	float along = smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.55, UV.y);
	float facing = abs(dot(NORMAL, VIEW));
	float dust = 0.75 + 0.25 * n(vec2(UV.x * 9.0, UV.y * 4.0 - TIME * 0.08));
	float a = across * across * along * facing * dust * 0.1 * strength;
	ALBEDO = vec3(0.55, 0.72, 1.0) * a;
}
"""
## the henge's moon shafts (secrets/reactivity.gd SHAFTS) seen across the floor: [eye xz, target xz]
const HENGE_VIEWS := [[Vector2(-112.0, -48.0), Vector2(-130.0, -57.0)], [Vector2(-146.0, -40.0), Vector2(-132.0, -57.0)], [Vector2(-125.0, -70.0), Vector2(-129.0, -52.0)]]
var _probes := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			for s in a.trim_prefix("--only=").split(","):
				_only.append(int(s))
		elif a.begins_with("--near="):
			for s2 in a.trim_prefix("--near=").split(","):
				_near.append(int(s2))
		elif a.begins_with("--wdbg="):
			_wdbg = a.trim_prefix("--wdbg=").split(";")
		elif a == "--tornado":
			_tornado = true
		elif a == "--henge":
			_henge = true
		elif a.begins_with("--probe="):
			for s in a.trim_prefix("--probe=").split(","):
				var b := s.split(":")
				var key := b[0] + ":" + b[1]
				if not _probes.has(key):
					_probes[key] = []
				(_probes[key] as Array).append(Vector2(float(b[2]) if b.size() > 2 else 0.0, float(b[3]) if b.size() > 3 else 0.0))
	super._ready()


func _make() -> void:
	var places: Array = JSON.parse_string(FileAccess.get_file_as_string(PLACES))
	specs = PackedStringArray()
	var mp := FileAccess.open("res://shots/tour/map_%s.txt" % tag, FileAccess.WRITE)
	specs.append("eye:0:1.7:40:0:1.5:30")
	mp.store_line("0\t-1\tthrow\t-")
	var space := p.get_world_3d().direct_space_state
	for i: int in _only:
		var pl: Dictionary = places[i]
		var c := Vector2(float(pl.x), float(pl.z))
		var gc := _gy(c.x, c.y)
		var cy = pl.get("y")
		var under := cy != null and typeof(cy) == TYPE_FLOAT and not is_nan(float(cy)) and float(cy) < gc - 4.0
		var base := float(cy) if under else gc
		var tgt := Vector3(c.x, base + 1.6, c.y)
		for k in 4:
			var dir := Vector2.from_angle(PI * 0.5 * k)
			var eye := Vector3.ZERO
			var picked := false
			for d: float in ([6.0, 8.0, 4.5, 10.0] if under else [11.0, 9.0, 13.0, 15.0, 8.0, 6.0]):
				var e2 := c + dir * d
				var ey := base + 1.5 if under else _gy(e2.x, e2.y) + 1.5
				if not under and absf(ey - 1.5 - gc) > 3.5:
					continue
				var e := Vector3(e2.x, ey, e2.y)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(e, tgt))
				var roof := space.intersect_ray(PhysicsRayQueryParameters3D.create(e, e + Vector3.UP * 8.0))
				if not under and not roof.is_empty():
					continue
				if hit.is_empty() or e.distance_to(hit.position) > 0.55 * e.distance_to(tgt):
					eye = e
					picked = true
					break
			if not picked:
				var e2 := c + dir * 11.0
				eye = Vector3(e2.x, (base if under else _gy(e2.x, e2.y)) + 1.5, e2.y)
			specs.append("wye:%.2f:%.2f:%.2f:%.2f:%.2f:%.2f" % [eye.x, eye.y, eye.z, tgt.x, tgt.y, tgt.z])
			mp.store_line("%d\t%d\t%s\t%s" % [specs.size() - 1, i, "ESWN"[k], pl.name])
			var key := "%d:%s" % [i, "ESWN"[k]]
			_keyspec[key] = specs[specs.size() - 1]
			if _probes.has(key):
				for off: Vector2 in _probes[key]:
					var fwd := (tgt - eye).normalized()
					var bs := Basis.looking_at(fwd, Vector3.UP)
					var d2 := (bs * Basis(Vector3.UP, deg_to_rad(-off.x)) * Basis(Vector3.RIGHT, deg_to_rad(off.y))) * Vector3.FORWARD
					_dump("%s:%d:%d" % [key, int(off.x), int(off.y)], eye, eye + d2 * 10.0)
				_lights(key, eye)
	for i: int in _near:
		var pl: Dictionary = places[i]
		var c := Vector3(float(pl.x), _gy(float(pl.x), float(pl.z)), float(pl.z))
		for n in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
			var gi := n as GeometryInstance3D
			var box := gi.global_transform * gi.get_aabb()
			if box.size.length() < 60.0 and box.grow(8.0).has_point(c):
				var mat: Material = gi.material_override
				if mat == null and gi is MeshInstance3D and (gi as MeshInstance3D).mesh != null and (gi as MeshInstance3D).mesh.get_surface_count() > 0:
					mat = (gi as MeshInstance3D).get_active_material(0)
				print("NEAR %d %s vis %s box %s at %s mat %s" % [i, gi.get_path(), gi.is_visible_in_tree(), box.size, box.position, _mat_s(mat)])
		for d in (load("res://core/world/static_draws.gd") as GDScript).call("draws_in", get_tree().root, "*"):
			var m2: Mesh = d.mesh
			if m2 == null:
				continue
			var box2: AABB = d.global_transform * m2.get_aabb()
			if box2.size.length() < 80.0 and box2.grow(10.0).has_point(c):
				print("NEAR_DRAW %d %s vis %s box %s at %s" % [i, d.name, d.is_visible_in_tree(), box2.size, box2.position])
	if _henge:
		_henge_pair(mp)
	for wd: String in _wdbg:
		var sp: String = _keyspec.get(wd, wd)
		for dv in 4:
			_dbg_at[specs.size()] = dv
			specs.append(sp)
			mp.store_line("%d\t-4\t%s\twater dbg %d" % [specs.size() - 1, wd, dv])
	if _tornado:
		_torn_at = specs.size()
		for v: String in ["eye:20.0:1.6:330.0:20.0:30.0:150.0", "eye:20.0:1.6:330.0:60.0:40.0:150.0"]:
			specs.append(v)
			mp.store_line("%d\t-3\ttornado\tthe weather's funnel" % (specs.size() - 1))
	mp.close()


## The Thornwarden slain (the shafts come through the opened canopy), the henge's views twice: first with the old crossed cards and
## their shader (a stand-in for before 1 Dec), then the new single camera-turned card.
func _henge_pair(mp: FileAccess) -> void:
	var R = load("res://core/life/secrets/reactivity.gd")
	R.apply(main, R._host, "thornwarden", false)
	var mat := (load("res://core/life/secrets/kit.gd") as GDScript).call("shader_mat", "shaft") as ShaderMaterial
	_new_code = mat.shader.code
	mat.shader.code = OLD_SHAFT
	for sh in get_tree().root.find_children("MoonShafts", "Node3D", true, false):
		if not (sh as Node3D).is_visible_in_tree():
			continue
		for c in sh.get_children():
			if c is MeshInstance3D:
				for k in [1, 2]:
					var d := (c as MeshInstance3D).duplicate() as MeshInstance3D
					sh.add_child(d)
					var b := (c as MeshInstance3D).global_basis
					d.global_transform = Transform3D(Basis(b.y.normalized(), PI / 3.0 * k) * b, (c as Node3D).global_position)
					d.set_instance_shader_parameter(&"strength", 1.0)
					_clones.append(d)
	for pass_i in 2:
		if pass_i == 1:
			_switch = specs.size()
		for v: Array in HENGE_VIEWS:
			var e: Vector2 = v[0]
			var t2: Vector2 = v[1]
			specs.append("eye:%.1f:1.6:%.1f:%.1f:6.0:%.1f" % [e.x, e.y, t2.x, t2.y])
			mp.store_line("%d\t-2\t%s\tThorn Henge shafts" % [specs.size() - 1, "before" if pass_i == 0 else "after"])
	print("FIX_HENGE clones %d switch at %d" % [_clones.size(), _switch])


func _process(delta: float) -> void:
	if _dbg_at.has(shot) and _dbg_done != shot:
		_dbg_done = shot
		var nw := 0
		for n in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
			var mats: Array = [(n as GeometryInstance3D).material_override]
			if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
				for si in (n as MeshInstance3D).mesh.get_surface_count():
					mats.append((n as MeshInstance3D).get_active_material(si))
			for m in mats:
				if m is ShaderMaterial and (m as ShaderMaterial).shader != null and "realm_water" in (m as ShaderMaterial).shader.resource_path:
					(m as ShaderMaterial).set_shader_parameter("dbg_view", int(_dbg_at[shot]))
					nw += 1
					if shot == _dbg_at.keys()[0]:
						print("FIX_WMESH %s" % n.get_path())
		print("FIX_WDBG shot %d dbg %d mats %d" % [shot, int(_dbg_at[shot]), nw])
	if _torn_at >= 0 and shot >= _torn_at and phase == "stream" and cam != null and cam.current:
		var w := _weather()
		var d: Node = w.get("director") as Node if w != null else null
		if d != null:
			d.call("clear_events")
			var ev: Dictionary = d.call("force", "tornado")
			print("FIX_TORNADO forced %s" % [ev.get("id", "?")])
		_torn_at = -1
	if _switch >= 0 and shot >= _switch:
		for c in _clones:
			c.queue_free()
		_clones.clear()
		var mat := (load("res://core/life/secrets/kit.gd") as GDScript).call("shader_mat", "shaft") as ShaderMaterial
		mat.shader.code = _new_code
		_switch = -1
		print("FIX_HENGE switched to the new shafts")
	super._process(delta)


func _mat_s(m: Material) -> String:
	if m == null:
		return "-"
	if m is ShaderMaterial:
		var sh := (m as ShaderMaterial).shader
		return "Shader(%s)" % (sh.resource_path if sh != null else "?")
	if m is StandardMaterial3D:
		var s := m as StandardMaterial3D
		return "Std(tex %s rough %.2f metal %.2f tri %s col %s)" % [s.albedo_texture.resource_path.get_file() if s.albedo_texture else "-", s.roughness, s.metallic, s.uv1_triplanar, s.albedo_color]
	return m.get_class()


## Every GeometryInstance3D whose world box the ray eye -> past the target crosses (boxes under 400 m), nearest first.
func _dump(key: String, eye: Vector3, tgt: Vector3) -> void:
	var dir := (tgt - eye).normalized()
	var to := eye + dir * 1500.0
	var hits: Array = []
	for n in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		if not gi.is_visible_in_tree():
			continue
		var box := gi.global_transform * gi.get_aabb()
		if box.size.length() > 1500.0:
			continue
		var at: Variant = box.intersects_segment(eye, to)
		if at == null and not box.has_point(eye):
			continue
		var d := 0.0 if at == null else eye.distance_to(at as Vector3)
		var mat: Material = gi.material_override
		if mat == null and gi is MeshInstance3D and (gi as MeshInstance3D).mesh != null and (gi as MeshInstance3D).mesh.get_surface_count() > 0:
			mat = (gi as MeshInstance3D).get_active_material(0)
		hits.append([d, "%s %s box %s mat %s" % [gi.get_path(), gi.get_class(), box.size, _mat_s(mat)]])
	hits.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	print("PROBE %s eye %s tgt %s: %d" % [key, eye, tgt, hits.size()])
	for h: Array in hits.slice(0, 40):
		print("PROBE %s %6.1f %s" % [key, h[0], h[1]])


## Lights within 100 m of the eye that light the fog (the froxels end at 50 m: past that a light fills its column to the sky).
func _lights(key: String, eye: Vector3) -> void:
	for n in get_tree().root.find_children("*", "Light3D", true, false):
		var l := n as Light3D
		if l is DirectionalLight3D or not l.is_visible_in_tree():
			continue
		var d := eye.distance_to(l.global_position)
		if d < 100.0 and l.light_volumetric_fog_energy > 0.0:
			print("PROBE_LIGHT %s %5.1f %s energy %.2f fog %.2f fade %s %.0f+%.0f" % [key, d, l.get_path(), l.light_energy, l.light_volumetric_fog_energy, l.distance_fade_enabled, l.distance_fade_begin, l.distance_fade_length])
