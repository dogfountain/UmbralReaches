extends RefCounted
## Realm module "bosses" (docs/REALM_PLAN.md): the progression rebuilt into the new layout.
##   - Thorn Henge on its hill at RealmLayout.HENGE_C, its pilgrim stair from west_way's end
##   - the Ossuary's quarry (under the Waiting Field, RealmLayout.OSSUARY): its ground is cut by
##     RealmLayout.oss_pit_shape; the pit and the Pilgrims' Landing are registered here as keep-out sites
##     (before the terrain stamp, the lore and the flora). The tiers are built by the Ossuary itself
##     (world/areas/ossuary/ossuary.gd), which is streamed
##   - the four checkpoint braziers (not the spawn one) moved onto the new map
##   - camps: EnemySpawner.seed_realm (world/main.gd), planted once the Realm is built
## The summit ward stays where SummitDress makes it (RealmLayout.SUMMIT_WARD, the Crossing's head).

const ScalePilot := preload("res://core/world/realm/scale_pilot.gd")
const Land := preload("res://core/world/realm/realm_land.gd")
const EmberPost := preload("res://core/world/ember_post.gd")

static var _dry := {}                    ## fire name -> its xz, nudged off the drawn water (_dry_pad), for the reseat

## Checkpoint braziers: Zone/Braziers/<name> (kindle memory is by node name, so names are kept: StairFoot is the meadow fire).
## [xz, the point the fire faces (the respawn spot is 1.8 m that way)]
const BRAZIERS := {
	"StairFoot": [Vector2(-7.5, -19.5), Vector2(-2.5, -19.5)],        # the meadow fire, at north_lane's end (the first act's first fire; the Crossing has its own)
	"Shrine": [Vector2(-70.0, -25.3), Vector2(-72.5, -21.0)],          # the Glimmer Glade, 1.7 m off west_way's edge in the crook of its last bend (it stood on the bend itself); it faces the road, its ember post on the bank behind
	"Landing": [Vector2(126.0, -70.5), Vector2(120.0, -74.5)],       # the Barrow Field, where fen_descent starts
	"Threshold": [Vector2(78.67, -101.6), Vector2(83.67, -100.7)],     # (1 Dec: 3 m east, its ember post stood in the water) on the fen, where fen_descent ends: the fen's own fire by the Sinking Ground and the Lay Brothers' Stair's foot (the Ossuary's fen door stood above it until the Ossuary moved), a checkpoint, off fen_descent (was (47, -55), half a metre off the Lay Brothers' Stair's foot: the climb glanced off it; it faces east so the ember post stands south of the brazier, off the path)
}
## r34 places (docs/r34/places.md): one fire for each new region (RealmLayout.SLOTS "fire"), so the
## Ember Road and the checkpoints keep the same spacing over the doubled ground. Copies of a valley
## fire, made unlit under Zone/Braziers (kindle memory is by name; restored here, as the scene's own
## restore ran before these existed). Their names on the Road and the map come from the region.
## Camps keep 13 m off them (the enemies pass). [xz, the point the fire faces]
const R34_FIRES := {
	"QuarryFire": [Vector2(-183.5, -151.5), Vector2(-189.5, -152.5)],     # the quarry's mouth, beside west_track's end
	"HoldsFire": [Vector2(-253.5, 6.75), Vector2(-248.5, 6.25)],        # the Rooted Holds, west of west_track (the holds stand east of it)
	"FoundryFire": [Vector2(184.5, -130.5), Vector2(189.5, -128.5)],      # moor_track's end, under the first slag heap
	"MoorFire": [Vector2(189.0, -28.5), Vector2(195.0, -29.5)],           # beside moor_track, under the tor
	"OrchardFire": [Vector2(-148.5, 139.5), Vector2(-155.5, 139.5)],     # beside orchard_lane
	"FieldFire": [Vector2(-29.0, 167.0), Vector2(-27.7, 162.2)],            # the Waiting Field's gate, off necropolis_way; it faces back up the way, so its ember post stands on the field's side (facing the field, the post was in the track)
	"MereFire": [Vector2(156.77, 138.83), Vector2(151.77, 136.83)],        # the mere's north bank, by mere_causeway (1 Dec: 7.5 m up the bank; at (153.9, 131.9) the bowl's edge and the ember post stood in the water, _dry_pad)
	"CrossingFire": [Vector2(-5.0, -2.0) + Endgame.O2, Vector2(0.0, -2.0) + Endgame.O2],   # the Crossing's foot, by rift_rim (the far north-east: Endgame)
	# --- south marches ---
	"OakFire": [Vector2(-89.0, 258.0), Vector2(-95.0, 258.0)],          # beside downs_track (4 m south of its bend: at z 192 the track ran through the fire), in the Grandmother Oak's shade (the door looks this way); off the Charnel Abbey's tower (-44 was its foot)
	"WellFire": [Vector2(80.0, 281.9), Vector2(88.0, 284.5)],           # beside downs_track (4 m south of its bend), on the way to the Well's rim and the descent gate
	# --- west marches ---
	"WeirfordFire": [Vector2(-294.0, 94.5), Vector2(-297.0, 97.5)],     # the town square, east of the bridge
	"SorrowFire": [Vector2(-286.2, -46.5), Vector2(-292.2, -48.5)],     # a ford on weir_track (1.2 m further off it than its slot: the bowl's foot was on the track's edge)
	"HierarchFire": [Vector2(-289.5, -136.5), Vector2(-299.5, -136.5)],   # where weir_track reaches the old valley, by the empty plinth (4 m off the line, where it meets crowns_west)
	"SiegeFire": [Vector2(-324.0, 124.5), Vector2(-318.0, 127.5)],        # beside siege_track outside the palisade's north gate (6 m off the line; 1 Dec: 3 m east, its ember post stood in the water)
	# --- the east marches ---
	"StillwaterFire": [Vector2(330.0, 61.5), Vector2(324.0, 49.5)],    # the lake's south shore, off spire_track
	"AnchorFire": [Vector2(316.0, -165.5), Vector2(313.0, -182.5)],     # the foot of the cliff, beside the bend of anchor_track (it stood on the track itself)
	"SaltFire": [Vector2(327.0, 130.5), Vector2(323.0, 128.5)],          # Saltmarket's yard
	# --- the Far Reaches (RealmReaches.SLOTS "fire") ---
	"GreyfellFire": [Vector2(-465.0, -115.5), Vector2(-467.0, -125.5)],   # fell_track's head, under the keep's crag
	"LanternFire": [Vector2(-438.0, 4.5), Vector2(-444.0, 6.5)],      # beside fell_track in a lit clearing
	"BarrowFire": [Vector2(-477.0, 127.5), Vector2(-482.0, 127.5)],       # barrow_track at the ridge's north end
	"ReedFire": [Vector2(-474.0, 436.5), Vector2(-480.0, 432.5)],       # Reedholm's landing
	"FallowFire": [Vector2(-219.0, 421.5), Vector2(-225.0, 425.5)],     # Fallowmere's green
	"ArchesFire": [Vector2(-36.0, 460.5), Vector2(-36.0, 464.5)],       # beside arches_way under the arches
	"SouthwoodFire": [Vector2(225.0, 427.5), Vector2(225.0, 433.5)],    # beside arches_way at the wood's edge
	"BellfallFire": [Vector2(483.0, 127.5), Vector2(479.0, 123.5)],       # bellfall_way at the crater's west lip (under Lastlight's south wall)
	"LastlightFire": [Vector2(477.75, 66.75), Vector2(487.25, 61.25)],      # Lastlight's yard, between the gates (off bell_track), facing the inn
	"NaveFire": [Vector2(444.0, 151.5), Vector2(441.0, 157.5)],         # nave_track on the mere's north shore
	"CairnFire": [Vector2(450.0, 412.5), Vector2(454.0, 408.5)],        # southwood_way's end on the heath
}


