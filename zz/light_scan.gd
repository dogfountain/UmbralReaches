extends Node
## Every light in the world, judged (Luke, 22 Nov: "scan all light sources in the world and ensure they are working, make sense,
## optimised, and correctly light up areas"). Boots the night headless, waits for the Realm, then for each Light3D (the Vfx's
## transient pool and the wanderer's own lights left out) writes a TSV row and flags:
##   DEAD      energy or range nil (hidden lights are counted apart: an unlit brazier's light waits for its fire)
##   BURIED    its centre under the terrain with no room round it (a cave's or a hall's light has open air round it)
##   WALLED    every ray out of it is stopped within WALL m: it lights the inside of its own housing
##   NOTHING   no surface within its range in any direction: it lights the air
##   NOSOURCE  no flame, lamp, glass, glow or emissive mesh within SOURCE_R m: a glow with nothing giving it
##   DUPLICATE another light within DUP_R m, of a like colour: two lights for one source
##   SHADOW    casts shadows with a range under SHADOW_MIN_R m or energy under 0.3: the shadow costs a pass and shows nothing
##   NOFADE    a positional light with no distance fade and a range over 4 m: drawn at any distance
##   HUGE      an omni or spot whose range passes HUGE_R m
##   CROWD     more than CROWD lights overlap its centre (the clustered renderer's cost, and a flat look)
## Run:  godot --headless --path . res://zz/light_scan.tscn -- [--out=<tsv>] [--verbose]
const WALL := 0.15
const SOURCE_R := 1.2
const DUP_R := 0.35
const SHADOW_MIN_R := 3.0
const HUGE_R := 40.0
const CROWD := 8
const SOURCE_WORDS := ["flame", "fire", "candle", "lamp", "lantern", "torch", "glow", "window", "glass", "ember", "coal", "brazier", "wick",
	"crystal", "lava", "beacon", "sconce", "chandelier", "hearth", "forge", "kiln", "light", "shaft", "orb", "rune", "wisp", "eye", "moon", "star"]
const Footing := preload("res://core/world/footing.gd")

var main: Node
var t := 0
var out_path := "/tmp/light_scan.tsv"
var verbose := false
var space: PhysicsDirectSpaceState3D
var dirs: Array[Vector3] = []
var emissive := {}                     ## Material -> bool
var src_pts := PackedVector3Array()    ## world centres of the meshes that read as a light's source


func _ready() -> void:
	Travel._busy = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_path = a.trim_prefix("--out=")
		elif a == "--verbose":
			verbose = true
	for x in [-1, 0, 1]:
		for y in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				if x != 0 or y != 0 or z != 0:
					dirs.append(Vector3(x, y, z).normalized())
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func _process(delta: float) -> void:
	Phys.drive(_frame_step, delta)


func _frame_step(_d: float) -> void:
	t += 1
	if t > 60 * 400:
		print("LIGHTSCAN FAIL the Realm never finished building")
		get_tree().quit(1)
		return
	if not main.has_meta("realm_done") or t < 300:
		return
	set_process(false)
	get_tree().quit(run())


func _is_emissive(m: Material) -> bool:
	if m == null:
		return false
	if emissive.has(m):
		return emissive[m]
	var e := false
	if m is BaseMaterial3D:
		var bm := m as BaseMaterial3D
		e = bm.emission_enabled or bm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
	elif m is ShaderMaterial and (m as ShaderMaterial).shader != null:
		var code := (m as ShaderMaterial).shader.code
		e = code.contains("EMISSION") or code.contains("unshaded")
	emissive[m] = e
	return e


