extends Node3D
## Lives under RealmFlora. While a great one is fought (Events.boss_engaged, until it falls, the
## wanderer dies or walks REACH away) the undergrowth draws nearer and thinner (flora_emit
## FIGHT_DENSITY / FIGHT_RANGE), and the far woods come in: the @far trees and far leaf cards end at
## FAR_K of their range and the canopy shell begins at SHELL_K of its own (the overlap kept), so boss
## fights hold 120 fps (Luke, 15 Nov). Other fights keep the full look. Load by path.

const Emit := preload("res://core/world/realm/flora_emit.gd")
const REACH := 70.0
const FAR_K := 0.5
const SHELL_K := 0.55

const SLICE_US := 3000               ## per frame: the change is spread over a few frames (frame pacing, 16 Nov: in one
                                    ## frame it walked ~12k flora MultiMeshes, a 58 ms frame at the pull and at the fall)

var _boss: Node3D = null
var _far: Array = []                ## [GeometryInstance3D, end as found] the @far trees and cards
var _shells: Array = []             ## [MeshInstance3D, begin as found]
var _mmis: Array = []               ## every Flora_* MultiMesh (collected once with the lists above)
var _prep: Array = []               ## the woods' children not yet walked by the warm collection
var _prep_draws: Array = []         ## ... and the Draws of a StaticDraws holder among them, looked at a few a slice
var _collected := false             ## the lists are whole as of _serial
var _serial := 0                    ## the host's flora_serial when the lists were made (the stream builds chunks later: flora_emit.gd late)
var _seen := {}                     ## instance ids collected
var _job := -1                      ## next item of the change under way (-1: none): _mmis, then _far, then _shells
var _job_on := false
var _job_args := Vector2.ONE        ## Emit.detail_args for the change under way
var _job_d := 2
var _rk := -1.0                     ## the Blender flora's range scale now (flora_range_k), eased toward _rk_to over about a second
var _rk_to := 1.0


func _ready() -> void:
	name = "FloraFight"
	Events.boss_engaged.connect(_on_engaged)
	Events.boss_warming.connect(_on_warming)
	Events.boss_slain.connect(func(_id: String) -> void: thin(false))
	Events.respawned.connect(func(_at: Vector3) -> void: thin(false))
	set_process(false)


func _on_engaged(b: Node, _title: String) -> void:
	if b is Node3D and not ("--no-fight-thin" in OS.get_cmdline_user_args()):   # (A/B in perf runs)
		_boss = b as Node3D
		thin(true)


## A boss arena is warming (the wanderer is near): the lists the change walks are collected now, a slice a frame, not in
## the pull's frame (find_children over the whole woods was 19 ms there).
func _on_warming(_id: StringName) -> void:
	var host := get_parent()
	if host == null or not _prep.is_empty() or not _prep_draws.is_empty() or (_collected and _serial == int(host.get_meta(&"flora_serial", 0))):
		return
	_serial = int(host.get_meta(&"flora_serial", 0))
	_prep = host.get_children()
	set_process(true)


func _prep_step() -> void:
	var t0 := Time.get_ticks_usec()
	while (not _prep.is_empty() or not _prep_draws.is_empty()) and Time.get_ticks_usec() - t0 < 1500:
		if not _prep_draws.is_empty():
			# (the woods' one holder draws ~10k batches: all of them in one step would be one long frame at the warming)
			for _k in mini(64, _prep_draws.size()):
				_collect_draw(_prep_draws.pop_back())
			continue
		var n0 := _prep.pop_back() as Node
		if is_instance_valid(n0):
			_collect_in(n0)
	if _prep.is_empty() and _prep_draws.is_empty():
		_collected = true


func _process(_dt: float) -> void:
	if not _prep.is_empty() or not _prep_draws.is_empty():
		_prep_step()
	if _job >= 0:
		_job_step()
	var easing := _rk >= 0.0 and absf(_rk - _rk_to) > 0.002
	if easing:
		# the Blender undergrowth's ranges follow one eased global (their shaders thin plant by plant): no step, nothing pops
		_rk = lerpf(_rk, _rk_to, 1.0 - exp(-_dt / 0.6))
		if absf(_rk - _rk_to) <= 0.002:
			_rk = _rk_to
		Emit.set_range_k(_rk)
	if _boss == null:
		if _job < 0 and _prep.is_empty() and _prep_draws.is_empty() and not easing:
			set_process(false)
		return
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	var alive := is_instance_valid(_boss) and _boss.is_inside_tree() and not _boss.is_queued_for_deletion()
	if not alive or p == null or _boss.global_position.distance_to(p.global_position) > REACH:
		thin(false)


## On (a boss engaged) or off. The host's metas change at once (Emit.apply_detail and the settings read them); the
## meshes follow over the next few frames, SLICE_US of work a frame.
func thin(on: bool) -> void:
	if not on:
		_boss = null
	var host := get_parent()
	if host == null or bool(host.get_meta(&"fight", false)) == on:
		set_process(on or _job >= 0)
		return
	host.set_meta(&"fight", on)
	var d := clampi(Settings.detail, 0, 2)
	host.set_meta(&"detail", d + (10 if on else 0))   # what Emit.apply_detail would note (a settings change re-applies all)
	if not _collected or not _prep.is_empty() or not _prep_draws.is_empty() or _serial != int(host.get_meta(&"flora_serial", 0)):
		_prep.clear()
		_prep_draws.clear()
		_collect(host)           # not warmed ahead, or the stream has built chunks since: now (only the new ones are taken)
		_collected = true
	_job_on = on
	_job_d = d
	_job_args = Emit.detail_args(d, on)
	if _rk < 0.0:
		_rk = Emit.detail_args(d, not on).y      # (where the global stands: apply_detail set it for the other state)
	_rk_to = _job_args.y
	_job = 0
	set_process(true)                    # the first slice is the next frame's, not the pull's


