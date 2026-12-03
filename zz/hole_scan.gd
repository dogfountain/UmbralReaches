extends Node
## W31 (Luke, 30 Nov: "make sure nothing has invisible areas from any direction, like the middle of the 2 floors on the tavern"):
## the places you can walk into or look into, scanned for holes. Boots the real night (world/main.tscn) and, for every room
## (Interiors.rooms(): the Keg, the cottages, the inn...), every acoustic volume (AcousticZones: the Deep Halls, caves, towers, the
## castellum) and the Ossuary's points, stands a camera at a grid of points inside (each level: the eye, high under the ceiling, and
## through the whole height, so the gap between two floors is looked from too) and, for the rooms, round the outside. The camera's own
## environment clears to pure magenta with no sky, fog, glow or tone mapping, so a magenta pixel is a place where nothing is drawn:
## a culled back face, an open edge, a missing wall. Inside, six views (the cube's faces); outside, one view at the building, counted
## inside its outline only (the sky over it is not a hole). Doors and windows that look out at the open sky are counted too: read
## the saved frames.
## A point inside solid stone (its first hits back faces, by physics rays) is skipped: a camera in a wall sees nothing but backs.
##   tools/run_capture.sh godot --path . res://zz/hole_scan.tscn -- [--tag=a] [--only=keg,hall_] [--step=3.0] [--min=12]
## A flagged view is classed: "kind" BACK (drawn again with every culled standard material two-sided, the magenta goes: a surface
## seen from behind), else GAP (physics rays through the magenta hit colliders: nothing drawn where something stands) or OPEN (they
## escape: an opening; windows and doors are expected, read the frame). Points with any back face first, or no floor within 8 m,
## are out of bounds (the void between a hall's rooms) and skipped.
## Output: shots/hole_scan/<tag>/report.jsonl (one line a flagged view: place, point, view, magenta pixels) and a frame per flagged
## view (<place>_<n>_<view>.png), and HOLE_SCAN lines on stdout. --min: magenta pixels (on the 320 x 180 read) a view needs to count.
## --outdoor: the open-air places instead (every world_poi host: POIs, wayside, wonders, landmarks, hidden finds; and every secret
## site), each ringed by cameras at two distances and two heights looking in, counted inside the outline of the place's own meshes.
## Outdoors the sky behind a structure is magenta too: a view counts only when most rays through its magenta hit a collider inside
## the place's box (the stone behind a hole; a ray out past it to the sky or the land beyond is not this place's hole), then BACK or
## GAP as inside; a ring camera that stands inside a rock or a wall (it sees backs) is dropped. --max-r: places wider than this are
## skipped (the towns: their buildings are the rooms' "out" views).
## Outdoors each place is also checked for stone you can walk into (Luke, 1 Dec, the White Pans: "I shouldn't be able to stand in
## here"): points on its visible faces 0.15-2.0 m over the land, a ray from 1.5 m out to 0.3 m behind each; no collider on it is a NOCOL
## point (he can walk 0.3 m into the stone there). A mesh with clusters of them is flagged (HOLE_SCAN nocol: the cells, a metre each, with 3+ points).
## Not a test (no _test suffix): a scan run on demand.

const AcousticZones := preload("res://core/audio/acoustic_zones.gd")
const READ := Vector2i(320, 180)
const DIRS := {"px": Vector3.RIGHT, "nx": Vector3.LEFT, "pz": Vector3.BACK, "nz": Vector3.FORWARD, "py": Vector3.UP, "ny": Vector3.DOWN}

var main: Node
var p: Player
var cam: Camera3D
var tag := "a"
var only := PackedStringArray()
var step := 3.0
var min_px := 12
var out_dir := ""
var jobs: Array = []                 # [place, point, kind ("in"/"out"), box (AABB, world; for "out")]
var flagged := 0
var views := 0
var started := false
var collected := false
var outdoor := false
var max_r := 45.0
var keep := false                    # --keep: a frame of every view (<place>_<n>_<view>.png), for before / after stills
var _probe_box := AABB()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Travel._busy = true
	Settings.cinematics = false              # a discovery scene took the camera mid-scan (1 Dec: "Hold [E] to skip" frames)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
		elif a.begins_with("--step="):
			step = float(a.trim_prefix("--step="))
		elif a.begins_with("--min="):
			min_px = int(a.trim_prefix("--min="))
		elif a == "--keep":
			keep = true
		elif a == "--outdoor":
			outdoor = true
		elif a.begins_with("--max-r="):
			max_r = float(a.trim_prefix("--max-r="))
	out_dir = "res://shots/hole_scan/%s" % tag
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var f := FileAccess.open(out_dir + "/report.jsonl", FileAccess.WRITE)
	if f:
		f.close()
	main = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)