func _sources() -> void:
	for n in main.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree():
			continue
		var nm := String(g.name).to_lower()
		var hit := false
		for w: String in SOURCE_WORDS:
			if nm.contains(w):
				hit = true
				break
		if not hit and g is MeshInstance3D and (g as MeshInstance3D).mesh != null:
			var mi := g as MeshInstance3D
			if _is_emissive(mi.material_override):
				hit = true
			else:
				for s in mini(mi.mesh.get_surface_count(), 4):
					if _is_emissive(mi.get_active_material(s)):
						hit = true
						break
		if not hit and g is GPUParticles3D:
			hit = true
		if not hit:
			continue
		if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
			var mm := (g as MultiMeshInstance3D).multimesh
			var cnt := mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
			if mm.transform_format == MultiMesh.TRANSFORM_3D and cnt <= 4000:
				for i in cnt:
					src_pts.append(g.global_transform * mm.get_instance_transform(i).origin)
				continue
		var bb := g.get_aabb()
		src_pts.append(g.global_transform * bb.get_center())
		if bb.size.length() > 2.0 and g is MeshInstance3D and (g as MeshInstance3D).mesh != null:
			# a big glowing piece (a kit's merged flames, a window wall, a lava sheet): its vertices, one per 0.5 m cell
			var mi := g as MeshInstance3D
			var cells := {}
			for sfc in mi.mesh.get_surface_count():
				if not (hit and (_is_emissive(mi.get_active_material(sfc)) or _named_source(mi))):
					continue
				var arr := mi.mesh.surface_get_arrays(sfc)
				if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null:
					continue
				for v: Vector3 in (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array):
					var w := mi.global_transform * v
					var key := Vector3i((w * 2.0).floor())
					if not cells.has(key):
						cells[key] = true
						src_pts.append(w)


func _named_source(g: Node) -> bool:
	var nm := String(g.name).to_lower()
	for w: String in SOURCE_WORDS:
		if nm.contains(w):
			return true
	return false


var _src_grid := {}                    ## Vector3i cell (SOURCE_R) -> Array of points


func _near_source(p: Vector3) -> bool:
	if _src_grid.is_empty():
		for q in src_pts:
			var k := Vector3i((q / SOURCE_R).floor())
			if not _src_grid.has(k):
				_src_grid[k] = []
			(_src_grid[k] as Array).append(q)
	var c := Vector3i((p / SOURCE_R).floor())
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for q: Vector3 in _src_grid.get(c + Vector3i(dx, dy, dz), []):
					if q.distance_squared_to(p) < SOURCE_R * SOURCE_R:
						return true
	return false


