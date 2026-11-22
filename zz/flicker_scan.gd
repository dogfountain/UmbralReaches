extends Node
## Flicker (z-fighting) over the whole world. Boots the night headless, waits for the Realm, then takes every triangle of every
## still mesh, MultiMesh instance and the terrain (vegetation, characters, water and see-through effects left out) and finds the
## surfaces that lie in one plane, facing the same way, and overlap: two floors laid one on the other, a slab flush with the
## ground, a face doubled inside one mesh, a prop placed twice on one spot. The depth buffer cannot order such faces, so they
## shimmer as the camera moves (Luke, 22 Nov: "Fix all flickering on all props and models/assets").
## Triangles of at least AREA_MIN m² are binned by plane (normal to ~2.4 degrees, offset to D_BIN m); within a bin and its
## neighbour, pairs closer than D_EPS and overlapping by OVERLAP_MIN m² are a flicker. Pairs are summed per source pair.
## Run:  godot --headless --path . res://zz/flicker_scan.tscn -- [--out=<tsv>] [--top=80] [--only=<path part>]
## Exit 1 when any flicker is found.
const AREA_MIN := 0.03
const D_BIN := 0.008
const D_EPS := 0.008
const N_Q := 24.0
const N_DOT := 0.9991                  ## cos 2.4 degrees
const OVERLAP_MIN := 0.004
const CELL := 2.0
const SKIP_ROOTS := ["Wildlife", "NightLife", "Progression", "Wayfarers"]
const SKIP_NAMES := ["water", "river", "lava", "sky", "mist", "fog", "cloud", "star", "moon", "plume", "beacon", "shaft", "decal",
	"glow", "ripple", "foam", "smoke", "flame", "spark", "ember", "godray", "healthbar", "pip", "haze", "spray", "shadowblob"]
const FLORA_NAMES := ["grass", "fern", "blade", "pebble", "moss", "leaf", "flower", "reed", "weed", "bloom", "bud", "clover", "litter", "flora_"]
const FLORA_KEEP := ["stone", "log", "stump", "rock", "boulder", "slag", "rubble", "cairn"]

var main: Node
var t := 0
var out_path := "/tmp/flicker_scan.tsv"
var top := 80
var only := ""
var srcs: PackedStringArray = []           ## source index -> name
var src_res: PackedStringArray = []        ## source index -> mesh resource (a glb part's path, or "")
var tri_src := PackedInt32Array()
var tri_v := PackedVector3Array()          ## 3 per triangle, world
var tri_n := PackedVector3Array()
var tri_d := PackedFloat32Array()
var bins := {}                             ## Vector4i -> Array of triangles (an Array: a packed array in a dictionary is copied on read)
var _mat_skip := {}                        ## Material -> 0 keep, 1 skip (see-through), 2 two-sided
var skipped := {}


func _ready() -> void:
	Travel._busy = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_path = a.trim_prefix("--out=")
		elif a.begins_with("--top="):
			top = int(a.trim_prefix("--top="))
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=")
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func _process(_d: float) -> void:
	t += 1
	if t > 60 * 400:
		print("FLICKER FAIL the Realm never finished building")
		get_tree().quit(1)
		return
	if not main.has_meta("realm_done") or t < 240:
		return
	set_process(false)
	get_tree().quit(run())