func _process(_d: float) -> void:
	if started:
		return
	if p == null:
		p = get_tree().get_first_node_in_group(Groups.PLAYER) as Player
		return
	if not main.has_meta("realm_done"):
		return
	started = true
	_run()


var _culled: Array[BaseMaterial3D] = []
var _box := AABB()
var _coll_gis: Array = []
const NOCOL_SKIP := ["iron", "glass", "lamp", "flame", "cloth", "leaf", "grass", "water", "brine", "moss", "flora", "card", "glow", "halo",
	"fern", "reed", "petal", "web", "rope", "chain", "candle", "wax", "ember", "fire", "smoke", "mist", "decal", "ivy", "vine", "foliage",
	"heather", "litter", "brush", "twig", "shrub", "bush", "tuft", "flower", "herb", "weed", "mushroom", "bone", "skull", "tree"]
var _up_name := ""


## The standard materials in the tree that cull back faces (overrides, surface overrides, meshes' and multimeshes' own).
func _gather_culled(gis: Array) -> void:
	var seen := {}
	_culled.clear()
	for gi: Node in gis:
		var mats: Array = [(gi as GeometryInstance3D).material_override]
		var mesh: Mesh = null
		if gi is MeshInstance3D:
			mesh = (gi as MeshInstance3D).mesh
			for i in (gi as MeshInstance3D).get_surface_override_material_count():
				mats.append((gi as MeshInstance3D).get_surface_override_material(i))
		elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh != null:
			mesh = (gi as MultiMeshInstance3D).multimesh.mesh
		if mesh != null:
			for i in mesh.get_surface_count():
				mats.append(mesh.surface_get_material(i))
		for m in mats:
			if m is BaseMaterial3D and (m as BaseMaterial3D).cull_mode == BaseMaterial3D.CULL_BACK and not seen.has(m):
				seen[m] = true
				_culled.append(m)


func _two_sided(on: bool) -> void:
	for m in _culled:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED if on else BaseMaterial3D.CULL_BACK


func _count(img: Image, rect: Rect2i) -> int:
	var small := img.duplicate() as Image
	small.resize(READ.x, READ.y, Image.INTERPOLATE_NEAREST)
	var n := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var c := small.get_pixel(x, y)
			if c.r > 0.92 and c.g < 0.08 and c.b > 0.92:
				n += 1
	return n


var _probe_px: Array[Vector2] = []
var _probe_hits := 0
var _probe_inside := false


## How many of the six axis rays from `q` meet the back of a surface first (a point inside a rock or a wall sees backs).
func _backs(space: PhysicsDirectSpaceState3D, q: Vector3) -> int:
	var n := 0
	for d: Vector3 in DIRS.values():
		var a := PhysicsRayQueryParameters3D.create(q, q + d * 30.0)
		a.hit_back_faces = true
		a.hit_from_inside = true
		var ha := space.intersect_ray(a)
		if ha.is_empty():
			continue
		var b := PhysicsRayQueryParameters3D.create(q, q + d * 30.0)
		var hb := space.intersect_ray(b)
		if hb.is_empty() or (hb.position as Vector3).distance_to(q) > (ha.position as Vector3).distance_to(q) + 0.01:
			n += 1
	return n