static func build(root: Node) -> void:
	var t0 := Time.get_ticks_msec()
	ThornHenge.use_realm()
	ThornHenge.build(root)
	_reserve_raids()
	# the six watch posts and five horse posts are built with the camps, after everything that would stand in their rings: claimed now
	var space := (root as Node3D).get_world_3d().direct_space_state
	(load("res://core/world/watch/watch_posts.gd") as GDScript).call("claim", space)
	(load("res://core/world/mount/stables.gd") as GDScript).call("claim", space)
	_braziers(root)
	_ossuary_sites()
	# r30: the watchtower's ground (RealmWayfinding builds it after the flora; reserved now so the
	# stamp levels it and nothing grows there)
	(load("res://core/world/realm/realm_wayfinding.gd") as GDScript).call("reserve_tower", root)
	# r31: the places worth leaving the road for (realm_pois.gd) reserve their ground the same way
	(load("res://core/world/realm/realm_pois.gd") as GDScript).call("reserve", root)
	root.set_meta("realm_bosses_done", true)
	_reseat_braziers_later(root)            # not awaited: runs on after the stamp and flora
	print("REALM bosses: henge at %s, braziers %s (%d ms)" % [
		ThornHenge.C, BRAZIERS.keys(), Time.get_ticks_msec() - t0])