func run() -> int:
	var t0 := Time.get_ticks_msec()
	_walk()
	var t1 := Time.get_ticks_msec()
	var pairs := _pairs()
	var rows: Array = pairs.values()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.area) > float(b.area))
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f:
		f.store_line("area\ttris\tx\ty\tz\tsource_a\tres_a\tsource_b\tres_b")
		for r: Dictionary in rows:
			var c: Vector3 = r.at
			f.store_line("%.3f\t%d\t%.1f\t%.1f\t%.1f\t%s\t%s\t%s\t%s" % [r.area, r.n, c.x, c.y, c.z, srcs[r.a], src_res[r.a], srcs[r.b], src_res[r.b]])
		f.close()
	var by_root := {}
	for r: Dictionary in rows:
		var k := _root_of(srcs[r.a]) + (" + " + _root_of(srcs[r.b]) if _root_of(srcs[r.b]) != _root_of(srcs[r.a]) else "")
		by_root[k] = int(by_root.get(k, 0)) + 1
	for i in mini(top, rows.size()):
		var r: Dictionary = rows[i]
		var c: Vector3 = r.at
		print("FLICKER %6.2f m2 at (%.1f, %.1f, %.1f)  %s  <>  %s%s" % [r.area, c.x, c.y, c.z, srcs[r.a], "itself" if r.a == r.b else srcs[r.b],
			"" if src_res[r.a] == "" else "  [" + src_res[r.a].get_file() + ("" if src_res[r.b] == src_res[r.a] or src_res[r.b] == "" else " / " + src_res[r.b].get_file()) + "]"])
	var keys := by_root.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return int(by_root[a]) > int(by_root[b]))
	for k: String in keys:
		print("FLICKER by place  %4d  %s" % [by_root[k], k])
	print("FLICKER %d flickering pairs over %d sources, %d triangles in %d planes (walk %d ms, pairs %d ms) -> %s  skipped %s" % [rows.size(), srcs.size(),
		tri_src.size(), bins.size(), t1 - t0, Time.get_ticks_msec() - t1, out_path, skipped])
	print("FLICKER " + ("FAIL" if not rows.is_empty() else "PASS"))
	return 1 if not rows.is_empty() else 0


func _root_of(path: String) -> String:
	var parts := path.split("/")
	return "/".join(parts.slice(0, mini(3, parts.size() - 1))) if parts.size() > 1 else path


func _skip_node(n: Node) -> bool:
	var path := String(main.get_path_to(n))
	if path.get_slice("/", 0) in SKIP_ROOTS:
		return true
	if only != "" and not path.contains(only):
		return true
	var nm := String(n.name).to_lower()
	for k: String in SKIP_NAMES:
		if nm.contains(k):
			return true
	for k: String in FLORA_NAMES:
		if nm.begins_with(k):
			var keep := false
			for kk: String in FLORA_KEEP:
				if nm.contains(kk):
					keep = true
			if not keep:
				return true
	var p := n.get_parent()
	while p != null and p != main:
		if p is CharacterBody3D or p is RigidBody3D or p is Skeleton3D or p.is_in_group(Groups.ENEMY) or p.is_in_group(&"villager"):
			return true
		var pn := String(p.name).to_lower()
		for k: String in ["water", "lava", "fog", "mist"]:
			if pn.contains(k):
				return true
		p = p.get_parent()
	return false


## 0 an opaque face, 1 see-through (left out: it does not fight in the depth buffer), 2 opaque and two-sided.
func _mat_kind(m: Material) -> int:
	if m == null:
		return 0
	if _mat_skip.has(m):
		return _mat_skip[m]
	var k := 0
	if m is BaseMaterial3D:
		var bm := m as BaseMaterial3D
		if bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA or bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS \
				or bm.blend_mode != BaseMaterial3D.BLEND_MODE_MIX:
			k = 1
		elif bm.cull_mode == BaseMaterial3D.CULL_DISABLED:
			k = 2
	elif m is ShaderMaterial and (m as ShaderMaterial).shader != null:
		var code := (m as ShaderMaterial).shader.code
		if code.contains("blend_add") or code.contains("depth_draw_never") or code.contains("blend_mul") or code.contains("shader_type sky") \
				or code.contains("shader_type particles") or code.contains("shader_type fog") or (code.contains("ALPHA") and not code.contains("ALPHA_SCISSOR") and not code.contains("depth_prepass_alpha")):
			k = 1
		elif code.contains("cull_disabled"):
			k = 2
	_mat_skip[m] = k
	return k


