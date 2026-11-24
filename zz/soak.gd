extends Node
## The leak soak (Luke, 24 Nov: "no leaks, in cpu task, scheduling ram usage, memory leaks, disk leaks, GPU leaks"). Boots the real
## night (world/main.tscn, as tools/mem_census does), then walks the wanderer round a fixed lap for N minutes: Hearthward (a cutscene
## at its fire), a tavern room, the Thornwood, the western towns, the east, each stop under a forced weather kind, with foes spawned,
## fought with the real skill FX and killed at the fight stops. Every 10 s one SOAK line: the engine's counters, the process's resident
## size and threads, the 10 s window's frame-time p50/p99; every 60 s the user:// folders' sizes. Each lap starts at the same spot,
## so the LAP lines compare like with like. At the end: each counter's slope per minute after the warm-up (a leak is steady growth),
## the worst frames and what ran in them, then the night is freed and the game quits cleanly.
##   godot --headless --path . res://zz/soak.tscn -- [--minutes=20] [--warmup=2] [--stop=12] [--verbose-exit]
## Headless the render counters read 0 (no renderer): the GPU memory needs a window, and every windowed run goes through
##   tools/run_capture.sh godot --path . res://zz/soak.tscn -- --minutes=5
## Run Godot itself with --verbose to have it list leaked objects and RIDs at exit ("ObjectDB instances leaked", "RID allocations
## ... leaked"): `... --verbose res://zz/soak.tscn -- ...  2>&1 | grep -i leak`. Never writes the save or settings (Travel._busy).
## docs/world_aaa/leaks_and_hygiene.md has the budgets the verdict judges by.

const Kinds := preload("res://core/weather/weather_kinds.gd")
const RealmLand := preload("res://core/world/realm/realm_land.gd")
const WEATHER_SCRIPT := "res://core/life/wildlife/weather.gd"
const FOES := ["res://core/enemy/wretch.gd", "res://core/enemy/husk.gd", "res://core/enemy/crawler.gd", "res://core/enemy/leaper.gd"]
const ELEMENTS := [&"umbral", &"ember", &"lantern", &"storm", &"grave"]
const SAMPLE_S := 10.0
const DISK_S := 60.0

## The lap: [label, x, z, what happens there]. "home" is where each lap starts (the LAP sample); "fight" spawns foes;
## "room" goes into the first registered interior; "cine" plays the first fire's scene at the nearest brazier.
const LAP := [
	["hearthward", -8.0, 46.0, "home"],
	["hearthward_fire", -8.0, 46.0, "cine"],
	["room", 0.0, 0.0, "room"],
	["thornwood", -90.0, -40.0, "fight"],
	["meadow", 8.0, 48.0, ""],
	["fallowmere", -146.0, 300.0, "fight"],
	["reedholm", -316.0, 300.0, ""],
	["greyfell", -277.0, -88.0, "fight"],
	["barrows", 70.0, -34.0, ""],
	["lastlight", 314.0, 64.0, "fight"],
	["drowned_nave", 279.6, 146.4, ""],
	["mere", 97.0, 92.0, "fight"],
]
## What the verdict calls growth, per minute after the warm-up (budgets: docs/world_aaa/leaks_and_hygiene.md).
const BUDGET := {
	"objects": 150.0, "nodes": 20.0, "orphans": 1.0, "resources": 20.0, "static_mb": 2.0, "video_mb": 2.0, "tex_mb": 2.0,
	"buf_mb": 2.0, "rss_mb": 8.0, "threads": 0.5,
}

var main: Node
var minutes := 20.0
var warmup_min := 2.0
var stop_s := 12.0
var t := 0.0
var done_t := -1.0
var _p: Node3D
var _weather: Node
var _kinds: Array = []
var _kind_i := 0
var _stop_i := -1
var _stop_t := 0.0
var _lap := 0
var _at := Vector3.ZERO
var _foes: Array = []
var _fx_t := 0.0
var _phase := "boot"
var _next_sample := 0.0
var _next_disk := 0.0
var _last_us := 0
var _win: PackedFloat32Array = PackedFloat32Array()
var _samples: Array = []                  ## [min, {counter: value}]
var _laps: Array = []                     ## [lap, {counter: value}]
var _worst: Array = []                    ## [ms, label]
var _disk := {}
var _o_prev := 0
var _n_prev := 0
var _ending := false
var _skip_frame := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Travel._busy = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--minutes="):
			minutes = float(a.trim_prefix("--minutes="))
		elif a.begins_with("--warmup="):
			warmup_min = float(a.trim_prefix("--warmup="))
		elif a.begins_with("--stop="):
			stop_s = float(a.trim_prefix("--stop="))
	warmup_min = minf(warmup_min, minutes * 0.4)
	_kinds = Kinds.KINDS.keys()
	main = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	print("SOAK start: %.1f min, warm-up %.1f min, %.0f s a stop, %d stops a lap" % [minutes, warmup_min, stop_s, LAP.size()])


