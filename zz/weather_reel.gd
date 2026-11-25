extends Node
## WEATHER REEL: the wanderer walking through every weather kind, one shot a kind, each in a different country of the Realm,
## filmed by a slow overhead drone that glides with him (the scenery reel's lens, zz/scenery_reel.gd, now following a walker).
##   record:  godot --path . --write-movie /abs/reel.avi --fixed-fps 30 --resolution 1920x1080 res://zz/weather_reel.tscn \
##              -- --cut=/abs/cut.json
##            cut.json: {"shots": [[kind, frames], ...]} in reel order. For each shot: the wanderer is put at its place, the kind is
##            forced over him at its peak and the ground's cover (snow, ash, flood) is run forward ~3 in-game minutes, the land
##            streams in; then "REEL shot <kind> frames <n> at <frame>" and n frames of him walking are drawn. The assembly
##            (scratchpad reel/assemble.sh) cuts each shot out of the movie by those frame numbers, crossfades on the song's beats.
##   stills:  ... -- --stills=/abs/dir [--only=a,b]  one PNG per shot's middle (to check framing before recording)
## Cinematic settings in memory (High, TAA), HUD and floating words hidden, enemies cleared, saves held. Quits by itself.

const RealmLand := preload("res://core/world/realm/realm_land.gd")
const RealmLayout := preload("res://core/world/realm/realm_layout.gd")
const Flora := preload("res://core/world/realm/realm_flora.gd")
## plants tall enough to block the lens (RealmFlora.instance_list kind ids); grass, flowers, moss and litter never block
const TALL_PLANTS := ["bush", "shrub", "thicket", "bramble", "briar", "gorse", "holly", "hedge", "fern", "reed", "sapling", "tree", "willow", "thorn"]
const LOOK_AHEAD := 3.0                  ## m along the path the walker steers for
const PATH_SEARCH := 120.0               ## m from a shot's place to look for a path
const CoverSim := preload("res://core/weather/cover_sim.gd")
const WEATHER_SCRIPT := "res://core/life/wildlife/weather.gd"