func _physics_process(_d: float) -> void:
	if not _coll_gis.is_empty():
		_nocol(_coll_gis)
		_coll_gis = []
	if started and not collected and cam != null:
		_collect()
		collected = true
	if _probe_hits < 0:
		var space := cam.get_world_3d().direct_space_state
		var vs := get_viewport().get_visible_rect().size
		var hits := 0
		for q: Vector2 in _probe_px:
			var sp := q / Vector2(READ) * vs
			var o := cam.project_ray_origin(sp)
			var r := PhysicsRayQueryParameters3D.create(o, o + cam.project_ray_normal(sp) * 300.0)
			r.hit_back_faces = true
			var hit := space.intersect_ray(r)
			var cname := String((hit.collider as Node).name) if not hit.is_empty() and hit.collider is Node else ""
			if outdoor and cname in ["FloraBody", "TerrainBody"]:
				continue                             # a tree's trunk capsule through a gap in its crown, the land: not the place's stone
			if not hit.is_empty() and (not _probe_box.has_volume() or _probe_box.grow(0.3).has_point(hit.position)):
				hits += 1
		_probe_hits = hits
		_probe_inside = outdoor and _backs(space, cam.global_position) >= 2


func _want(name: String) -> bool:
	if only.is_empty():
		return true
	for o in only:
		if name.contains(o):
			return true
	return false


func _run() -> void:
	cam = Camera3D.new()
	cam.fov = 90.0
	cam.near = 0.05
	cam.far = 400.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(1, 0, 1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.5, 0.5)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = false
	env.volumetric_fog_enabled = false
	env.glow_enabled = false
	env.ssao_enabled = false
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	env.adjustment_enabled = false
	cam.environment = env
	cam.attributes = CameraAttributesPractical.new()
	get_tree().root.add_child(cam)
	cam.make_current()
	p.process_mode = Node.PROCESS_MODE_DISABLED
	p.visible = false
	for cl in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(cl as CanvasLayer).visible = false           # the HUD, the narration and the title card cover what the scan reads
	while not collected:                         # the points' physics rays run in a physics step (_physics_process): the space is
		await get_tree().process_frame           # only readable there with physics on its own thread
	print("HOLE_SCAN %d points" % jobs.size())
	var last_place := ""
	for j: Array in jobs:
		var place := String(j[0])
		var at: Vector3 = j[1]
		p.global_position = at - Vector3.UP * 1.5
		cam.global_position = at
		if place != last_place:
			last_place = place
			_box = j[3]
			for i in 90:                             # the place streams in round the parked wanderer
				await get_tree().process_frame
			# outdoors only the place's own geometry: a sky shell or the weather's box round the camera, drawn two-sided, covers the
			# sky's magenta and every view read BACK
			var gis := _place_gis(j[5] if j.size() > 5 else null, _box) if outdoor else get_tree().root.find_children("*", "GeometryInstance3D", true, false)
			_gather_culled(gis)
			if outdoor and not gis.is_empty():
				_coll_place = place
				_coll_c = _box.get_center()
				_coll_gis = gis
				while not _coll_gis.is_empty():
					await get_tree().physics_frame
		_up_name = String(j[4]) if j.size() > 4 else ""
		if String(j[2]) == "in":
			for dn: String in DIRS:
				var d: Vector3 = DIRS[dn]
				cam.look_at(at + d, Vector3.FORWARD if absf(d.y) > 0.9 else Vector3.UP)
				await _shoot(place, at, dn, Rect2i(Vector2i.ZERO, READ))
		else:
			var box: AABB = j[3]
			_box = box
			cam.look_at(box.get_center(), Vector3.UP)
			await _shoot(place, at, "at", _outline(box))
	print("HOLE_SCAN done: %d views, %d flagged" % [views, flagged])
	get_tree().quit()


## The screen rectangle (in READ pixels) that `box` covers from the camera.
func _outline(box: AABB) -> Rect2i:
	var vs := get_viewport().get_visible_rect().size
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in 8:
		var c := box.get_endpoint(i)
		if cam.is_position_behind(c):
			continue
		var s := cam.unproject_position(c) / vs * Vector2(READ)
		lo = lo.min(s)
		hi = hi.max(s)
	if lo.x > hi.x:
		return Rect2i()
	var r := Rect2i(Vector2i(lo.floor()), Vector2i((hi - lo).ceil()))
	return r.intersection(Rect2i(Vector2i.ZERO, READ))