func _walk() -> void:
	var stack: Array[Node] = [main]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MultiMeshInstance3D:
			var mmi := n as MultiMeshInstance3D
			if mmi.multimesh == null or mmi.multimesh.mesh == null or not mmi.is_visible_in_tree() or mmi.layers == 0:
				continue
			if mmi.multimesh.transform_format != MultiMesh.TRANSFORM_3D or _skip_node(n):
				continue
			var mm := mmi.multimesh
			var cnt := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			if cnt > 20000:
				skipped["big_mm"] = int(skipped.get("big_mm", 0)) + 1
				continue
			var name := String(main.get_path_to(mmi))
			for i in cnt:
				var ixf := mm.get_instance_transform(i)
				if ixf == Transform3D.IDENTITY:
					# headless only: SeatProps re-seats a batch into a fresh MultiMesh and the dummy renderer refuses its buffer
					# back (seat_props.gd _clone_mm), so its slots read as identity, stacked on the batch's origin. In the game
					# they stand where they were put; a placed instance is never exactly the identity.
					skipped["identity_slot"] = int(skipped.get("identity_slot", 0)) + 1
					continue
				_add_mesh(mm.mesh, mmi.global_transform * ixf, "%s[%d]" % [name, i], mmi.material_override, null)
		elif n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh == null or not mi.is_visible_in_tree() or mi.layers == 0 or mi.visibility_range_begin > 0.0:
				continue
			if _skip_node(n) or mi.skeleton != NodePath("") and mi.get_node_or_null(mi.skeleton) != null:
				continue
			_add_mesh(mi.mesh, mi.global_transform, String(main.get_path_to(mi)), mi.material_override, mi)


func _add_mesh(mesh: Mesh, xf: Transform3D, name: String, override: Material, mi: MeshInstance3D) -> void:
	var si := -1
	var det := xf.basis.determinant()
	if absf(det) < 1e-6:
		return
	for s in mesh.get_surface_count():
		if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var mat: Material = override
		if mat == null and mi != null:
			mat = mi.get_surface_override_material(s)
		if mat == null:
			mat = mesh.surface_get_material(s)
		var kind := _mat_kind(mat)
		if kind == 1:
			continue
		var arr := mesh.surface_get_arrays(s)
		if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null:
			continue
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var nt := idx.size() / 3 if not idx.is_empty() else vs.size() / 3
		for ti in nt:
			var a := xf * vs[idx[ti * 3] if not idx.is_empty() else ti * 3]
			var b := xf * vs[idx[ti * 3 + 1] if not idx.is_empty() else ti * 3 + 1]
			var c := xf * vs[idx[ti * 3 + 2] if not idx.is_empty() else ti * 3 + 2]
			if a.y < -300.0 or b.y < -300.0 or c.y < -300.0:
				continue                                    # a pool's spare parked out of the world (y -500): never seen
			var cr := (b - a).cross(c - a)
			var l := cr.length()
			if l * 0.5 < AREA_MIN:
				continue
			# Godot's front face winds clockwise: the face looks along -cross; a mirrored transform turns it
			var nrm := -cr / l if det > 0.0 else cr / l
			if si < 0:
				si = srcs.size()
				srcs.append(name)
				src_res.append(mesh.resource_path)
			_add_tri(si, a, b, c, nrm)
			if kind == 2:
				_add_tri(si, a, c, b, -nrm)


func _add_tri(si: int, a: Vector3, b: Vector3, c: Vector3, nrm: Vector3) -> void:
	var d := nrm.dot(a)
	var ti := tri_src.size()
	tri_src.append(si)
	tri_v.append(a)
	tri_v.append(b)
	tri_v.append(c)
	tri_n.append(nrm)
	tri_d.append(d)
	var key := Vector4i(roundi(nrm.x * N_Q), roundi(nrm.y * N_Q), roundi(nrm.z * N_Q), floori(d / D_BIN))
	if not bins.has(key):
		bins[key] = []
	(bins[key] as Array).append(ti)