## Places from the live layout (zz/probe_pois: world_poi centres, 25 Nov). p: the place (x, z); he walks the nearest path to it
## (RealmLayout.PATHS); side: the drone's angle off straight behind him (deg), back (m), up (m), orbit (deg over the shot).
## (walk is unused: the path sets his heading.)
const SHOTS := {
	"thunderstorm": {"p": Vector2(4, 36), "walk": 200.0, "side": 85.0, "back": 8.0, "up": 3.0, "orbit": 8.0},          # Hearthward
	"torrential_rain": {"p": Vector2(-282, 92), "walk": 90.0, "side": -85.0, "back": 8.0, "up": 3.0, "orbit": -8.0},    # Weirford
	"gale": {"p": Vector2(-84, -44), "walk": 20.0, "side": 85.0, "back": 8.0, "up": 3.0, "orbit": 8.0},                # Thorn wood
	"ash_storm": {"p": Vector2(204, -176), "walk": 300.0, "side": -85.0, "back": 8.0, "up": 3.0, "orbit": -8.0},       # the Foundry
	"fire_sky": {"p": Vector2(-468, -168), "walk": 60.0, "side": 85.0, "back": 8.0, "up": 3.0, "orbit": 8.0},          # Broken keep
	"ember_hail": {"p": Vector2(-86, -155), "walk": 140.0, "side": -85.0, "back": 8.0, "up": 3.0, "orbit": -8.0},       # Charcoal burners
	"blizzard": {"p": Vector2(312, -206), "walk": 10.0, "side": 85.0, "back": 8.0, "up": 3.0, "orbit": 8.0},           # Anchorholds
	"freezing_sleet": {"p": Vector2(-414, -192), "walk": 250.0, "side": -85.0, "back": 8.0, "up": 3.0, "orbit": -8.0},   # Fell shrine
	"hailstorm": {"p": Vector2(-452, 150), "walk": 100.0, "side": 85.0, "back": 8.0, "up": 3.0, "orbit": 8.0},        # Moor tor (the Stone row's ice-glazed slabs read as white cards at 40 m: owed in the weather cover)
	"fog_bank": {"p": Vector2(126, 158), "walk": 210.0, "side": -85.0, "back": 8.0, "up": 3.0, "orbit": -8.0},           # Mere chapel
	"dust_storm": {"p": Vector2(338, 228), "walk": 280.0, "side": 85.0, "back": 8.0, "up": 3.0, "orbit": 8.0},         # Saltworks
	"blood_moon": {"p": Vector2(-50, 180), "walk": 330.0, "side": -85.0, "back": 8.0, "up": 3.0, "orbit": -8.0},       # Necropolis ranks
	"aurora_storm": {"p": Vector2(8, 330), "walk": 180.0, "side": 85.0, "back": 8.0, "up": 3.0, "orbit": 8.0},          # Moonbridge ring
	"void_storm": {"p": Vector2(-224, 248), "walk": 70.0, "side": -85.0, "back": 8.0, "up": 3.0, "orbit": -8.0},        # Hierarch's gate
	"starfall": {"p": Vector2(-344, -158), "walk": 40.0, "side": 85.0, "back": 8.0, "up": 3.0, "orbit": 8.0},         # Falling Mountain
	"ghost_mist": {"p": Vector2(-460, 408), "walk": 160.0, "side": -85.0, "back": 8.0, "up": 3.0, "orbit": -8.0},       # Reedholm
	"wisp_swarm": {"p": Vector2(332, 520), "walk": 240.0, "side": -85.0, "back": 9.0, "up": 5.0, "orbit": 8.0, "prefer": 1.0},          # Witch's hollow
	"tornado": {"p": Vector2(-300, 160), "walk": 120.0, "side": -85.0, "back": 8.0, "up": 3.0, "orbit": -8.0},         # Siege line
	"dry_lightning": {"p": Vector2(-124, 172), "walk": 300.0, "side": 85.0, "back": 8.0, "up": 3.0, "orbit": 8.0},     # Orchard heart
	"eclipse_storm": {"p": Vector2(232, 478), "walk": 30.0, "side": -85.0, "back": 8.0, "up": 3.0, "orbit": -8.0},     # the Sleeper
	"tremors": {"p": Vector2(-182, -162), "walk": 220.0, "side": 85.0, "back": 8.0, "up": 3.0, "orbit": 8.0},           # Quarry
	"locust_swarm": {"p": Vector2(-226, 436), "walk": 80.0, "side": -85.0, "back": 8.0, "up": 3.0, "orbit": -8.0},     # Fallowmere
	"monsoon": {"p": Vector2(206, -46), "walk": 200.0, "side": 85.0, "back": 8.0, "up": 3.0, "orbit": 8.0},            # the Salt Ship
}
const SETTLE_PLACE := 150                ## frames at a new place before the weather (streaming, LODs, fades)
const SETTLE_WX := 150                   ## frames of the forced kind (its peak, the cover run forward) before the shot
const COVER_FF := 40.0                   ## the cover's clock during the settle: 150 frames at 30 fps ~ 3.3 in-game minutes

var main: Node
var cam: Camera3D
var p: Player
var _mode := ""
var _out := ""
var _only: PackedStringArray = []
var _cut: Array = []
var _path: Array = []                    ## the walked polyline (Vector2 points, in walking order)
var _s := 0.0                            ## his distance along it
var _sign := 1.0                         ## which side of the path the lens stands on
var _plants: Array = []                  ## [Vector2 at, radius] of tall plants near this shot (no collision: the rays cannot see them)
var _cam_c := Vector3.ZERO               ## the eased point the lens follows
const CAM_BACK := 5.0                    ## m from him
const CAM_UP := 1.8                      ## m up
const CAM_FOV := 55.0
const WALK_K := 0.38                     ## his wish length: 0.38 x walk_speed 4.5 = ~1.7 m/s, a walk (not the jog)
const ROUTE_LEN := 7.0                   ## m of path a shot needs clear (3 s at a walk, with room)
const PLAN_REACH := 70.0                 ## m along the path either side of the landmark's nearest point the planner searches
const PLAN_STEP := 2.5


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--stills="):
			_mode = "stills"
			_out = a.get_slice("=", 1)
		elif a.begins_with("--cut="):
			_mode = "record"
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(a.get_slice("=", 1)))
			_cut = (data as Dictionary).get("shots", []) if data is Dictionary else []
		elif a.begins_with("--only="):
			_only = a.get_slice("=", 1).split(",")
	if _mode == "":
		push_error("REEL: give --stills=<dir> or --cut=<json>")
		get_tree().quit(2)
		return
	# never hang a capture slot: a reel that has not finished in 25 minutes quits with an error
	get_tree().create_timer(1500.0, true, false, true).timeout.connect(func() -> void:
		push_error("REEL: timed out")
		get_tree().quit(1))
	Travel._busy = true                      # never write the save
	Settings.set_preset_fields(2)
	Settings.shadow_quality = 2
	Settings.aa_mode = 3                     # TAA (the trailer's)
	Settings.window_size_index = 2           # 1920x1080: the window sets Movie Maker's frame size
	Settings.fov = 70.0
	Settings.fullscreen = false
	Settings.monitor = -1
	Settings.vsync = false
	Settings.fps_limit = 0
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	_run.call_deferred()


