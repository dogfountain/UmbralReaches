extends Node
## No walkable floor under the Realm's water (the tour's probe made a test, 30 Nov: zz/audit/tour_probe.gd found the Crystal
## Grotto's stair head 1.35 m under the Reedmere, the Bone Abbot's stair under the pit's pool, lore carriers and shore places
## under the meres). After the Realm is built, every WorldLanes site is read against RealmLand's drawn water (its cells at
## RealmLand.water_y_at): a flight along its segment (the points in the open: a stair's run in the rock under a lake is not
## walked in it), a levelled floor on a 1 m grid. Exempt, by design:
##   - reservations (WK.reserve: their floor is a bound 2 m under a mouth or a bank, not a floor)
##   - the wayside's drowned ruins (kind "drowned": its middle 0.4-3.0 m under by rule, realm_wayside.gd _spot)
##   - the Hollow Fen's Drowned Graves (lore/barrows.gd _fen) and Corvin's lamps in his mere (lore/doubled_realm_places.gd)
##   - the barrows' menhir (a standing stone, not a floor)
##   - the Sunken Boat-House secret (life/secrets/site_east_marches.gd _boathouse: its floor is a shallow bed by design, 30 Nov)
##   - the Drowned Belfry (poi_belfry, realm_pois.gd: "the belfry alone stands in" the fen's pools)
##   - the Drowned Nave (poi_nave, realm_pois_east_reach.gd: its west front stands in the mere, Luke 30 Nov: it stays wet)
## A rect site is read only if it cuts the ground (cut_y at or under its floor, or a levelled terrace): one whose cut sits over
## its floor (the wayside pieces, the Hierarch's plinth and its haul, the mere chapel where the nave is waded) lays no floor of
## its own over the land, so the water over it is the land's (30 Nov).
## The Ossuary's PoolFace over the Counting Stair is zz/water_walk_test's (world-free).
## Run: SCRATCH=<dir> JOBS=1 tools/run_tests.sh floor_water
const RealmLand := preload("res://core/world/realm/realm_land.gd")
const Wayside := preload("res://core/world/realm/realm_wayside.gd")
const RESERVED := ["cave_mouth_", "climb_top_", "climb_tower_", "hall_gate_", "hidden_find_", "river_cross_", "wonder_chain_span",
	"wonder_roadside_", "wonder_salt_ship_site", "wonder_sleeper"]
const BY_DESIGN := ["fen_graves_", "r34_cm_lamp_", "r34_cm_post", "br_menhir", "secrets_boathouse", "poi_nave", "poi_belfry"]

var main: Node
var t := 0.0
var done := false


func _ready() -> void:
	Travel._busy = true
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func _process(d: float) -> void:
	t += d
	if done:
		return
	if t > 240.0:
		print("FLOOR_WATER timed out waiting for the Realm")
		print("FAIL floor_water_test")
		done = true
		get_tree().quit(1)
		return
	if main == null or not main.has_meta("realm_done") or t < 4.0:
		return
	done = true
	if RealmLand._water.is_empty():
		print("FAIL floor_water_test: the Realm drew no water (land not built?)")
		get_tree().quit(1)
		return
	var drowned := {}
	for v: Dictionary in Wayside.plan:
		if String(v.get("kind", "")) == "drowned":
			drowned["wayside_%s_" % String(v.id)] = true
	var bad := 0
	var n := 0
	for st: Dictionary in WorldLanes.sites:
		var nm := String(st.name)
		if _starts(nm, RESERVED) or _starts(nm, BY_DESIGN) or _starts(nm, drowned.keys()):
			continue
		if st.has("rect") and not st.has("seg") and not _cuts(st):
			continue                               # no floor of its own: it stands on the land as it is
		n += 1
		var worst := 0.0
		var at := Vector2.INF
		if st.has("seg"):
			var a: Vector3 = st.seg[0]
			var b: Vector3 = st.seg[1]
			var steps := maxi(2, ceili(Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)) / 0.5))
			for k in steps + 1:
				var q := a.lerp(b, float(k) / float(steps))
				if q.y < RealmLand.height_at(q.x, q.z) - 0.5:
					continue                       # in the rock
				var wl := _water(q.x, q.z)
				if not is_nan(wl) and wl - q.y > worst:
					worst = wl - q.y
					at = Vector2(q.x, q.z)
		elif st.has("rect"):
			var r: Rect2 = st.rect
			var fy: float = st.floor_y
			var x := r.position.x + 0.5
			while x < r.end.x:
				var z := r.position.y + 0.5
				while z < r.end.y:
					if not is_nan(WorldLanes.site_floor(st, Vector2(x, z))):
						var wl := _water(x, z)
						if not is_nan(wl) and wl - fy > worst:
							worst = wl - fy
							at = Vector2(x, z)
					z += 1.0
				x += 1.0
		if worst > 0.005:
			bad += 1
			print("FLOOR_WATER %s: %.2f m under the water at %s" % [nm, worst, at])
	print("FLOOR_WATER %d floors checked, %d under the water" % [n, bad])
	_home_water()
	print("FAIL floor_water_test" if bad > 0 else "PASS floor_water_test")
	get_tree().quit(1 if bad > 0 else 0)


## (the tour's TOUR-3, 30 Nov: a pale, straight-edged sheet of water behind Hearthward, seen from the road, not traced from the code:
## no fen weight, kept core or designed level reaches there, and dry hollows floor at -0.85 over the -0.9 water) Names the Realm's
## water within 120 m of Hearthward's middle (6, 38), so the still can be matched to its cells; "none": the sheet is another mesh.
## Information only: it does not fail the test.
func _home_water() -> void:
	var home := Vector2(6.0, 38.0)
	var box := Rect2()
	var n := 0
	var lv := Vector2(INF, -INF)
	var z := home.y - 120.0
	while z <= home.y + 120.0:
		var x := home.x - 120.0
		while x <= home.x + 120.0:
			var c := Vector2(x, z)
			if c.distance_to(home) <= 120.0 and RealmLand.in_water(x, z):
				box = Rect2(c, Vector2.ZERO) if n == 0 else box.expand(c)
				n += 1
				var wl := RealmLand.water_y_at(x, z)
				lv = Vector2(minf(lv.x, wl), maxf(lv.y, wl))
			x += RealmLand.STEP
		z += RealmLand.STEP
	if n == 0:
		print("FLOOR_WATER near Hearthward: no Realm water within 120 m")
	else:
		print("FLOOR_WATER near Hearthward: %d cells, x %.0f..%.0f z %.0f..%.0f, level %.2f..%.2f" % [
			n, box.position.x, box.end.x, box.position.y, box.end.y, lv.x, lv.y])


## The Realm's water over a point: its level where the sheet is drawn, else NAN (tour_probe.gd _realm_water).
func _water(x: float, z: float) -> float:
	return RealmLand.water_y_at(x, z) if RealmLand.in_water(x, z) else NAN


## A site that cuts (or levels) the ground and so lays a floor of its own (30 Nov).
func _cuts(st: Dictionary) -> bool:
	return bool(st.get("level", false)) or float(st.cut_y) <= float(st.floor_y) + 0.01


func _starts(nm: String, prefixes: Array) -> bool:
	for p: Variant in prefixes:
		if nm.begins_with(String(p)):
			return true
	return false