func _shoot(place: String, at: Vector3, view: String, rect: Rect2i) -> void:
	cam.make_current()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	views += 1
	if rect.size.x <= 0 or rect.size.y <= 0:
		return
	var img := get_viewport().get_texture().get_image()
	if keep:
		img.save_png(ProjectSettings.globalize_path(out_dir + "/%s_%d_%s.png" % [place.validate_filename(), views, view]))
	var small := img.duplicate() as Image
	small.resize(READ.x, READ.y, Image.INTERPOLATE_NEAREST)
	var n := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var c := small.get_pixel(x, y)
			if c.r > 0.92 and c.g < 0.08 and c.b > 0.92:
				n += 1
	if n < min_px:
		return
	# from behind or nothing there: the same view with every culled standard material drawn two-sided. Magenta that goes is a
	# surface seen from its back (BACK: the fix is its winding, or a two-sided material); what stays has nothing drawn at all
	_two_sided(true)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var n2 := _count(get_viewport().get_texture().get_image(), rect)
	_two_sided(false)
	# solid or open: rays through up to 24 of the magenta pixels (in the next physics step). A ray that hits a collider passes
	# through something that is there but draws nothing (a culled back, a missing face): a HOLE. One that escapes to 300 m looks out
	# through an opening (a window, a door, a gap with no wall in it either): OPEN, read the frame.
	var px: Array[Vector2] = []
	var stride := maxi(1, n / 24)
	var k := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var c2 := small.get_pixel(x, y)
			if c2.r > 0.92 and c2.g < 0.08 and c2.b > 0.92:
				if k % stride == 0 and px.size() < 24:
					px.append(Vector2(x, y))
				k += 1
	_probe_px = px
	_probe_box = _box if outdoor else AABB()
	_probe_hits = -1
	while _probe_hits < 0:
		await get_tree().physics_frame
	var solid := _probe_hits
	if _probe_inside:
		return                                       # the ring camera stood inside a rock or a wall: it sees backs, not holes
	var kind := "BACK" if n2 < n / 2 else ("GAP" if solid * 2 > px.size() else "OPEN")
	if outdoor and solid * 2 <= px.size():
		return                                       # the sky (or the land past the place) behind it: a hole has the place's own stone behind it
	flagged += 1
	var fn := "%s_%d_%s.png" % [place.validate_filename(), views, view]
	img.save_png(ProjectSettings.globalize_path(out_dir + "/" + fn))
	var line := JSON.stringify({"place": place, "at": [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01)], "view": view, "magenta": n,
		"up": _up_name,
		"two_sided": n2, "solid": solid, "probed": px.size(),
		"kind": kind, "frame": fn})
	var f := FileAccess.open(out_dir + "/report.jsonl", FileAccess.READ_WRITE)
	if f:
		f.seek_end()
		f.store_line(line)
		f.close()
	print("HOLE_SCAN flag ", line)


