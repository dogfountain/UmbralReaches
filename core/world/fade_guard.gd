extends Node
## Pop-in guard and draw distance: every ranged mesh's range is pushed out by the tier's range k (StreamingQuality.range_k()), and every GeometryInstance3D that enters the world with a visibility range it crosses with no fade
## (fade off, or a band under MIN_BAND) gets a dither fade (FADE_SELF) over a band sized to its distance, so a
## prop, beast, villager or tree dissolves in and out instead of appearing in one frame. About twenty builders set
## ranges (props, rigs, lamps, the flora's near trees); one guard here covers them and anything spawned later.
## Checked at the end of the frame each node enters (builders set the range just after add_child), and once more
## over the whole tree when the Realm is built (Atmosphere's cull pass sets ranges after the build).
## Left alone:
##   - flora cards that thin plant by plant in their shader (instance uniform fade_end; an engine fade on them drew
##     the chunk alpha-blended, ~6 ms at the hub: flora_emit.gd _set_range);
##   - the forest-floor grass cells (alpha-scissor, ranged past the next cell on purpose: atmosphere.gd).
## zz/pop_audit.tscn counts what still pops.
## Load by path (no class_name).

const NodeHooks := preload("res://core/util/node_hooks.gd")
const MIN_BAND := 2.0                 ## metres: a fade over less reads as a pop at walking speed
## (30 Nov, the visuals audit LL-29: RANGE_K 1.5 here was the old Medium value and read by nothing: deleted. Every range is pushed
## out by StreamingQuality.range_k() (Luke, 7 Nov: things should show sooner); a near mesh's end and its far stand-in's begin move
## together, so swaps line up. The cap is StreamingQuality.far_cap().)
const BAND_K := 0.15                  ## the band, as a share of the range
const BAND_MIN := 6.0
const BAND_MAX := 18.0


var _tracked: Array[GeometryInstance3D] = []
var _due := PackedInt32Array()        ## the ms at which each one's range is settled (beside _tracked)
var _i := 0
var _built_ms := -1                   ## when the night was built (realm_done), -1 before
const CHECK_PER_FRAME := 40           ## tracked meshes re-checked a frame at most (400 cost 0.37 ms)
const ROUND := 300                    ## frames a round over a short list takes
const SETTLE_MS := 60000              ## a mesh this long in the night has the range it keeps: looked at once more, then let go


static func attach(root: Node) -> void:
	var tree := root.get_tree()
	if tree == null or root.has_meta(&"fade_guard"):
		return
	root.set_meta(&"fade_guard", true)
	if OS.is_debug_build() and "--no-fade-guard" in OS.get_cmdline_user_args():
		return                                         # A/B: perf tours
	var guard := (load("res://core/world/fade_guard.gd") as GDScript).new() as Node
	guard.name = "FadeGuard"
	root.add_child(guard)


func _ready() -> void:
	NodeHooks.watch(self, &"GeometryInstance3D", _on_added)      # one node_added hook for the tree (core/util/node_hooks.gd, perf audit PERF-8)
	Settings.changed.connect(_on_settings)


## A preset change: meshes ranged from now on take the new tier's push (30 Nov, the visuals audit LL-28: `_rk` was cached for the
## life of the process, so a preset change, or a new night loaded through Travel, kept the first tier's push until a restart).
## Meshes already scaled this night keep theirs (their remembered range): distances follow at the next load, as PROBLEMS.md says.
func _on_settings() -> void:
	_rk = -1.0


func _on_added(n: Node) -> void:
	if n is GeometryInstance3D:
		_tracked.append(n as GeometryInstance3D)
		_due.append(Time.get_ticks_msec() + SETTLE_MS)
		_fix_later.call_deferred(weakref(n))


## A builder may set a range after the mesh entered (FarDetail.near_ends runs once the far stand-in exists): every
## tracked mesh is re-checked in turn, and one whose range is no longer what was applied is scaled from its new value.
## Both halves of a near / far swap so always end up on the same scale. Once the night is built and a mesh has stood in it
## SETTLE_MS it leaves the list (nothing ranges it again), but for a foe's: those are drawn nearer asleep than awake
## (enemy_rest.gd). The list held every mesh ever added for the whole session: 40 looks a frame that found nothing.
func _process(_dt: float) -> void:
	var n := _tracked.size()
	if n == 0:
		return
	var now := Time.get_ticks_msec()
	if _built_ms < 0 and get_parent().has_meta(&"realm_done"):
		_built_ms = now
	var built := _built_ms >= 0 and now > _built_ms + SETTLE_MS          # (the passes after the build range things too: atmosphere.gd post_build)
	for j in clampi(ceili(float(n) / ROUND), 1, CHECK_PER_FRAME):
		if _tracked.is_empty():
			return
		if _i >= _tracked.size():
			_i = 0
		var g := _tracked[_i]
		if not is_instance_valid(g):
			_drop(_i)
			continue
		if g.is_inside_tree():
			_fix(g)
		if built and now > _due[_i] and not _walks(g):
			_drop(_i)
		else:
			_i += 1


## Out of the list, the last one swapped in (the round's order does not matter): remove_at shifted the whole list (~25k) for
## each freed mesh, and the post-build pass frees thousands (the merges, StaticDraws).
func _drop(i: int) -> void:
	var last: Variant = _tracked[_tracked.size() - 1]
	var due := _due[_due.size() - 1]
	_tracked.pop_back()
	_due.resize(_due.size() - 1)
	if i < _tracked.size():
		_due[i] = due
		if is_instance_valid(last):                  # (a freed one is never written into the typed list; the next turn drops this slot again)
			_tracked[i] = last