## The plane's 2D frame for normal n.
func _frame(n: Vector3) -> Array:
	var u := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	return [u, n.cross(u)]


func _pairs() -> Dictionary:
	var out := {}
	var seen := {}
	for key: Vector4i in bins:
		var list: Array = bins[key]
		var nb: Variant = bins.get(Vector4i(key.x, key.y, key.z, key.w + 1))
		var all := list.duplicate()
		if nb is Array:
			all.append_array(nb)
		if all.size() < 2:
			continue
		# one source alone in the plane cannot fight but with itself: only check a source against itself when it has 2+ faces here
		var n0: Vector3 = tri_n[all[0]]
		var fr := _frame(n0)
		var u: Vector3 = fr[0]
		var v: Vector3 = fr[1]
		var grid := {}
		var polys := {}
		for ti in all:
			var pa := Vector2(u.dot(tri_v[ti * 3]), v.dot(tri_v[ti * 3]))
			var pb := Vector2(u.dot(tri_v[ti * 3 + 1]), v.dot(tri_v[ti * 3 + 1]))
			var pc := Vector2(u.dot(tri_v[ti * 3 + 2]), v.dot(tri_v[ti * 3 + 2]))
			polys[ti] = PackedVector2Array([pa, pb, pc])
			var lo := pa.min(pb).min(pc)
			var hi := pa.max(pb).max(pc)
			var cx0 := floori(lo.x / CELL)
			var cx1 := mini(floori(hi.x / CELL), cx0 + 40)
			var cy0 := floori(lo.y / CELL)
			var cy1 := mini(floori(hi.y / CELL), cy0 + 40)
			for gx in range(cx0, cx1 + 1):
				for gy in range(cy0, cy1 + 1):
					var gk := Vector2i(gx, gy)
					if not grid.has(gk):
						grid[gk] = []
					(grid[gk] as Array).append(ti)
		for gk: Vector2i in grid:
			var cell: Array = grid[gk]
			if cell.size() < 2:
				continue
			for x in cell.size():
				var i: int = cell[x]
				for y in range(x + 1, cell.size()):
					var j: int = cell[y]
					var pk := Vector2i(mini(i, j), maxi(i, j))
					if seen.has(pk):
						continue
					seen[pk] = true
					if absf(tri_d[i] - tri_d[j]) > D_EPS or tri_n[i].dot(tri_n[j]) < N_DOT:
						continue
					skipped["cand"] = int(skipped.get("cand", 0)) + 1
					var sa := tri_src[i]
					var sb := tri_src[j]
					if sa == sb and _share_vertex(i, j):
						skipped["adjacent"] = int(skipped.get("adjacent", 0)) + 1
						continue
					var area := _overlap(polys[i], polys[j])
					if area < OVERLAP_MIN:
						skipped["no_overlap"] = int(skipped.get("no_overlap", 0)) + 1
						continue
					var k2 := Vector2i(mini(sa, sb), maxi(sa, sb))
					if not out.has(k2):
						out[k2] = {"a": k2.x, "b": k2.y, "area": 0.0, "n": 0, "at": (tri_v[i * 3] + tri_v[i * 3 + 1] + tri_v[i * 3 + 2]) / 3.0}
					out[k2].area = float(out[k2].area) + area
					out[k2].n = int(out[k2].n) + 1
	return out


func _share_vertex(i: int, j: int) -> bool:
	for a in 3:
		for b in 3:
			if tri_v[i * 3 + a].distance_squared_to(tri_v[j * 3 + b]) < 1e-6:
				return true
	return false


func _overlap(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var area := 0.0
	for poly: PackedVector2Array in Geometry2D.intersect_polygons(a, b):
		var s := 0.0
		for k in poly.size():
			var p := poly[k]
			var q := poly[(k + 1) % poly.size()]
			s += p.x * q.y - q.x * p.y
		area += absf(s) * 0.5
	return area
