extends Node
## Where the night's memory goes: boots world/main.tscn as the game does, waits for the Realm, settles, and prints
## Godot's own counters (CPU heap, objects, nodes, resources, video memory: textures and buffers) with the process's
## resident size, then quits. Run it windowed (the video counters need the renderer):
##   godot --path . res://tools/mem_census.tscn      -> MEMCENSUS lines on stdout
## Never writes the save or settings (Travel._busy).

var main: Node
var t := 0.0
var done_t := -1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Travel._busy = true
	main = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)


func _process(delta: float) -> void:
	t += delta
	if main == null or not main.is_inside_tree():
		return
	if done_t < 0.0:
		if main.has_meta("realm_done"):
			done_t = t
		return
	if t - done_t < 12.0:
		return
	var mb := func(b: float) -> String: return "%.0f MB" % (b / 1048576.0)
	print("MEMCENSUS realm built in %.1f s; settled 12 s" % done_t)
	print("MEMCENSUS cpu heap (MEMORY_STATIC) %s, peak %s" % [mb.call(Performance.get_monitor(Performance.MEMORY_STATIC)), mb.call(Performance.get_monitor(Performance.MEMORY_STATIC_MAX))])
	print("MEMCENSUS objects %d, nodes %d, resources %d, orphan nodes %d" % [Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)])
	print("MEMCENSUS video: total %s, textures %s, buffers %s" % [mb.call(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)), mb.call(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)), mb.call(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED))])
	print("MEMCENSUS physics: active bodies %d, collision pairs %d, islands %d" % [Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS), Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS), Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT)])
	print("MEMCENSUS nav: maps %d, regions %d, polygons %d" % [Performance.get_monitor(Performance.NAVIGATION_ACTIVE_MAPS), Performance.get_monitor(Performance.NAVIGATION_REGION_COUNT), Performance.get_monitor(Performance.NAVIGATION_POLYGON_COUNT)])
	# every texture the renderer holds, by size (the TEXTURE_MEM counter underflows): what fills video memory
	# (RenderingServer has no texture list in 4.x scripts: every texture a drawn material holds, found through the scene)
	var seen := {}
	for n in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var mats: Array[Material] = []
		var gi := n as GeometryInstance3D
		if gi.material_override != null:
			mats.append(gi.material_override)
		var mesh: Mesh = null
		if n is MeshInstance3D:
			mesh = (n as MeshInstance3D).mesh
			for s in (n as MeshInstance3D).get_surface_override_material_count():
				var so := (n as MeshInstance3D).get_surface_override_material(s)
				if so != null:
					mats.append(so)
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
			mesh = (n as MultiMeshInstance3D).multimesh.mesh
		if mesh != null:
			for s in mesh.get_surface_count():
				var sm := mesh.surface_get_material(s)
				if sm != null:
					mats.append(sm)
		for m: Material in mats:
			while m != null:
				for pr: Dictionary in m.get_property_list():
					var v: Variant = m.get(pr.name)
					if v is Texture:
						seen[v] = true
				if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
					for u: Dictionary in (m as ShaderMaterial).shader.get_shader_uniform_list():
						var tv: Variant = (m as ShaderMaterial).get_shader_parameter(u.name)
						if tv is Texture:
							seen[tv] = true
				m = m.next_pass
	var rows: Array = []
	var tsum := 0
	for t: Texture in seen.keys():
		var w := 0
		var h := 0
		var d := 1
		var fmt := -1
		var mips := false
		if t is Texture2D:
			w = (t as Texture2D).get_width()
			h = (t as Texture2D).get_height()
			if t is CompressedTexture2D:
				fmt = (t as CompressedTexture2D).get_format()
			elif t is ImageTexture:
				fmt = (t as ImageTexture).get_format()
			mips = true
		elif t is TextureLayered:
			w = (t as TextureLayered).get_width()
			h = (t as TextureLayered).get_height()
			d = (t as TextureLayered).get_layers()
			fmt = (t as TextureLayered).get_format()
			mips = (t as TextureLayered).has_mipmaps()
		elif t is Texture3D:
			w = (t as Texture3D).get_width()
			h = (t as Texture3D).get_height()
			d = (t as Texture3D).get_depth()
			fmt = (t as Texture3D).get_format()
		var bpp := 4.0
		if fmt >= Image.FORMAT_DXT1 and fmt <= Image.FORMAT_ASTC_8x8_HDR:
			bpp = 1.0           # block-compressed (BC1 0.5, BC7/BC5/ASTC4x4 1 byte a texel): close enough to rank
		elif fmt == Image.FORMAT_RGBAH or fmt == Image.FORMAT_RGBH:
			bpp = 8.0
		elif fmt == Image.FORMAT_RGBAF:
			bpp = 16.0
		elif fmt == Image.FORMAT_L8 or fmt == Image.FORMAT_R8:
			bpp = 1.0
		var bytes := int(float(w * h * d) * bpp * (1.33 if mips else 1.0))
		tsum += bytes
		rows.append([bytes, "%dx%dx%d fmt %d %s %s" % [w, h, d, fmt, t.get_class(), t.resource_path if t.resource_path != "" else t.resource_name]])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("MEMCENSUS material textures: %d unique, about %s" % [rows.size(), mb.call(tsum)])
	for r: Array in rows.slice(0, 45):
		print("MEMCENSUS tex %s %s" % [mb.call(r[0]), r[1]])
	var counts := {}
	for n in get_tree().root.find_children("*", "", true, false):
		var c := n.get_class()
		counts[c] = int(counts.get(c, 0)) + 1
	var keys := counts.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return counts[a] > counts[b])
	var top := []
	for k: String in keys.slice(0, 12):
		top.append("%s %d" % [k, counts[k]])
	print("MEMCENSUS node kinds: ", ", ".join(top))
	var out := []
	OS.execute("ps", ["-o", "rss=,vsz=", "-p", str(OS.get_process_id())], out)
	print("MEMCENSUS process resident (rss, vsz in KB): ", String(out[0]).strip_edges() if not out.is_empty() else "?")
	get_tree().quit()