func _process(delta: float) -> void:
	t += delta
	var now := Time.get_ticks_usec()
	var ms := (now - _last_us) * 0.001 if _last_us > 0 else delta * 1000.0
	_last_us = now
	if main == null or not main.is_inside_tree() or _ending:
		return
	if done_t < 0.0:
		if main.has_meta("realm_done"):
			done_t = t
			_p = get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
			_weather = _find_weather()
			print("SOAK realm built at %.1f s; player %s, weather %s" % [t, _p != null, _weather != null])
			_next_sample = t + SAMPLE_S
			_next_disk = t
			_o_prev = int(Performance.get_monitor(Performance.OBJECT_COUNT))
			_n_prev = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		return
	if _skip_frame:
		_skip_frame = false                    # (the frame after a sample: its ps/du call is ours, not the game's)
	else:
		_frame(ms)
	_drive(delta)
	if t >= _next_sample:
		_next_sample += SAMPLE_S
		_sample()
	if t - done_t >= minutes * 60.0:
		_end()


# --- the route -------------------------------------------------------------------------------------------------

func _drive(delta: float) -> void:
	_stop_t -= delta
	if _stop_t <= 0.0:
		_next_stop()
	if _p != null and is_instance_valid(_p):
		if _p.global_position.distance_to(_at) > 0.4:
			_p.global_position = _at
			_p.reset_physics_interpolation()
		if "velocity" in _p:
			_p.set("velocity", Vector3.ZERO)
	# the fight: foes live a stop's first two thirds, the skill FX play round them, then they die (their death and corpse run)
	_fx_t -= delta
	if not _foes.is_empty() and _fx_t <= 0.0:
		_fx_t = 0.7
		var el: StringName = ELEMENTS[randi() % ELEMENTS.size()]
		for f: Variant in _foes:
			if is_instance_valid(f) and (f as Node).is_inside_tree():
				var at := (f as Node3D).global_position + Vector3.UP
				RealFx.flash(at, el, 0.4)
				RealFx.sparks(at, Vector3.UP, el, {"count": 0.5})
				RealFx.smoke(at, el, {"count": 0.4})
				RealFx.light(at, el, 2.0, 4.0, 0.4)
				RealFx.decal(at - Vector3.UP, Vector3.UP, &"scorch", 1.2, 3.0, el)
				break
		if _stop_t < stop_s * 0.34:
			for f: Variant in _foes:
				if is_instance_valid(f) and f is Enemy:
					(f as Enemy).take_hit(1.0e6, _p)
			_foes.clear()


func _next_stop() -> void:
	_stop_i = (_stop_i + 1) % LAP.size()
	if _stop_i == 0:
		_lap += 1
	var s: Array = LAP[_stop_i]
	_stop_t = stop_s
	for bag: Node in get_tree().get_nodes_in_group("loot_bag"):
		bag.queue_free()                               # picked up, as a player would: unpicked they fill to LootBag.LIVE_CAP (24), a bounded rise that reads as growth
	var what := String(s[3])
	_at = Vector3(float(s[1]), RealmLand.height_at(float(s[1]), float(s[2])) + 0.3, float(s[2]))
	if what == "room":
		var rooms := Interiors.rooms()
		if not rooms.is_empty():
			var r: Dictionary = rooms[rooms.keys()[0]]
			_at = (r.inv as Transform3D).affine_inverse().origin + Vector3.UP * 0.2
	var kind := ""
	if _weather != null and _stop_i % 2 == 0:            # a new kind every other stop: the sky changes under the route
		var d: Variant = _weather.get("director")
		if d != null:
			(d.events as Array).clear()
			kind = String(_kinds[_kind_i % _kinds.size()])
			_kind_i += 1
			d.force(kind)
	_phase = "%s%s%s" % [s[0], "" if what == "" else " " + what, "" if kind == "" else " wx " + kind]
	print("SOAK lap %d stop %s at (%.0f, %.0f)" % [_lap, _phase, _at.x, _at.z])
	if what == "fight":
		_spawn_foes()
	elif what == "cine":
		_cine()
	elif what == "home" and _lap > 1:
		_lap_sample()


func _spawn_foes() -> void:
	var host := main
	for i in 3:
		var a := TAU * float(i) / 3.0
		var at := _at + Vector3(cos(a) * 7.0, 0.0, sin(a) * 7.0)
		at.y = RealmLand.height_at(at.x, at.z) + 0.2
		var e := (load(FOES[(i + _lap) % FOES.size()]) as GDScript).new() as Enemy
		host.add_child(e)
		e.global_position = at
		e.home = at
		e.wake()
		_foes.append(e)