## r34 layout: the raid floors (RealmLayout.RAIDS) as sites, registered before the stamp, lore and flora
## so nothing is planted on them: the henge's a level terrace (cut and fill to its y), the summit's a
## cut-only round zone (its deck is built over the chasm). The boss agents build inside them.
static func _reserve_raids() -> void:
	for r: Dictionary in RealmLayout.RAIDS:
		var n := "raid_" + String(r.id)
		if String(r.mode) == "level":
			WorldLanes.register_terrace(n, r.c, float(r.r), float(r.y))
		else:
			# the summit's own monument (SummitDress) already stands in it
			WorldLanes.register_zone(n, r.c, float(r.r), float(r.y), float(r.y) - 0.8, ["SummitAltar"])
		if r.has("rx"):
			# an elliptical floor's wings east and west and its far ends (one circle its width would take in what lies
			# north and south of it: the platform, the cliff), so nothing grows or is placed under them
			var rr := float(r.r)
			var rxx := float(r.rx)
			for sgn: float in [-1.0, 1.0]:
				var tag := "_e" if sgn > 0.0 else "_w"
				for part: Array in [[rxx - rr * 0.85, rr * 0.85 + 1.5, ""], [rxx - rr * 0.45, rr * 0.5 + 2.0, "e"]]:
					var cc: Vector2 = (r.c as Vector2) + Vector2(sgn * float(part[0]), 0.0)
					if String(r.mode) == "level":
						WorldLanes.register_terrace(n + tag + String(part[2]), cc, float(part[1]), float(r.y))
					else:
						WorldLanes.register_zone(n + tag + String(part[2]), cc, float(part[1]), float(r.y), float(r.y) - 0.8, ["SummitAltar"])


## r34 places: every placed fire's name (the valley's four, then the new regions' seven).
static func fire_names() -> Array[String]:
	var out: Array[String] = []
	for n: String in BRAZIERS:
		out.append(n)
	for n: String in R34_FIRES:
		out.append(n)
	return out


static func _fire(n: String) -> Array:
	var f: Array = BRAZIERS[n] if BRAZIERS.has(n) else R34_FIRES[n]
	return [ScalePilot.xz(f[0]), ScalePilot.xz(f[1])]            # Weirford's fire moves with its square (scale_pilot.gd)


## r34 places: the new regions' fires, copied from a valley fire and left cold (kindles restored).
static func _r34_fires(root: Node) -> void:
	var holder := root.get_node_or_null("Zone/Braziers")
	var src := root.get_node_or_null("Zone/Braziers/StairFoot") as Brazier
	if holder == null or src == null:
		return
	for n: String in R34_FIRES:
		if holder.get_node_or_null(n) != null:
			continue
		var b := src.duplicate() as Brazier
		b.name = n
		b.start_lit = false
		holder.add_child(b)
		if b.lit:
			b._set_lit(false, false)
		if Travel.was_lit(n):
			b.kindle_quiet()


## Ground under xz: the median of five rays (the terrain, or the macro shape before it exists).
static func _ground(space: PhysicsDirectSpaceState3D, p: Vector2, r := 0.6) -> float:
	var hs: Array[float] = []
	for o: Vector2 in [Vector2.ZERO, Vector2(r, 0), Vector2(-r, 0), Vector2(0, r), Vector2(0, -r)]:
		hs.append(RealmLayout.ground(space, p.x + o.x, p.y + o.y))
	hs.sort()
	return hs[2]


static func _braziers(root: Node) -> void:
	var space := (root as Node3D).get_world_3d().direct_space_state
	_r34_fires(root)
	for n: String in fire_names():
		var b := root.get_node_or_null("Zone/Braziers/" + n) as Node3D
		if b == null:
			push_warning("RealmBosses: no brazier " + n)
			continue
		var at: Vector2 = _dry_pad(n, space, _fire(n)[0])
		var face: Vector2 = _fire(n)[1] + (at - _fire(n)[0])
		var g := _ground(space, at)
		b.global_position = Vector3(at.x, g - 0.12, at.y)            # set into the ground like SeatProps.plant_solid
		var d := face - at
		b.global_rotation = Vector3(0.0, atan2(d.x, d.y), 0.0)        # local +z (the respawn side) towards `face`
		b.set_meta("site", "brazier_" + n.to_lower())                 # the pad below is its own
		# a small pad: the stamp shaves bumps off it, flora and lore keep their things out of the fire
		WorldLanes.register_site("brazier_" + n.to_lower(), Rect2(at - Vector2(1.4, 1.4), Vector2(2.8, 2.8)), g, g - 0.02)
		# the ember post's footing and the ground round it where the wanderer stands to use it (2 Dec, zz/ember_post_test: the pad
		# above ends 0.9 m short of the post, and since the 1 Dec collide audit the turf's stones are solid (FloraBody, WORLD): one
		# beside the Mere fire's post hid it from the sight ray and threw him off). Open-air (cut = floor): the land is not cut
		var o3: Vector3 = Basis(Vector3.UP, atan2(d.x, d.y)) * (EmberPost.SEAT_OFFSETS.get(n, EmberPost.OFFSET) as Vector3)
		var pc := at + Vector2(o3.x, o3.z)
		var pg := _ground(space, pc)
		WorldLanes.register_site("brazier_" + n.to_lower() + "_post", Rect2(pc - Vector2(1.6, 1.6), Vector2(3.2, 3.2)), pg, pg)