func _run() -> void:
	while main == null or not main.has_meta("realm_done"):
		await get_tree().process_frame
	for i in 240:                            # the post-build pass, the night's settle
		await get_tree().process_frame
	p = get_tree().get_first_node_in_group(Groups.PLAYER) as Player
	_swear_vows()
	# HUD never on screen: every overlay hidden the moment it appears (a weather notice or a toast that popped up between the
	# once-a-second sweeps showed for up to a second in take 1), and re-hidden every frame in _process
	get_tree().node_added.connect(_on_node_added)
	_clear()
	cam = Camera3D.new()
	cam.name = "ReelCam"
	cam.fov = CAM_FOV
	cam.far = 1200.0
	main.add_child(cam)
	cam.current = true
	var order: Array = []
	if _mode == "stills":
		for k: String in SHOTS:
			if _only.is_empty() or k in _only:
				order.append([k, 60])
	else:
		order = _cut
	for sh: Array in order:
		var kind := String(sh[0])
		if not SHOTS.has(kind):
			push_error("REEL: no shot for " + kind)
			continue
		await _shot(kind, int(sh[1]))
	print("REEL_END ", Engine.get_frames_drawn() + 1)
	get_tree().quit(0)


func _shot(kind: String, n: int) -> void:
	var row: Dictionary = SHOTS[kind]
	var at: Vector2 = row.p
	_pick_path(at)
	var a2 := _path_point(_s)
	var start := Vector3(a2.x, RealmLand.height_at(a2.x, a2.y) + 0.6, a2.y)
	p.debug_drive(Vector3.ZERO)
	p.teleport(start)
	_sign = 1.0
	_place_cam(row, 0.0, true)
	for i in SETTLE_PLACE:
		if i % 30 == 0:
			_clear()
		_place_cam(row, 0.0)
		await get_tree().process_frame
	await get_tree().physics_frame
	_plan(row)                               # the land and its collision have streamed in: plan the walk and the lens
	var s2 := _path_point(_s0)
	p.teleport(Vector3(s2.x, _ground(s2) + 0.6, s2.y))
	_place_cam(row, 0.0, true)
	var d: Variant = _director()
	if d != null:
		(d.events as Array).clear()
		d.only = kind
		d.force(kind)
	var cs: Node = CoverSim.live
	if cs != null:
		cs.wipe()
		cs.speed = COVER_FF
	for i in SETTLE_WX:
		if i % 30 == 0:
			_clear()
		_place_cam(row, 0.0)
		await get_tree().process_frame
	if cs != null:
		cs.speed = 1.0
	_s = _s0
	var s1 := _path_point(_s0)
	# the shot starts where the plan put it, ON the ground (he was dropped from 0.6 m before: every shot opened on his landing),
	# then he stands half a second, unrecorded, so the take begins with him settled
	p.teleport(Vector3(s1.x, _ground(s1) + 0.05, s1.y))
	p.velocity = Vector3.ZERO
	for i in 15:
		_place_cam(row, 0.0, true)
		await get_tree().physics_frame
	_clear()
	if _mode == "stills":
		for f in n:
			p.debug_drive(_steer())
			if f == 20:
				_unstick(kind)
			_place_cam(row, float(f) / float(n) * 0.5)
			await get_tree().process_frame
		await RenderRead.drawn()
		DirAccess.make_dir_recursive_absolute(_out)
		get_viewport().get_texture().get_image().save_png(_out.path_join(kind + ".png"))
		print("REEL still ", kind)
		print("REEL still %s walked %.1f m" % [kind, Vector2(p.global_position.x, p.global_position.z).distance_to(_path_point(_s0))])
		p.debug_drive(Vector3.ZERO)
		return
	var fp0 := _prints()
	_laid0 = int(fp0.get("laid")) if fp0 != null else 0
	print("REEL shot ", kind, " frames ", n, " at ", Engine.get_frames_drawn() + 1)
	for f in n:
		p.debug_drive(_steer())
		if f == 20:
			_unstick(kind)
		_place_cam(row, float(f) / float(maxi(1, n - 1)))
		if f % 30 == 0:
			_clear()
		await get_tree().process_frame
	p.debug_drive(Vector3.ZERO)
	var fp := _prints()
	print("REEL walked %s %.1f m, prints laid %d (of %d so far)" % [kind, Vector2(p.global_position.x, p.global_position.z).distance_to(_path_point(_s0)),
		(int(fp.get("laid")) - _laid0) if fp != null else -1, int(fp.get("laid")) if fp != null else -1])