func _cine() -> void:
	var best: Node3D = null
	var bd := INF
	for b: Node in get_tree().get_nodes_in_group(Groups.BRAZIER):
		var d := (b as Node3D).global_position.distance_to(_at)
		if d < bd:
			bd = d
			best = b as Node3D
	if best == null:
		return
	var c := Cine.play(main, "first_fire", {"fire": best})
	print("SOAK cine first_fire at %s: %s" % [best.name, c != null])


func _find_weather() -> Node:
	for n in main.find_children("*", "Node3D", true, false):
		var s: Script = n.get_script()
		if s != null and s.resource_path == WEATHER_SCRIPT:
			return n
	return null


# --- the counters ------------------------------------------------------------------------------------------------

func _frame(ms: float) -> void:
	_win.append(ms)
	var o := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var n := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	if ms > 25.0:
		var what := "%.1f ms @ %.0f s [%s]: process %.1f ms, physics %.1f ms, objects %+d, nodes %+d, draws %d" % [ms, t - done_t, _phase,
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			o - _o_prev, n - _n_prev, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))]
		_worst.append([ms, what])
		if _worst.size() > 40:
			_worst.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
			_worst.resize(20)
	_o_prev = o
	_n_prev = n


func _counters() -> Dictionary:
	var mb := 1.0 / 1048576.0
	var c := {
		"objects": Performance.get_monitor(Performance.OBJECT_COUNT),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"resources": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		"static_mb": Performance.get_monitor(Performance.MEMORY_STATIC) * mb,
		"video_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) * mb,
		"tex_mb": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) * mb,
		"buf_mb": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) * mb,
		"in_frame": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		"proc_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"phys_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
	}
	var out := []
	OS.execute("ps", ["-o", "rss=", "-p", str(OS.get_process_id())], out)
	c["rss_mb"] = float(String(out[0]).strip_edges()) / 1024.0 if not out.is_empty() and String(out[0]).strip_edges() != "" else -1.0
	out = []
	OS.execute("sh", ["-c", "ps -M -p %d | tail -n +2 | wc -l" % OS.get_process_id()], out)
	c["threads"] = float(String(out[0]).strip_edges()) if not out.is_empty() and String(out[0]).strip_edges() != "" else -1.0
	_skip_frame = true
	return c


func _sample() -> void:
	var c := _counters()
	var w := _win.duplicate()
	w.sort()
	var p50 := w[int(w.size() * 0.5)] if not w.is_empty() else 0.0
	var p99 := w[mini(int(w.size() * 0.99), w.size() - 1)] if not w.is_empty() else 0.0
	_win.clear()
	var m := (t - done_t) / 60.0
	_samples.append([m, c])
	print("SOAK %5.2f min [%s] objects %d nodes %d orphans %d resources %d | static %.0f MB rss %.0f MB threads %d | video %.0f tex %.0f buf %.0f MB | in-frame %d | process %.1f physics %.1f ms | frames %d p50 %.1f p99 %.1f ms" % [
		m, _phase, c.objects, c.nodes, c.orphans, c.resources, c.static_mb, c.rss_mb, c.threads, c.video_mb, c.tex_mb, c.buf_mb,
		c.in_frame, c.proc_ms, c.phys_ms, w.size(), p50, p99])
	if t >= _next_disk:
		_next_disk = t + DISK_S
		_disk_sample()


func _lap_sample() -> void:
	var c := _counters()
	_laps.append([_lap, c])
	print("SOAK LAP %d at home: objects %d nodes %d orphans %d resources %d static %.0f MB rss %.0f MB video %.0f MB" % [_lap, c.objects,
		c.nodes, c.orphans, c.resources, c.static_mb, c.rss_mb, c.video_mb])


func _disk_sample() -> void:
	var u := ProjectSettings.globalize_path("user://")
	var parts := []
	for sub: String in ["", "realm_cache", "shader_cache", "vulkan", "logs"]:
		var out := []
		OS.execute("/usr/bin/du", ["-sk", u + sub], out)
		var txt := String(out[0]).strip_edges() if not out.is_empty() else ""
		if txt == "":
			continue
		var key := "user://" + sub
		_disk[key] = int(txt.get_slice("\t", 0).get_slice(" ", 0)) / 1024
		parts.append("%s %d MB" % [key, _disk[key]])
	_skip_frame = true
	print("SOAK disk: ", ", ".join(parts))
	_inst_uniforms()


## The instances holding a block of the global instance-uniform buffer (each takes 16 vec4 of
## rendering/limits/global_shader_variables/buffer_size): past the buffer the engine logs two errors per instance per update
## ("Too many instances using shader instance variables"), which wrote GBs of log on 24 Nov. Counted from the tree: every
## GeometryInstance3D whose override, overlay or surface material's shader declares an `instance uniform` (a lower bound:
## StaticDraws' server-side instances and uniforms declared in an include are not seen).
var _iu_cache := {}