# --- the points -------------------------------------------------------------------------------------------------------------
func _collect() -> void:
	if outdoor:
		_collect_outdoor()
		return
	var rooms: Dictionary = Interiors.rooms()
	for id: String in rooms:
		var nm := "room_" + id
		if not _want(nm):
			continue
		var r: Dictionary = rooms[id]
		var xf: Transform3D = (r.inv as Transform3D).affine_inverse()
		var h: Vector3 = r.half
		var nx := clampi(int(ceil(h.x * 2.0 / step)), 1, 6)
		var nz := clampi(int(ceil(h.z * 2.0 / step)), 1, 6)
		var ny := clampi(int(ceil(h.y * 2.0 / 1.4)), 2, 6)
		for ix in nx:
			for iz in nz:
				for iy in ny:
					var l := Vector3(-h.x + (float(ix) + 0.5) * h.x * 2.0 / float(nx), -h.y + (float(iy) + 0.5) * h.y * 2.0 / float(ny),
						-h.z + (float(iz) + 0.5) * h.z * 2.0 / float(nz))
					_in(nm, xf * l)
		var box := AABB()
		for i in 8:
			var c := xf * (AABB(-h, h * 2.0).get_endpoint(i))
			box = AABB(c, Vector3.ZERO) if i == 0 else box.expand(c)
		# from outside the whole building is counted: a room's box is one storey, and what lies over it (the floor band between two
		# storeys, a jettied upper storey, the eaves: "the middle of the 2 floors on the tavern") was outside the outline before
		if box.end.y < _ground(box.get_center()) + 0.5:
			continue                                 # a buried room (a hall's, a cave's): nobody sees it from outside
		var whole := AABB(box.position - Vector3(0.6, 0.0, 0.6), box.size + Vector3(1.2, 4.0, 1.2))
		var rr := maxf(box.size.x, box.size.z) * 0.5 + 4.0
		for k in 8:
			var a := TAU * float(k) / 8.0
			var q := box.get_center() + Vector3(cos(a), 0.0, sin(a)) * rr
			q.y = _ground(q) + 1.7
			jobs.append([nm, q, "out", whole])
			var q2 := box.get_center() + Vector3(cos(a), 0.0, sin(a)) * (maxf(box.size.x, box.size.z) * 0.5 + 1.2)
			q2.y = _ground(q2) + 1.6                  # close under the eaves, looking up at the band between the storeys
			jobs.append([nm, q2, "out", whole])
	var k2 := 0
	for z: Array in AcousticZones._zones:
		var bx: AABB = z[0]
		var nm2 := "vol_%02d_%s" % [k2, String(z[2])]
		k2 += 1
		if not _want(nm2) or bx.size.length() > 260.0:
			continue
		var nx2 := clampi(int(ceil(bx.size.x / (step * 1.6))), 1, 7)
		var nz2 := clampi(int(ceil(bx.size.z / (step * 1.6))), 1, 7)
		var ny2 := clampi(int(ceil(bx.size.y / 2.0)), 1, 5)
		for ix in nx2:
			for iz in nz2:
				for iy in ny2:
					_in(nm2, bx.position + bx.size * Vector3((float(ix) + 0.5) / float(nx2), (float(iy) + 0.5) / float(ny2), (float(iz) + 0.5) / float(nz2)))
	for o: Array in _oss():
		if _want(String(o[0])):
			_in(String(o[0]), OssFrame.w(o[1] as Vector3) + Vector3.UP * 1.6)


func _oss() -> Array:
	var Hall := preload("res://world/areas/ossuary/oss_hall.gd")
	return [["oss_landing", OssFrame.LANDING], ["oss_bridge_mid", Vector3(7.0, 12.6, -34.0)], ["oss_gate_hall", Vector3(22.0, 12.6, -34.0)],
		["oss_gallery_n", Vector3(20.0, 8.4, -50.0)], ["oss_gallery_s", Vector3(20.0, 8.4, -70.0)], ["oss_pit", Vector3(16.0, 4.2, -80.0)],
		["oss_pit_far", Vector3(16.0, 4.2, -92.0)], ["oss_chapel", Vector3(18.0, 4.2, -104.0)], ["oss_deep_drum", Vector3(18.0, -2.0, -78.0)],
		["oss_deep_arena", Vector3(15.5, -2.0, -68.0)], ["oss_stair_top", Vector3(31.2, 4.2, -88.0)],
		["oss_stair_foot", Vector3(34.4, Hall.FLOOR_Y, Hall.DOOR_Z)], ["oss_hall_floor", Hall.at(Hall.door_ang(), 14.0)], ["oss_hall_centre", Hall.C]]