func run() -> int:
	var t0 := Time.get_ticks_msec()
	space = (main as Node3D).get_world_3d().direct_space_state
	_sources()
	var lights: Array[Light3D] = []
	var hidden := {}
	for n in main.find_children("*", "Light3D", true, false):
		var l := n as Light3D
		var path := String(main.get_path_to(l))
		if path.begins_with("Player") or path.contains("/Player/") or path.contains("VfxPool") or path.contains("Vfx/"):
			continue
		if l is DirectionalLight3D:
			print("LIGHTSCAN sun/moon %s energy %.2f shadow %s" % [path, l.light_energy, l.shadow_enabled])
			continue
		if not l.is_visible_in_tree():
			var k := _parent_kind(l)
			hidden[k] = int(hidden.get(k, 0)) + 1
			continue
		lights.append(l)
	var flags := {}
	var rows: PackedStringArray = ["flags\tclass\tpath\tx\ty\tz\tenergy\trange\tatten\tcolor\tshadow\tfade\tlit_rays\tcrowd\tparent_kind"]
	var lines: Array = []
	for l in lights:
		var p := l.global_position
		var rng := _range(l)
		var f: Array[String] = []
		if l.light_energy <= 0.01 or rng <= 0.1:
			f.append("DEAD")
		var g := Footing.terrain_y(space, p.x, p.z, NAN)
		var walled := 0
		var lit := 0
		for d in dirs:
			var q := PhysicsRayQueryParameters3D.create(p, p + d * maxf(rng, 0.2), Layers.WORLD)
			var h := space.intersect_ray(q)
			if h.is_empty():
				continue
			var dist := (h.position as Vector3).distance_to(p)
			if dist < WALL:
				walled += 1
			else:
				lit += 1
		# under the land is fine in a cave, a hall or a cellar: buried is inside a solid, or under the land with no room round it
		if not is_nan(g) and p.y < g - 0.05 and lit == 0:
			f.append("BURIED")
		if walled == dirs.size():
			f.append("WALLED")
		elif lit == 0 and walled == 0:
			# the terrain has its own body but no other ray hit: also try straight down to the ground
			if is_nan(g) or p.y - g > rng:
				f.append("NOTHING")
		if not _near_source(p):
			f.append("NOSOURCE")
		if l.shadow_enabled and (rng < SHADOW_MIN_R or l.light_energy < 0.3):
			f.append("SHADOW")
		if not l.distance_fade_enabled and rng > 4.0:
			f.append("NOFADE")
		if rng > HUGE_R:
			f.append("HUGE")
		var crowd := 0
		for o in lights:
			if o != l and o.global_position.distance_to(p) < _range(o):
				crowd += 1
				if o.global_position.distance_to(p) < DUP_R and _like(o.light_color, l.light_color) and o.get_instance_id() < l.get_instance_id():
					if not f.has("DUPLICATE"):
						f.append("DUPLICATE")
		if crowd > CROWD:
			f.append("CROWD")
		for x in f:
			flags[x] = int(flags.get(x, 0)) + 1
		var path := String(main.get_path_to(l))
		var cls := String(l.get_meta(&"light_class", l.get_meta(&"illum", "")))
		var fade := "%.0f+%.0f" % [l.distance_fade_begin, l.distance_fade_length] if l.distance_fade_enabled else "-"
		rows.append("%s\t%s\t%s\t%.1f\t%.1f\t%.1f\t%.2f\t%.1f\t%.2f\t%s\t%s\t%s\t%d\t%d\t%s" % [",".join(f), cls, path, p.x, p.y, p.z, l.light_energy,
			rng, _atten(l), l.light_color.to_html(false), l.shadow_enabled, fade, lit, crowd, _parent_kind(l)])
		if not f.is_empty():
			lines.append([f, "%-36s %s (%.1f, %.1f, %.1f) e%.2f r%.1f" % [",".join(f), path, p.x, p.y, p.z, l.light_energy, rng], path])
	var fo := FileAccess.open(out_path, FileAccess.WRITE)
	if fo:
		for r in rows:
			fo.store_line(r)
		fo.close()
	if verbose:
		for ln: Array in lines:
			print("LIGHTSCAN ", ln[1])
	# per issue, per parent kind: where the problems live
	var by := {}
	for ln: Array in lines:
		for x: String in ln[0]:
			var k := x + "  " + "/".join(String(ln[2]).split("/").slice(0, 3))
			by[k] = int(by.get(k, 0)) + 1
	var keys := by.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return int(by[a]) > int(by[b]))
	for k: String in keys.slice(0, 120):
		print("LIGHTSCAN by place %4d  %s" % [by[k], k])
	var shadowed := 0
	var nofade := 0
	for l in lights:
		if l.shadow_enabled:
			shadowed += 1
	print("LIGHTSCAN hidden (waiting for their fire or switch) %s" % [hidden])
	print("LIGHTSCAN %d lights shown (%d cast shadows), flags %s, %d source meshes, %d ms -> %s" % [lights.size(), shadowed, flags, src_pts.size(),
		Time.get_ticks_msec() - t0, out_path])
	return 0


func _range(l: Light3D) -> float:
	if l is OmniLight3D:
		return (l as OmniLight3D).omni_range
	if l is SpotLight3D:
		return (l as SpotLight3D).spot_range
	return 0.0


func _atten(l: Light3D) -> float:
	if l is OmniLight3D:
		return (l as OmniLight3D).omni_attenuation
	if l is SpotLight3D:
		return (l as SpotLight3D).spot_attenuation
	return 0.0


func _like(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.3


## What a light belongs to: the first ancestor with a script, else its parent's name.
func _parent_kind(l: Node) -> String:
	var p := l.get_parent()
	while p != null and p != main:
		var s := p.get_script() as Script
		if s != null and s.resource_path != "":
			return s.resource_path.get_file().get_basename()
		p = p.get_parent()
	return String(l.get_parent().name)