## The path nearest `at` (RealmLayout.PATHS: every road, track and lane) and the distance along it of its nearest point.
var _s0 := 0.0
var _near_s := 0.0
func _pick_path(at: Vector2) -> void:
	var best := INF
	var bp: Array = []
	var bs := 0.0
	for path: Dictionary in RealmLayout.PATHS:
		var pts: Array = path.pts
		var acc := 0.0
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var q := Geometry2D.get_closest_point_to_segment(at, a, b)
			var d := q.distance_to(at)
			if d < best:
				best = d
				bp = pts
				bs = acc + a.distance_to(q)
			acc += a.distance_to(b)
	if bp.is_empty():
		bp = [at, at + Vector2(0, -40)]
		bs = 0.0
	_path = bp
	_near_s = bs
	_s0 = bs
	_s = bs
	print("REEL path %.0f m from the place" % best)


func _path_len(pts: Array) -> float:
	var t := 0.0
	for i in pts.size() - 1:
		t += (pts[i] as Vector2).distance_to(pts[i + 1])
	return t


## THE PLAN (Luke: "half the views are blocked by a building or he walks into something"). Checked against the world's
## collision before the shot: every candidate start along the path (PLAN_REACH m either side of the landmark's nearest point,
## both walking directions) is tested for
##   route: ROUTE_LEN m of path walked in 1 m steps, rays at knee and chest height (and 0.35 m either side) all clear, and the
##          ground never steps more than 0.9 m between steps (no wall, fence, cart or cliff in his way);
##   lens:  for each side of the path, the lens's place at every step of the walk sees his chest with nothing between;
##   sky:   the lens is not under a roof or a crown (a ray straight up), preferred, not required.
## The start that passes route and lens, open overhead first, nearest the landmark, wins; its direction and side are used.
func _plan(row: Dictionary) -> void:
	var space := cam.get_world_3d().direct_space_state
	_collect_plants(_path_point(_near_s), PLAN_REACH + 20.0)
	var fwd: Array = _path
	var rev: Array = _path.duplicate()
	rev.reverse()
	var total := _path_len(fwd)
	var best_score := -INF
	var pick := [fwd, _near_s, 1.0]
	var tried := 0
	var good := 0
	var best_part := -INF
	var part_pick: Array = []
	for dir_i in 2:
		var pts: Array = fwd if dir_i == 0 else rev
		var near := _near_s if dir_i == 0 else total - _near_s
		var off := -PLAN_REACH
		while off <= PLAN_REACH:
			var s0 := near + off
			off += PLAN_STEP
			if s0 < 0.0 or s0 + ROUTE_LEN + 2.0 > total:
				continue
			tried += 1
			_path = pts
			if not _route_clear(space, s0):
				continue
			for sg: float in [1.0, -1.0]:
				var lens := _lens_clear(space, s0, sg * float(row.side))
				if lens < 1.0:
					# no clean start yet: keep the most-clear one (dense woods and fens may have none at all)
					var part := lens * 100.0 - absf(s0 - near) * 0.2
					if part > best_part:
						best_part = part
						part_pick = [pts, s0, sg]
					continue
				good += 1
				var open := _open_sky(space, s0, sg * float(row.side))
				var score := open * 100.0 - absf(s0 - near) + (60.0 if sg == float(row.get("prefer", 0.0)) else 0.0)
				if score > best_score:
					best_score = score
					pick = [pts, s0, sg]
	if best_score == -INF and not part_pick.is_empty():
		pick = part_pick
		print("REEL plan: no fully clean start; the most-clear one (%.0f%% of steps)" % (best_part + 0.0))
	_path = pick[0]
	_s0 = float(pick[1])
	_s = _s0
	_sign = float(pick[2])
	print("REEL plan: %d starts tried, %d clean; picked %+.0f m from the landmark, side %+.0f, %s" % [tried, good,
		_s0 - (_near_s if _path == fwd else total - _near_s), _sign, "open sky" if best_score > 50.0 else ("covered" if best_score > -INF else "NO CLEAN START")])