## A point inside a place: kept if it is in the open (not inside stone: most of its six rays' first hits are front faces).
func _in(nm: String, q: Vector3) -> void:
	var space := cam.get_world_3d().direct_space_state
	var backs := 0
	for d: Vector3 in DIRS.values():
		var a := PhysicsRayQueryParameters3D.create(q, q + d * 30.0)
		a.hit_back_faces = true
		a.hit_from_inside = true
		var ha := space.intersect_ray(a)
		if ha.is_empty():
			continue
		if (ha.position as Vector3).distance_to(q) < 0.05:
			backs += 1
			continue
		var b := PhysicsRayQueryParameters3D.create(q, q + d * 30.0)
		b.hit_back_faces = false
		var hb := space.intersect_ray(b)
		if hb.is_empty() or (hb.position as Vector3).distance_to(q) > (ha.position as Vector3).distance_to(q) + 0.01:
			backs += 1
	# in the open between rooms (inside the hill, outside every room): its first hits are the backs of walls, or there is no floor
	var down := PhysicsRayQueryParameters3D.create(q, q + Vector3.DOWN * 8.0)
	down.hit_back_faces = false
	if backs >= 1 or space.intersect_ray(down).is_empty():
		return
	# buried outside every room (between a hall's ceiling slabs and the hill, where nobody goes): straight up, the land itself is
	# the first thing hit. In a room the first is its ceiling; in the open, nothing
	var up := space.intersect_ray(PhysicsRayQueryParameters3D.create(q, q + Vector3.UP * 60.0))
	var up_name := String((up.collider as Node).name) if not up.is_empty() and up.collider is Node else ""
	if up_name == "TerrainBody":
		return
	# a room (Interiors) is roofed: its points have a ceiling over them within 15 m (on top of a hall's ceiling slab, inside the hill,
	# there is none: the ground over a hall is cut away at its stair)
	if nm.begins_with("room_") and (up.is_empty() or (up.position as Vector3).y - q.y > 15.0):
		return
	jobs.append([nm, q, "in", AABB(), up_name])


func _ground(q: Vector3) -> float:
	var space := cam.get_world_3d().direct_space_state
	var r := space.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 60.0, q + Vector3.DOWN * 80.0))
	return float((r.position as Vector3).y) if not r.is_empty() else q.y


## The open-air places: [name, centre, radius, node] from the world_poi hosts and the secret sites. Each is ringed: 8 bearings, at
## its edge + 2 m and further out, from eye height and from above, every camera looking at the middle of its meshes' box.
func _collect_outdoor() -> void:
	var places: Array = []
	for h in get_tree().get_nodes_in_group("world_poi"):
		if h.has_meta("centre"):
			places.append(["poi_" + String(h.get_meta("poi", h.name)), h.get_meta("centre"), float(h.get_meta("radius", 12.0)), h])
	for s: Dictionary in preload("res://core/life/secrets/state.gd").sites:
		if s.has("at") and s.get("node") is Node3D:
			places.append(["sec_" + String(s.id), s.at, float(s.get("r", 8.0)), s.node])
	var skipped := 0
	for pl: Array in places:
		var nm := String(pl[0])
		var c: Vector3 = pl[1]
		var r := float(pl[2])
		if not _want(nm):
			continue
		if r > max_r:
			skipped += 1
			continue
		var box := _mesh_box(pl[3] as Node, c, r)
		if not box.has_volume():
			# a host with no meshes of its own (the wayside places: their build streams in by cells, after this): the ground round its
			# centre, its geometry gathered there once it has streamed in (_place_gis)
			box = AABB(c - Vector3(r * 0.6, 0.3, r * 0.6), Vector3(r * 1.2, 3.5, r * 1.2))
			pl[3] = null
		var cb := box.get_center()
		var half := maxf(box.size.x, box.size.z) * 0.5
		for k in 8:
			var a := TAU * float(k) / 8.0 + 0.2
			var dir := Vector3(cos(a), 0.0, sin(a))
			for dist: float in [half + 2.0, half * 1.6 + 8.0]:
				var q := cb + dir * dist
				var g := _ground(q)
				for hy: float in [1.6, 1.6 + box.size.y * 0.7]:
					jobs.append([nm, Vector3(q.x, g + hy, q.z), "out", box, "", pl[3]])
	print("HOLE_SCAN outdoor: %d places, %d wider than %.0f m skipped" % [places.size(), skipped, max_r])


## The world box of the meshes under `n` within `r` (horizontally) of `c`: the place's own build, not the land round it.
func _mesh_box(n: Node, c: Vector3, r: float) -> AABB:
	var box := AABB()
	var any := false
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if not mi.is_visible_in_tree() or mi.mesh == null:
			continue
		var b := mi.global_transform * mi.get_aabb()
		if b.size.length() > r * 4.0 or Vector2(b.get_center().x - c.x, b.get_center().z - c.z).length() > r:
			continue
		box = b if not any else box.merge(b)
		any = true
	return box