func _inst_uniforms() -> void:
	var n := 0
	var by := {}
	for g: Node in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		var mats: Array = [gi.material_override, gi.material_overlay]
		if gi is MeshInstance3D and (gi as MeshInstance3D).mesh != null:
			var mi := gi as MeshInstance3D
			for s in mi.mesh.get_surface_count():
				mats.append(mi.get_surface_override_material(s) if mi.get_surface_override_material(s) != null else mi.mesh.surface_get_material(s))
		elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh != null and (gi as MultiMeshInstance3D).multimesh.mesh != null:
			var mm := (gi as MultiMeshInstance3D).multimesh.mesh
			for s in mm.get_surface_count():
				mats.append(mm.surface_get_material(s))
		for m: Variant in mats:
			if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
				var sh := (m as ShaderMaterial).shader
				if not _iu_cache.has(sh):
					_iu_cache[sh] = "instance uniform" in sh.code
				if _iu_cache[sh]:
					n += 1
					var k := sh.resource_path.get_file() if sh.resource_path != "" else "(built)"
					by[k] = int(by.get(k, 0)) + 1
					break
	var cap := int(ProjectSettings.get_setting("rendering/limits/global_shader_variables/buffer_size", 65536)) / 16
	var keys := by.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return by[a] > by[b])
	var top := []
	for k: String in keys.slice(0, 6):
		top.append("%s %d" % [k, by[k]])
	print("SOAK instance-uniform instances %d of %d slots: %s" % [n, cap, ", ".join(top)])


# --- the verdict --------------------------------------------------------------------------------------------------

func _end() -> void:
	_ending = true
	_sample()
	print("SOAK ==== verdict after %.1f min (slopes per minute after the %.1f min warm-up) ====" % [minutes, warmup_min])
	var grew := []
	for k: String in BUDGET:
		var xs := PackedFloat32Array()
		var ys := PackedFloat32Array()
		for s: Array in _samples:
			if float(s[0]) >= warmup_min and float((s[1] as Dictionary)[k]) >= 0.0:
				xs.append(float(s[0]))
				ys.append(float((s[1] as Dictionary)[k]))
		if xs.size() < 3:
			continue
		var slope := _slope(xs, ys)
		var bad := slope > float(BUDGET[k])
		if bad:
			grew.append(k)
		print("SOAK slope %-10s %+10.2f /min  (from %.1f to %.1f; budget %.1f) %s" % [k, slope, ys[0], ys[ys.size() - 1], BUDGET[k], "GROWING" if bad else "flat"])
	if _laps.size() >= 2:
		var a: Dictionary = _laps[0][1]
		var b: Dictionary = _laps[_laps.size() - 1][1]
		print("SOAK laps %d -> %d at home: objects %+d, nodes %+d, orphans %+d, resources %+d, static %+.1f MB, rss %+.1f MB, video %+.1f MB" % [
			_laps[0][0], _laps[_laps.size() - 1][0], b.objects - a.objects, b.nodes - a.nodes, b.orphans - a.orphans, b.resources - a.resources,
			b.static_mb - a.static_mb, b.rss_mb - a.rss_mb, b.video_mb - a.video_mb])
	_worst.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))
	print("SOAK worst frames (over 25 ms):")
	for i in mini(_worst.size(), 12):
		print("SOAK   ", _worst[i][1])
	print("SOAK disk at the end: ", _disk, "; DiskHygiene this run: ", load("res://core/util/disk_hygiene.gd").get("report"))
	print("SOAK VERDICT %s" % ("LEAK? growing: " + ", ".join(grew) if not grew.is_empty() else "flat: no counter grew past its budget"))
	_quit.call_deferred()


func _slope(xs: PackedFloat32Array, ys: PackedFloat32Array) -> float:
	var n := float(xs.size())
	var sx := 0.0
	var sy := 0.0
	var sxx := 0.0
	var sxy := 0.0
	for i in xs.size():
		sx += xs[i]
		sy += ys[i]
		sxx += xs[i] * xs[i]
		sxy += xs[i] * ys[i]
	var d := n * sxx - sx * sx
	return (n * sxy - sx * sy) / d if absf(d) > 1e-6 else 0.0


## Free the night, let the servers settle, then quit the way the menu does (exit-time leaks are Godot's own --verbose lines).
func _quit() -> void:
	for f: Variant in _foes:
		if is_instance_valid(f):
			(f as Node).queue_free()
	_foes.clear()
	main.queue_free()
	for i in 8:
		await get_tree().process_frame
	print("SOAK night freed: objects %d, nodes %d, orphans %d, resources %d" % [Performance.get_monitor(Performance.OBJECT_COUNT),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)])
	Travel.leaving = true
	get_tree().quit()
