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