func _job_step() -> void:
	if clampi(Settings.detail, 0, 2) != _job_d:      # the detail setting changed under way: start over at the new level
		_job_d = clampi(Settings.detail, 0, 2)
		_job_args = Emit.detail_args(_job_d, _job_on)
		_job = 0
	var t0 := Time.get_ticks_usec()
	var n_m := _mmis.size()
	var n_f := _far.size()
	var n_s := _shells.size()
	while _job >= 0 and _job < n_m + n_f + n_s:
		if _job < n_m:
			if is_instance_valid(_mmis[_job]):           # (a MultiMesh merged or freed since it was collected: a SCRIPT ERROR a frame)
				Emit.detail_one(_mmis[_job], _job_d, _job_args.x, _job_args.y)
		elif _job < n_m + n_f:
			var e: Array = _far[_job - n_m]
			if is_instance_valid(e[0]):
				var g: Object = e[0]                 # (a GeometryInstance3D, or the StaticDraws.Draw drawing it)
				g.visibility_range_end = float(e[1]) * (FAR_K if _job_on else 1.0)
				_applied(g)
		else:
			var e: Array = _shells[_job - n_m - n_f]
			if is_instance_valid(e[0]):
				var g: Object = e[0]
				g.visibility_range_begin = float(e[1]) * (SHELL_K if _job_on else 1.0)
				_applied(g)
		_job += 1
		if (_job & 63) == 0 and Time.get_ticks_usec() - t0 > SLICE_US:
			return
	_job = -1


## fade_guard.gd scales any range it did not set itself: these are already on its scale, so mark them as applied.
static func _applied(g: Object) -> void:
	if g.has_meta(&"range_k"):
		g.set_meta(&"range_k", Vector2(g.visibility_range_begin, g.visibility_range_end))


func _collect(host: Node) -> void:
	_serial = int(host.get_meta(&"flora_serial", 0))
	_collect_draws(host)
	for n in host.find_children("Flora_*", "MultiMeshInstance3D", true, false):
		if _seen.has(n.get_instance_id()):
			continue
		_seen[n.get_instance_id()] = true
		_mmis.append(n)
		var f: Array = n.get_meta(&"flora", [])
		if f.size() > 1 and _far_tag(f, n) and (n as GeometryInstance3D).visibility_range_end > 0.0:
			_far.append([n, (n as GeometryInstance3D).visibility_range_end])
	for n in host.find_children("Canopy_*", "MeshInstance3D", true, false):
		if _seen.has(n.get_instance_id()):
			continue
		_seen[n.get_instance_id()] = true
		if (n as GeometryInstance3D).visibility_range_begin > 0.0:
			_shells.append([n, (n as GeometryInstance3D).visibility_range_begin])


## The woods' batches and shells drawn without their nodes once the night is built (core/world/static_draws.gd): the
## Draw proxies take the same range changes.
func _collect_draws(host: Node) -> void:
	for dw: Object in StaticDraws.draws_in(host):
		_collect_draw(dw)


## The far meshes a fight pulls in: the code trees' @far meshes and cards, a Blender tree's impostor (its LOD1 and LOD2 sit inside
## its chain between ranges that do not move: pulled in, they would open a hole before the impostor).
static func _far_tag(f: Array, n: Object) -> bool:
	if n.has_meta(&"authored"):
		return false                         # (the Blender trees' LODs hand over in their shaders by lod_band: a node range cut would pop)
	return f[1] == "fs" or f[1] == "fc"


func _collect_draw(dw: Object) -> void:
	if dw == null or _seen.has(dw.get_instance_id()):
		return
	var nm := String(dw.name)
	if nm.begins_with("Flora_") and dw.multimesh != null:
		_seen[dw.get_instance_id()] = true
		_mmis.append(dw)
		var f: Array = dw.get_meta(&"flora", [])
		if f.size() > 1 and _far_tag(f, dw) and float(dw.visibility_range_end) > 0.0:
			_far.append([dw, dw.visibility_range_end])
	elif nm.begins_with("Canopy_") and dw.multimesh == null:
		_seen[dw.get_instance_id()] = true
		if float(dw.visibility_range_begin) > 0.0:
			_shells.append([dw, dw.visibility_range_begin])


## One child of the woods, and everything under it (the sliced form of `_collect`).
func _collect_in(n0: Node) -> void:
	if n0 is StaticDraws:
		_prep_draws.append_array((n0 as StaticDraws).draws)
		return
	var all: Array[Node] = n0.find_children("*", "", true, false)
	all.append(n0)
	for n in all:
		if _seen.has(n.get_instance_id()):
			continue
		if n is MultiMeshInstance3D and String(n.name).begins_with("Flora_"):
			_seen[n.get_instance_id()] = true
			_mmis.append(n)
			var f: Array = n.get_meta(&"flora", [])
			if f.size() > 1 and _far_tag(f, n) and (n as GeometryInstance3D).visibility_range_end > 0.0:
				_far.append([n, (n as GeometryInstance3D).visibility_range_end])
		elif n is MeshInstance3D and String(n.name).begins_with("Canopy_"):
			_seen[n.get_instance_id()] = true
			if (n as GeometryInstance3D).visibility_range_begin > 0.0:
				_shells.append([n, (n as GeometryInstance3D).visibility_range_begin])