## A fire's xz, or the nearest spot (rings 1.5 m apart out to 15 m, off the ways) where its 2.8 m pad stands over the drawn water
## (30 Nov, floor_water: round 2's ground moved two fires' pads up to 6 m and they sank under a drawn pool; the fires are named in
## the log line, so the table can be fixed by hand).
static func _dry_pad(n: String, space: PhysicsDirectSpaceState3D, at: Vector2) -> Vector2:
	_dry.erase(n)
	var d: Vector2 = _fire(n)[1] - _fire(n)[0]
	var o: Vector3 = Basis(Vector3.UP, atan2(d.x, d.y)) * (EmberPost.SEAT_OFFSETS.get(n, EmberPost.OFFSET) as Vector3)
	var post := Vector2(o.x, o.z)                # the ember post beside it (ember_post.gd), turned with the fire
	for ri in 11:
		for ai in (1 if ri == 0 else 16):
			var q := at + Vector2.from_angle(TAU * float(ai) / 16.0) * 1.5 * float(ri)
			if ri > 0 and RealmLayout.path_dist(q) < 3.0:
				continue
			if _pad_dry(space, q, post):
				if ri > 0:
					_dry[n] = q
					push_error("REALM bosses: fire %s stood in the water at %s (fix R34_FIRES: dress keep-outs read the table): moved %.1f m to %s" % [n, at, at.distance_to(q), q])
				return q
	push_warning("RealmBosses: fire %s has no dry ground within 15 m of %s" % [n, at])
	return at


## Does a fire's pad at `c` (2.8 m square) and its ember post's footing (`post`, 0.7 m square) stand over the Realm's drawn water
## nowhere? Each point by its own ground (1 Dec: the pad's centre's ground passed the Mere fire while its bowl's edge and its post
## stood in the sheet).
static func _pad_dry(space: PhysicsDirectSpaceState3D, c: Vector2, post: Vector2) -> bool:
	var pts: Array[Vector2] = []
	for dx: float in [-1.4, 0.0, 1.4]:
		for dz: float in [-1.4, 0.0, 1.4]:
			pts.append(c + Vector2(dx, dz))
			pts.append(c + post + Vector2(dx, dz) * 0.25)
	for p: Vector2 in pts:
		if Land.water_cell(p.x, p.y) and RealmLayout.ground(space, p.x, p.y) < Land.water_y_at(p.x, p.y) + 0.05:
			return false
	return true


## After the terrain stamp and the flora (SummitDress runs after both), stand each fire on the
## ground again: a stamp nearby may have moved it.
static func _reseat_braziers_later(root: Node) -> void:
	var tree := root.get_tree()
	var t0 := Time.get_ticks_msec()
	while is_instance_valid(root) and not root.has_meta("summit_dressed") and Time.get_ticks_msec() - t0 < Phys.BUILD_WAIT_MS:
		await tree.process_frame
	if not is_instance_valid(root):
		return
	await tree.physics_frame
	var space := (root as Node3D).get_world_3d().direct_space_state
	for n: String in fire_names():
		var b := root.get_node_or_null("Zone/Braziers/" + n) as Node3D
		if b:
			var at: Vector2 = _dry.get(n, _fire(n)[0])
			b.global_position.y = _ground(space, at) - 0.12


## The Ossuary's quarry (): the pit and the Pilgrims' Landing keep the flora, the lore and the rocks out (no
## floor of their own: the terrain's cut is RealmLayout.oss_pit_shape, the stamp leaves them alone).
static func _ossuary_sites() -> void:
	var pit := OssFrame.wrect(Rect2(OssFrame.PIT_X0, OssFrame.PIT_Z0 - 5.0, OssFrame.PIT_X1_HALL - OssFrame.PIT_X0 + 4.0, OssFrame.PIT_Z1 - OssFrame.PIT_Z0 + 10.0))    # (the north margin is 1 m: the tomb stands on the brow)
	var y := RealmLayout.OSSUARY_GATE.y
	WorldLanes.register_site("oss_pit", pit, y, y)
	WorldLanes.register_site("oss_landing", OssFrame.wrect(Rect2(-17.5, -40.0, 14.5, 12.0)), y, y)      # with the steps up from the lane
	for ab: Dictionary in preload("res://world/areas/ossuary/oss_abbey.gd").site_rects():        # the abbey on the south bank: its ground is cut to it, nothing else is placed there
		WorldLanes.register_site(String(ab.name), ab.rect, float(ab.floor_y), float(ab.cut_y))