var _coll_place := ""


## A place's drawn geometry: its host's when the host holds meshes, else whatever stands in `box` (a wayside place's cell build).
func _place_gis(n: Variant, box: AABB) -> Array:
	if n is Node and is_instance_valid(n):
		return (n as Node).find_children("*", "GeometryInstance3D", true, false)
	var out: Array = []
	for gi in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var g := gi as GeometryInstance3D
		if g is MultiMeshInstance3D:
			out.append(g)                            # a cell's batch: _nocol keeps its instances inside the box
			continue
		var b := g.global_transform * g.get_aabb()
		if b.get_longest_axis_size() < 40.0 and box.grow(1.0).intersects(b):
			out.append(g)
	return out
var _coll_c := Vector3.ZERO


## Visible faces of the place's solid meshes with no collider at them (see the header). In a physics step.
func _nocol(gis: Array) -> void:
	var space := cam.get_world_3d().direct_space_state
	var inbox := _box.grow(1.0)
	for m: Node in gis:
		if not is_instance_valid(m):
			continue
		var mi := m as GeometryInstance3D
		var lname := String(mi.name).to_lower()
		if not mi.is_visible_in_tree() or NOCOL_SKIP.any(func(w: String) -> bool: return lname.contains(w)):
			continue
		var mesh: Mesh = (mi as MeshInstance3D).mesh if mi is MeshInstance3D else null
		var xfs: Array[Transform3D] = [mi.global_transform]
		if mi is MultiMeshInstance3D and (mi as MultiMeshInstance3D).multimesh != null:
			var mm := (mi as MultiMeshInstance3D).multimesh   # the kit's stone boxes drawn as block models (GroundedKit.blocks)
			mesh = mm.mesh
			xfs.clear()
			for ii in mm.instance_count:
				var ixf := mi.global_transform * mm.get_instance_transform(ii)
				if inbox.has_point(ixf.origin):
					xfs.append(ixf)
		if mesh == null or xfs.is_empty():
			continue
		var f := mesh.get_faces()
		var cells := {}
		var bad := 0
		var tried := 0
		for xf: Transform3D in xfs:
			for t in range(0, f.size(), 3):
				var a := xf * f[t]
				var b := xf * f[t + 1]
				var c := xf * f[t + 2]
				var cr := (b - a).cross(c - a)
				if cr.length() < 0.08:                     # under ~0.04 m2: a chip, a pebble, a moulding
					continue
				var nn := -cr.normalized()                 # outward (Godot's front faces wind clockwise: Plane(a, b, c))
				var q := (a + b + c) / 3.0
				var h := q.y - RealmLayout.ground(space, q.x, q.z)
				if h < 0.15 or h > 2.0:
					continue
				tried += 1
				# from 1.5 m out to 0.3 m in: a collider anywhere on it (a coarse hull standing proud of the face included) holds the
				# wanderer out; none, and he walks 0.3 m or more into the stone
				var r1 := PhysicsRayQueryParameters3D.create(q + nn * 1.5, q - nn * 0.3)
				r1.hit_back_faces = true
				if space.intersect_ray(r1).is_empty():
					bad += 1
					var cell := Vector3i(q.floor())
					cells[cell] = int(cells.get(cell, 0)) + 1
		var hot: Array = []
		for cell: Vector3i in cells:
			if int(cells[cell]) >= 3:
				hot.append([cell.x, cell.y, cell.z, cells[cell]])
		if hot.is_empty():
			continue
		flagged += 1
		var line := JSON.stringify({"place": _coll_place, "kind": "NOCOL", "box_c": [roundi(_coll_c.x), roundi(_coll_c.z)], "mesh": String(mi.get_path()).right(60), "bad": bad, "of": tried, "cells": hot.slice(0, 12)})
		var fo := FileAccess.open(out_dir + "/report.jsonl", FileAccess.READ_WRITE)
		if fo:
			fo.seek_end()
			fo.store_line(line)
			fo.close()
		print("HOLE_SCAN nocol ", line)
