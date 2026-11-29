extends RefCounted
## DOES IT STAND ON THE GROUND? (Luke, 29 Nov: "look at the bottom of the crystals and the bottom of the structure of the chain
## going into the sky, do they plant into the ground properly ... make sure there's no transparency below. Check also for other
## buildings"). For every static mesh in the Realm that stands near the ground, the vertices of its FOOT (those within FOOT m of
## its lowest point) are compared with the land under each of them (RealmLand.height_at: the ground as built, stamps and all).
## A foot vertex more than GAP m over the land is a place you can see under the thing. A mesh whose whole foot hangs higher than
## HANG m is meant to be up there (a roof, a deck, a sign, the chain) and is left out. The worst are printed and written to
## <out>/ground_audit.txt: the mesh, where, how much of its foot floats and by how much.
## Used by zz/free_shots.gd --ground-audit (after the Realm is built).

const RealmLand := preload("res://core/world/realm/realm_land.gd")
const FOOT := 0.35        ## m above a mesh's lowest vertex that still counts as its foot
const GAP := 0.12         ## m of air under a foot vertex that shows
const HANG := 1.2         ## m: a foot wholly this far up is meant to hang
const SAMPLES := 96       ## foot vertices tested per mesh at most

static var rows: Array = []


static func _skip(path: String) -> bool:
	# matched against whole node names, not substrings: "Sky" once skipped the whole SkyChain
	for seg in path.split("/"):
		if seg in ["Sky", "SkyDome", "SkyFlare", "Rig"]:
			return true
		for bad in ["Terrain", "Water", "RealmFlora", "Folk", "Wretch", "Crawler", "Player", "Skeleton", "FarDetail", "Wisp", "Glimmer", "Moth", "Weather"]:
			if seg.begins_with(bad):
				return true
	return path.ends_with("_far") or path.ends_with("_Far")


static func run(tree: SceneTree, out_path: String) -> void:
	rows.clear()
	var tested := 0
	for n in tree.root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var path := str(mi.get_path()).replace("/root/Main/", "")
		if _skip(path):
			continue
		var xf := mi.global_transform
		var pts := PackedVector3Array()
		for s in mi.mesh.get_surface_count():
			if mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var arr := mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			pts.append_array(vs)
		if pts.size() < 3:
			continue
		var lo := INF
		var world := PackedVector3Array()
		world.resize(pts.size())
		for i in pts.size():
			var w := xf * pts[i]
			world[i] = w
			lo = minf(lo, w.y)
		var foot := PackedVector3Array()
		for w in world:
			if w.y <= lo + FOOT:
				foot.append(w)
		if foot.is_empty():
			continue
		var step := maxi(1, foot.size() / SAMPLES)
		var over := 0
		var cnt := 0
		var worst := 0.0
		var worst_at := Vector3.ZERO
		var nearest := INF
		for i in range(0, foot.size(), step):
			var w := foot[i]
			var g := RealmLand.height_at(w.x, w.z)
			var gap := w.y - g
			nearest = minf(nearest, gap)
			cnt += 1
			if gap > GAP:
				over += 1
				if gap > worst:
					worst = gap
					worst_at = w
		tested += 1
		if nearest > HANG:
			continue                    # its whole foot is up in the air: a roof, a deck, a hanging thing
		if over == 0:
			continue
		var share := float(over) / float(cnt)
		rows.append([worst * share, path, share, worst, worst_at, mi.get_aabb().size])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		for r: Array in rows:
			f.store_line("%5.0f%% of the foot up to %.2f m over the land at %s (size %s)  %s" % [float(r[2]) * 100.0, float(r[3]), r[4], r[5], r[1]])
	print("GROUND AUDIT %d meshes tested, %d with air under part of the foot (worst first in %s)" % [tested, rows.size(), out_path])
	for r: Array in rows.slice(0, 25):
		print("GROUND %5.0f%% up to %.2f m at %s  %s" % [float(r[2]) * 100.0, float(r[3]), r[4], r[1]])


## The land's height on a grid: "name:x0:z0:x1:z1:step" -> <out>/grid_<name>.txt, one row per z ("z h h h ...", x ascending).
static func grid(spec: String, out_dir: String) -> void:
	var p := spec.split(":")
	if p.size() < 6:
		push_error("GROUND grid: want name:x0:z0:x1:z1:step, got %s" % spec)
		return
	var x0 := float(p[1])
	var z0 := float(p[2])
	var x1 := float(p[3])
	var z1 := float(p[4])
	var st := float(p[5])
	var lines := PackedStringArray(["# x from %.1f to %.1f step %.1f" % [x0, x1, st]])
	var z := z0
	while z <= z1 + 0.001:
		var row := PackedStringArray(["%.1f" % z])
		var x := x0
		while x <= x1 + 0.001:
			row.append("%.2f" % RealmLand.height_at(x, z))
			x += st
		lines.append(" ".join(row))
		z += st
	var f := FileAccess.open(out_dir.path_join("grid_%s.txt" % p[0]), FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	print("GROUND grid %s: %d rows" % [p[0], lines.size() - 1])
