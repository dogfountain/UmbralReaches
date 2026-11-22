extends SceneTree
## Compares every wanderer part as the game now loads it (art/models/wanderer_parts.glb, from the
## Blender source) with the old generator's mesh (wanderer_gen.gd build()): surface names, triangle
## counts, and how far the glb's vertices are from the generated surface (max nearest-vertex distance).
##   godot --headless --path . -s tools/wanderer_roundtrip.gd

const WGen := preload("res://core/player/wanderer_gen.gd")


func _init() -> void:
	var glb := WGen._glb_parts()
	var worst := 0.0
	var ok := true
	for part: String in ["coat", "mantle", "gear", "hood", "tail", "sleeve", "bell", "glove_r", "glove_l", "boot", "thigh", "shin", "satchel", "staff", "orb", "lantern"]:
		if not glb.has(part):
			print("ROUNDTRIP MISSING ", part)
			ok = false
			continue
		var a: ArrayMesh = WGen.build(part)
		var b: ArrayMesh = glb[part]
		var sa := {}
		var sb := {}
		for s in a.get_surface_count():
			sa[a.surface_get_name(s)] = a.surface_get_arrays(s)
		for s in b.get_surface_count():
			sb[b.surface_get_name(s)] = b.surface_get_arrays(s)
		var line := "ROUNDTRIP %-8s" % part
		for n: String in sa:
			if not sb.has(n):
				line += " %s:MISSING" % n
				ok = false
				continue
			var ta := (sa[n][Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			var tb := (sb[n][Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			# every glb vertex should sit on a generated vertex (positions round-trip as float32)
			var grid := {}
			for p: Vector3 in sa[n][Mesh.ARRAY_VERTEX]:
				grid[Vector3i((p * 1000.0).round())] = p
			var far := 0.0
			for p: Vector3 in sb[n][Mesh.ARRAY_VERTEX]:
				var k := Vector3i((p * 1000.0).round())
				var best := 1.0
				for dx in [-1, 0, 1]:
					for dy in [-1, 0, 1]:
						for dz in [-1, 0, 1]:
							var q: Variant = grid.get(k + Vector3i(dx, dy, dz))
							if q != null:
								best = minf(best, p.distance_to(q))
				far = maxf(far, best)
			worst = maxf(worst, far)
			line += " %s:%d/%d tris,%.6fm" % [n, ta, tb, far]
		for n: String in sb:
			if not sa.has(n):
				line += " %s:EXTRA" % n
				ok = false
		print(line)
	print("ROUNDTRIP %s worst vertex offset %.6f m" % ["OK" if ok and worst < 0.0005 else "DIFF", worst])
	quit()