func _ground(q: Vector2) -> float:
	return RealmLand.height_at(q.x, q.y)


func _route_clear(space: PhysicsDirectSpaceState3D, s0: float) -> bool:
	var prev := _path_point(s0)
	var py := _ground(prev)
	var d := 1.0
	while d <= ROUTE_LEN:
		var q := _path_point(s0 + d)
		var qy := _ground(q)
		if absf(qy - py) > 0.9:
			return false
		var step := Vector3(q.x - prev.x, 0.0, q.y - prev.y)
		var side := step.normalized().cross(Vector3.UP) * 0.35
		for hgt: float in [0.5, 1.3]:
			for sd: float in [-1.0, 0.0, 1.0]:
				var a := Vector3(prev.x, py + hgt, prev.y) + side * sd
				var b := Vector3(q.x, qy + hgt, q.y) + side * sd
				var rq := PhysicsRayQueryParameters3D.create(a, b)
				rq.exclude = [p.get_rid()]
				if not space.intersect_ray(rq).is_empty():
					return false
		prev = q
		py = qy
		d += 1.0
	return true


## The share (0..1) of the walk's steps at which the lens (on side_deg) sees all of him: his head, chest, hips and feet clear
## both ways along each line (posts, pillars and planks in front of his legs failed the chest-only check: take 2), and no tall
## plant at the lens or across a line (bushes have no collision: the wisp shot's lens stood in one).
func _lens_clear(space: PhysicsDirectSpaceState3D, s0: float, side_deg: float) -> float:
	var ok := 0
	var n := 0
	var d := 0.0
	while d <= ROUTE_LEN:
		var q := _path_point(s0 + d)
		var c := Vector3(q.x, _ground(q), q.y)
		var h := _heading_at(s0 + d)
		var from := _cam_from(c, h, side_deg)
		var clear := not _plant_in_way(Vector2(from.x, from.z), q)
		for hgt: float in [1.7, 1.1, 0.8, 0.3]:
			if not clear:
				break
			var at := c + Vector3.UP * hgt
			var r1 := PhysicsRayQueryParameters3D.create(from, at)
			r1.exclude = [p.get_rid()]
			var r2 := PhysicsRayQueryParameters3D.create(at, from)
			r2.exclude = [p.get_rid()]
			clear = space.intersect_ray(r1).is_empty() and space.intersect_ray(r2).is_empty()
		if clear:
			ok += 1
		n += 1
		d += 1.0
	return float(ok) / float(maxi(n, 1))


## Trees (RealmFlora.trees: crowns a third of their height across) and tall undergrowth (instance_list) near `at`.
func _collect_plants(at: Vector2, r: float) -> void:
	_plants.clear()
	for t: Array in Flora.trees:
		var b: Vector3 = t[0]
		if Vector2(b.x, b.z).distance_to(at) < r:
			_plants.append([Vector2(b.x, b.z), maxf(1.0, float(t[3]) * 0.33)])
	for it: Array in Flora.instance_list():
		var pos: Vector3 = it[1]
		if absf(pos.x - at.x) > r or absf(pos.z - at.y) > r:
			continue
		var nm := String(it[0]).to_lower()
		for k: String in TALL_PLANTS:
			if nm.contains(k):
				_plants.append([Vector2(pos.x, pos.z), 1.0])
				break