## Is it part of a body that walks (a foe)?
static func _walks(n: Node) -> bool:
	var p := n.get_parent()
	while p != null:
		if p is CharacterBody3D:
			return true
		p = p.get_parent()
	return false


## Drop every freed mesh at once (StaticDraws calls it when it has freed the nodes it now draws itself).
func purge() -> int:
	var n := _tracked.size()
	var kept: Array[GeometryInstance3D] = []
	var due := PackedInt32Array()
	for i in n:
		var g: Variant = _tracked[i]                 # (Variant: a freed one fails a typed variable)
		if is_instance_valid(g):
			kept.append(g)
			due.append(_due[i])
	_tracked = kept
	_due = due
	_i = 0
	return n - kept.size()


func _fix_later(w: WeakRef) -> void:
	var n: Object = w.get_ref()
	if n != null:
		_fix(n as Node)                             # (a mesh freed in the frame it entered passes nothing)


## Every instance under `root` (the sweep after the Realm's build).
static func sweep(root: Node) -> int:
	if OS.is_debug_build() and "--no-fade-guard" in OS.get_cmdline_user_args():
		return 0
	var fixed := 0
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		if _fix(n):
			fixed += 1
	return fixed


## Every instance under one node (a chunk the stream built after the Realm's sweep: realm_stream.gd).
static func sweep_under(node: Node) -> int:
	if node == null or (OS.is_debug_build() and "--no-fade-guard" in OS.get_cmdline_user_args()):
		return 0
	var fixed := 0
	for n in node.find_children("*", "GeometryInstance3D", true, false):
		if _fix(n):
			fixed += 1
	return fixed


static func _fix(n: Node) -> bool:
	var g := n as GeometryInstance3D
	if g == null or not is_instance_valid(g) or not g.is_inside_tree():
		return false
	var end := g.visibility_range_end
	var begin := g.visibility_range_begin
	if end <= 0.0 and begin <= 0.0:
		return false
	# thinned plant by plant in its shader (instance uniform fade_end): the builder marks it with a meta. Never ask the
	# renderer for the parameter here: each such call waits on the render thread (217k syncs in a run with
	# --render-thread separate, Luke's Windows A/B, 9 Nov) and this runs for 40 meshes every frame
	if g.has_meta(&"fade_end"):
		return false
	var p := g.get_parent()
	# scale from the builder's value: the range this guard last applied is remembered, so a range still equal to it is
	# already scaled, and any other value is the builder's (new or changed) and is scaled now
	if begin > 0.0 and p != null:
		p.set_meta(&"fade_standin", true)
	var applied: Variant = g.get_meta(&"range_k") if g.has_meta(&"range_k") else null   # (a null default errors)
	if not (applied is Vector2 and is_equal_approx((applied as Vector2).x, begin) and is_equal_approx((applied as Vector2).y, end)):
		var rk := _range_k()
		if end > 0.0:
			end = minf(end * rk, StreamingQuality.far_cap())
			g.visibility_range_end = end
		if begin > 0.0:
			begin = minf(begin * rk, StreamingQuality.far_cap() - 20.0)
			g.visibility_range_begin = begin
		g.set_meta(&"range_k", Vector2(begin, end))
	# the near half of a swap (its stand-in is a sibling that begins) keeps its own cut: two meshes dithering over the
	# same band punch the same holes, so the pair flickered out and back in as you walked through it
	if begin <= 0.0 and p != null and _has_standin(p):
		var orig: Variant = g.get_meta(&"fade_orig") if g.has_meta(&"fade_orig") else null
		if orig is Array:                             # faded here before its stand-in arrived: put the builder's cut back
			g.visibility_range_fade_mode = int(orig[0])
			g.visibility_range_end_margin = float(orig[1])
			g.remove_meta(&"fade_orig")
		return true
	var fading := g.visibility_range_fade_mode != GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	var pops_end := end > 0.0 and (not fading or g.visibility_range_end_margin < MIN_BAND)
	var pops_begin := begin > 0.0 and (not fading or g.visibility_range_begin_margin < MIN_BAND) and not g.has_meta(&"cut_begin")
	if not pops_end and not pops_begin:
		return true
	if not g.has_meta(&"fade_orig"):
		g.set_meta(&"fade_orig", [g.visibility_range_fade_mode, g.visibility_range_end_margin])
	g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if end > 0.0:
		g.visibility_range_end_margin = maxf(g.visibility_range_end_margin, clampf(end * BAND_K, BAND_MIN, BAND_MAX))
	if begin > 0.0:
		g.visibility_range_begin_margin = maxf(g.visibility_range_begin_margin, clampf(begin * BAND_K, BAND_MIN, BAND_MAX))
	return true


## Does `p` hold a stand-in (a mesh whose range begins)? Cached on the parent; a parent that later gains one is seen
## when that one is fixed (it marks its parent).
static func _has_standin(p: Node) -> bool:
	if p.has_meta(&"fade_standin"):
		return bool(p.get_meta(&"fade_standin"))
	var has := false
	for c in p.get_children():
		var cg := c as GeometryInstance3D
		if cg != null and cg.visibility_range_begin > 0.0:
			has = true
			break
	p.set_meta(&"fade_standin", has)
	return has


static var _rk := -1.0


## The tier's range push (StreamingQuality.range_k()), or `--range-k=` (A/B in perf tours).
static func _range_k() -> float:
	if _rk < 0.0:
		_rk = StreamingQuality.range_k()          # by tier
		for a in (OS.get_cmdline_user_args() if OS.is_debug_build() else PackedStringArray()):
			if a.begins_with("--range-k="):
				_rk = float(a.trim_prefix("--range-k="))
	return _rk