## A tall plant at the lens (within its radius + 0.6 m) or across the line from the lens to him (sampled every 0.5 m).
func _plant_in_way(lens: Vector2, him: Vector2) -> bool:
	var len := lens.distance_to(him)
	for pl: Array in _plants:
		var c: Vector2 = pl[0]
		var r: float = pl[1]
		if c.distance_to(lens) < r + 0.6:
			return true
		var t := 0.0
		while t < len - 0.8:                  # (not the last 0.8 m: the plants at his own feet are his path's verge)
			if lens.lerp(him, t / len).distance_to(c) < r * 0.8:
				return true
			t += 0.5
	return false


func _open_sky(space: PhysicsDirectSpaceState3D, s0: float, side_deg: float) -> float:
	var q := _path_point(s0 + ROUTE_LEN * 0.5)
	var from := _cam_from(Vector3(q.x, _ground(q), q.y), _heading_at(s0 + ROUTE_LEN * 0.5), side_deg)
	var rq := PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * 25.0)
	rq.exclude = [p.get_rid()]
	return 1.0 if space.intersect_ray(rq).is_empty() else 0.0


func _heading_at(s: float) -> Vector3:
	var a := _path_point(s)
	var b := _path_point(s + 3.0)
	var d := Vector3(b.x - a.x, 0.0, b.y - a.y)
	return d.normalized() if d.length() > 0.01 else Vector3.FORWARD


## The point `s` metres along the walked polyline (clamped to its ends).
func _path_point(s: float) -> Vector2:
	var acc := 0.0
	for i in _path.size() - 1:
		var a: Vector2 = _path[i]
		var b: Vector2 = _path[i + 1]
		var l := a.distance_to(b)
		if acc + l >= s:
			return a.lerp(b, (s - acc) / maxf(l, 0.001))
		acc += l
	return _path[_path.size() - 1]


## His wish this frame: toward the path LOOK_AHEAD m beyond where he stands on it (he never leaves the track). He is kept out
## of combat facing (a camp's alarm squared him up to his own gameplay camera's yaw: he strafed, back to the lens) and his
## gameplay yaw points down the path, so he always faces the way he walks.
func _steer() -> Vector3:
	p._combat_t = 0.0
	p._lock = null
	var hd := _heading()
	p._yaw = atan2(-hd.x, -hd.z)
	var me := Vector2(p.global_position.x, p.global_position.z)
	var best := INF
	var acc := 0.0
	var at_s := _s
	for i in _path.size() - 1:
		var a: Vector2 = _path[i]
		var b: Vector2 = _path[i + 1]
		var l := a.distance_to(b)
		if acc + l >= _s - 6.0 and acc <= _s + 6.0:
			var q := Geometry2D.get_closest_point_to_segment(me, a, b)
			var d := q.distance_to(me)
			if d < best:
				best = d
				at_s = acc + a.distance_to(q)
		acc += l
	_s = maxf(_s, at_s)
	var tgt := _path_point(_s + LOOK_AHEAD)
	var w := Vector3(tgt.x - me.x, 0.0, tgt.y - me.y)
	return w.normalized() * WALK_K if w.length() > 0.05 else Vector3.ZERO


## The path's direction where he is (flat, unit).
func _heading() -> Vector3:
	var a := _path_point(_s)
	var b := _path_point(_s + 4.0)
	var d := Vector3(b.x - a.x, 0.0, b.y - a.y)
	return d.normalized() if d.length() > 0.01 else Vector3.FORWARD


## A walker who has not moved 0.3 m in his first 20 frames is held by something the rays did not see: his state is logged and
## he restarts 10 m further along the path (the lens snaps with him; the cut's dissolve hides the jump).
func _unstick(kind: String) -> void:
	var moved := Vector2(p.global_position.x, p.global_position.z).distance_to(_path_point(_s0))
	if moved >= 0.3:
		return
	print("REEL stuck %s: v=%s floor=%s mantle=%.2f step=%.2f hang=%s climb=%.2f hollow=%s riding=%s" % [kind, p.velocity.snapped(Vector3.ONE * 0.01),
		p.is_on_floor(), p._mantle_t, p._step_t, p._hang, p._climb_t, p._hollowing, p.riding != null])
	_s0 += 10.0
	_s = _s0
	var q := _path_point(_s0)
	p.teleport(Vector3(q.x, _ground(q) + 0.05, q.y))
	_cam_c = p.global_position


## Compass heading (deg; 0 = north, 90 = west, as the perf tour) to a flat world direction.
func _dir(deg: float) -> Vector3:
	var a := deg_to_rad(deg)
	return Vector3(-sin(a), 0.0, -cos(a))


## The tracking lens: CAM_BACK m beside the wanderer (`side` degrees off straight behind him: 85 = side-on, on the side _sign
## picked clear of walls), CAM_UP m up, drifting `orbit` degrees over the shot, aimed a little behind him and low so the trail
## he leaves (prints in snow and mud, splashes, ash) is in frame. It eases after him (no step bob); never under the land.
func _place_cam(row: Dictionary, k: float, snap := false) -> void:
	var e := k * k * (3.0 - 2.0 * k) * 0.3 + k * 0.7
	var c := p.global_position
	_cam_c = c if snap else _cam_c.lerp(c, 1.0 - exp(-6.0 / 30.0))
	var h := _heading()
	var from := _cam_from(_cam_c, h, _sign * (float(row.side) + float(row.orbit) * e))
	cam.global_position = from
	cam.look_at(_cam_c - h * 0.8 + Vector3.UP * 0.7, Vector3.UP)
	cam.current = true


func _cam_from(c: Vector3, h: Vector3, side_deg: float) -> Vector3:
	var bearing := atan2(-h.x, -h.z) + PI + deg_to_rad(side_deg)
	var from := c + Vector3(-sin(bearing), 0.0, -cos(bearing)) * CAM_BACK + Vector3.UP * CAM_UP
	from.y = maxf(from.y, RealmLand.height_at(from.x, from.z) + 0.8)
	return from


var _layers: Array[CanvasLayer] = []


func _on_node_added(n: Node) -> void:
	if n is CanvasLayer and String(n.name) != "Grade":
		(n as CanvasLayer).visible = false
		_layers.append(n as CanvasLayer)
	elif n is Label3D:
		(n as Label3D).visible = false


func _process(_dt: float) -> void:
	for l in _layers:
		if is_instance_valid(l) and l.visible:
			l.visible = false
	if p != null and p._aim_ring != null and p._aim_ring.visible:
		p._aim_ring.visible = false        # the spell aim circle on the ground reads as HUD


## Every vow the level is owed, sworn now: the vow panel pauses the night when it opens, and a paused night froze him in
## place while the reel's lens kept going (the first planned stills: he stood still, facing the lens). Then never paused.
func _swear_vows() -> void:
	var guard_v := 0
	while Vows.pending() >= 0 and guard_v < 8:
		var tier := Vows.pending()
		Vows.choose(tier, Vows.options(tier)[0])
		guard_v += 1


## HUD, floating words and enemies away (a camp's foes would walk into the shot); vows sworn and the night unpaused.
func _clear() -> void:
	_swear_vows()
	if get_tree().paused:
		get_tree().paused = false
	for c in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if String(c.name) != "Grade":
			(c as CanvasLayer).visible = false
			if not (c as CanvasLayer) in _layers:
				_layers.append(c as CanvasLayer)
	for l in get_tree().root.find_children("*", "Label3D", true, false):
		(l as Label3D).visible = false
	for e in get_tree().get_nodes_in_group(Groups.ENEMY):
		(e as Node).queue_free()


## The footprint layer (core/world/reactive/footprints.gd: `laid` counts every print), to log how many each take laid.
var _laid0 := 0
var _fp: Node = null
func _prints() -> Node:
	if is_instance_valid(_fp):
		return _fp
	for n in get_tree().root.find_children("*", "Node3D", true, false):
		var sc: Script = n.get_script()
		if sc != null and sc.resource_path == "res://core/world/reactive/footprints.gd":
			_fp = n
			return n
	return null


func _director() -> Variant:
	for n in get_tree().root.find_children("*", "Node3D", true, false):
		var s: Script = n.get_script()
		if s != null and s.resource_path == WEATHER_SCRIPT:
			return n.get("director")
	return null
