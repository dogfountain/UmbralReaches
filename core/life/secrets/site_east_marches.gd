extends RefCounted
## East Marches (docs/r37_expansion.md): two hidden things, each beside a place the wanderer has a
## reason to visit (realm_pois_east_marches.gd), in the earlier-round manner:
##   boathouse    THE SUNKEN BOAT-HOUSE (Stillwater): a timber boat-house the lake took to its eaves, on the
##                lake's north-west shore, where the water is chest deep (RealmLayout.SLOTS has it 20 m further out,
##                over 4.8 m of water: he walked the lake bed to it). Wade in under the
##                roof: the lamplighters' oil-chest (lashed down: the Knives cut it free, Pages.VERB_GATE) and the
##                boat-keeper's log. (Reading the log, the
##                Spire's lamp wants oil: the quest asks only for a coal, but the chest hands out ember.)
##   salt_vault   THE BRINE-CLERK'S VAULT (White Pans): a strongroom under the crust by the crystals, shut
##                by a hatch. Three brine valves stand beside the pans; the clerk's slate gives their
##                order (east, west, middle). Turned right, the hatch slides off. A wrong valve floods the
##                sluice: they all shut again (as the Ninth Rank's lamps go out).
## State: secrets' own (found.*, looted.*, solved.salt_vault). Texts: pages.gd.

const GroundedKit := preload("res://core/world/realm/lore/grounded_kit.gd")
const Kit := preload("res://core/life/secrets/kit.gd")
const State := preload("res://core/life/secrets/state.gd")
const PlacementLog := preload("res://core/world/realm/placement_log.gd")
const LK := preload("res://core/world/realm/lore/lore_kit.gd")
const WestKit := preload("res://core/world/realm/west_marches_kit.gd")
const WATER := -0.9

## Valve order, left to right as they stand (west, middle, east): the slate's words (east, west, middle).
const VALVE_ORDER := [2, 0, 1]
static var _turned: Array[int] = []


static func release() -> void:
	_turned.clear()


static func build(root: Node, host: Node3D) -> void:
	_turned.clear()
	var pois := root.get_node_or_null("RealmPois")
	if pois == null:
		print("SECRETS r37e: no places built")
		return
	_boathouse(root, host)
	_vault(root, host, pois.get_node_or_null("Poi_saltworks") as Node3D, pois.get_node_or_null("Poi_crust") as Node3D)


static func _bx(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func _camp_near(q: Vector2, r: float) -> bool:
	for c: Dictionary in EnemySpawner.REALM_CAMPS:
		var a: Vector3 = c.at
		if Vector2(a.x, a.z).distance_to(q) < r:
			return true
	return false


# --- the Sunken Boat-House -----------------------------------------------------------------------------

static func _boathouse(root: Node, host: Node3D) -> void:
	var sp := Kit.space(root)
	# where the shore shelves off: the nearest ring with the bed at the house's low end about a man's chest under the water, off the camps
	var want := Vector2(285.0, -53.0)
	var best := Vector2.INF
	var best_d := INF
	for r: float in [0.0, 2.0, 4.0, 6.0, 8.0]:
		for i in (1 if r == 0.0 else 8):
			var a := TAU * float(i) / 8.0
			var q := want + Vector2(cos(a), sin(a)) * r
			var g := Kit.low(sp, q, 2.4)
			if g < WATER - 0.6 and g > WATER - 1.5 and WorldLanes.site_at(q, 4.0).is_empty() and not _camp_near(q, 9.0) and r < best_d:
				best_d = r
				best = q
	if best == Vector2.INF:
		print("SECRETS boat-house: no shallow water near %s" % want)
		PlacementLog.skip("secrets", "boathouse", Vector3(want.x, 0, want.y), "no wading depth")
		return
	var out := (best - RealmLayout.LAKE_C)
	out = out.normalized() if out.length() > 0.5 else Vector2(1, 0)
	var yaw := atan2(out.x, out.y)                      # local +z: toward the shore (the open end)
	var b := Basis(Vector3.UP, yaw)
	const FLOOR := 0.95                 # the boards this far under the water ...
	const EAVES := 1.05                 # ... and the eaves this far over it: headroom under the roof for one who wades in
	var bottom := WATER - FLOOR - 0.2
	var top := WATER + EAVES
	var c := Vector3(best.x, bottom, best.y)
	var node := Node3D.new()
	node.name = "SunkBoathouse"
	node.set_meta("site", "secrets_boathouse")
	host.add_child(node)
	LK.ensure_mats()
	var k := GroundedKit.make()
	k.set("blocks", true)             # stone and wood boxes are drawn as worn block / plank models (grounded_kit.gd)
	k.keep_lanes = false
	var h := top - bottom
	var W := 4.6
	var D := 6.2
	# a floor on the lake bed (the settle cuts the shore's bank down to it), three walls to the eaves, a post at each corner
	k.box("wood", c + b * Vector3(0, 0.1, 0), Vector3(W, 0.2, D), b, true, 0.7)
	for sx: float in [-1.0, 1.0]:
		k.box("wood", c + b * Vector3(sx * W * 0.5, h * 0.5 - 0.3, 0), Vector3(0.18, h + 0.6, D), b, true, 0.7)
		for sz: float in [-1.0, 0.0, 1.0]:
			k.box("wood", c + b * Vector3(sx * W * 0.5, h * 0.5 - 0.3, sz * (D * 0.5 - 0.1)), Vector3(0.28, h + 0.6, 0.28), b, false, 0.6)
	k.box("wood", c + b * Vector3(0, h * 0.5 - 0.3, -D * 0.5), Vector3(W, h + 0.6, 0.18), b, true, 0.66)
	# the roof: two slopes from the ridge down to the eaves, in four courses of old slates, over a boarded gable at each end
	var pitch := 0.3
	var rise := W * 0.5 * tan(pitch)
	for sx: float in [-1.0, 1.0]:
		var rb := b * Basis(Vector3.FORWARD, sx * pitch)          # its outer edge the low one
		k.collider(c + b * Vector3(sx * W * 0.27, h + rise - W * 0.27 * tan(pitch) + 0.08, 0), Vector3(W * 0.58, 0.16, D + 0.6), rb)
		for j in 4:
			var u := 0.33 + 0.64 * float(j)                       # down the slope from the ridge
			k.box("slate", c + b * Vector3(sx * u * cos(pitch), h + rise - u * sin(pitch) + 0.06, 0), Vector3(0.72, 0.09, D + 0.6), rb * Basis(Vector3.FORWARD, sx * -0.05), false, 0.74 + 0.07 * float(j % 2))
	k.box("wood", c + b * Vector3(0, h + rise + 0.04, 0), Vector3(0.2, 0.2, D + 0.7), b, false, 0.55)
	for sz: float in [-1.0, 1.0]:
		var z := sz * (D * 0.5 - 0.02)
		for face: float in [-1.0, 1.0]:
			var fz := z + face * 0.05
			k.quad("wood", c + b * Vector3(-W * 0.5, h, fz), c + b * Vector3(W * 0.5, h, fz), c + b * Vector3(0, h + rise, fz), c + b * Vector3(0, h + rise, fz), b * Vector3(0, 0, face), false, 0.62)
		k.box("wood", c + b * Vector3(0, h - 0.06, z), Vector3(W, 0.16, 0.2), b, false, 0.6)
	# the tie-beam the boat-keeper cut his words in, and the mooring posts of the slip
	k.box("wood", c + b * Vector3(0, h - 0.06, 0.9), Vector3(W, 0.16, 0.18), b, false, 0.62)
	for sz: float in [-1.0, 1.0]:
		var pp := c + b * Vector3(sz * 1.5, 0, D * 0.5 + 1.0)
		# (from under the bed as it is once the bank is cut down to the floor: footed on the bank as it was, they hung a metre over it)
		var pg := minf(Kit.gy(sp, pp.x, pp.z), c.y - 0.6)
		k.box("wood", Vector3(pp.x, (pg - 0.4 + WATER + 0.7) * 0.5, pp.z), Vector3(0.2, WATER + 1.1 - pg, 0.2), b, true, 0.65)
	# the slip: boards from the door's sill down into the lake bed, where he wades in (the bed off the sill is half a metre and more
	# under the boards: a step too tall to walk up)
	var ramp := b * Basis(Vector3.RIGHT, 0.3)
	k.box("wood", c + b * Vector3(0, 0.2, D * 0.5 - 0.05) + ramp * Vector3(0, -0.1, 1.5), Vector3(3.0, 0.2, 3.0), ramp, true, 0.6)
	# their boat, turned over on the boards; the box is its body
	k.collider(c + b * Vector3(1.3, 0.6, 0.3), Vector3(1.4, 0.85, 3.7), b)
	WestKit.place(node, "props/sig_boat_hull.glb", Transform3D(b * Basis(Vector3.UP, 0.06) * Basis(Vector3.BACK, PI - 0.06), c + b * Vector3(1.3, 1.25, 0.3)), {"range_end": 80.0})
	k.box("iron", c + b * Vector3(-1.4, 1.1, -2.7), Vector3(0.1, 0.9, 0.1), b, false, 0.8)
	# a shelf on the back wall, the boat-keeper's tin on it
	k.box("wood", c + b * Vector3(0.3, 1.2, -D * 0.5 + 0.24), Vector3(0.9, 0.06, 0.32), b, false, 0.7)
	k.box("iron", c + b * Vector3(0.3, 1.29, -D * 0.5 + 0.24), Vector3(0.24, 0.13, 0.17), b * Basis(Vector3.UP, 0.3), false, 0.9)
	k.commit(node, "BoathouseBody")
	var chest_at := c + b * Vector3(-1.2, 0.2, -1.6)
	State.reading(node, "sc_boat_lamp", c + b * Vector3(-0.9, 1.5, 0.95))
	State.reading(node, "sc_boat_log", c + b * Vector3(0.3, 1.35, -D * 0.5 + 0.4))
	var oil := Kit.mi(node, _bx(Vector3(0.7, 0.45, 0.5)), OssKit.mat("wood"), Transform3D(b, chest_at + Vector3.UP * 0.22), 60.0)
	# (30 Nov: Pages.VERB_GATE says the chest is lashed down with wet rope for the Knives to cut: the rope is now there)
	var straps: Array[MeshInstance3D] = []
	for sx: float in [-0.2, 0.2]:
		straps.append(Kit.mi(node, _bx(Vector3(0.05, 0.5, 0.56)), OssKit.mat("lore_cloth"), Transform3D(b, chest_at + b * Vector3(sx, 0.22, 0.0)), 40.0, false))
	var look := func(_animate: bool) -> void:
		var taken := State.has("looted", "boathouse")
		for st in straps:
			st.visible = not taken
		oil.scale = Vector3(1, 0.4, 1) if taken else Vector3.ONE
	# (30 Nov: opened was empty, so the chest only showed as taken after a reload)
	State.cache(node, "boathouse", chest_at + Vector3.UP * 0.5, "the lamplighters' oil-chest", look)
	Kit.site(root, "secrets_boathouse", Rect2(best.x - W, best.y - D, W * 2.0, D * 2.0), bottom)
	var shore := best + out * 11.0
	State.register({"id": "boathouse", "name": "The Sunken Boat-House", "at": c + Vector3.UP * 1.0, "r": 6.0, "node": node,
		"route": {"from": Vector3(shore.x, 0, shore.y), "pts": [c + b * Vector3(0, 0, D * 0.5 + 1.0)] as Array[Vector3]},
		"goal": c + b * Vector3(0, 0, 0.5),
		"sync": look})
	print("SECRETS boat-house at %s (bed %.1f, %.1f m off the shelf)" % [c.snapped(Vector3.ONE * 0.1), bottom, best_d])


# --- the Brine-Clerk's Vault ---------------------------------------------------------------------------

static func _vault(root: Node, host: Node3D, works: Node3D, crust: Node3D) -> void:
	if works == null or crust == null:
		print("SECRETS salt vault: no pans")
		return
	var EastPois := load("res://core/world/realm/realm_pois_east_marches.gd") as GDScript
	var spots: Dictionary = EastPois.get("spots")
	if not spots.has("saltworks") or not spots.has("crust"):
		print("SECRETS salt vault: no spots")
		return
	var sp := Kit.space(root)
	var wc: Vector3 = (spots.saltworks as Dictionary).at
	var cc: Vector3 = (spots.crust as Dictionary).at
	var node := Node3D.new()
	node.name = "SaltVault"
	node.set_meta("site", "secrets_vault")
	host.add_child(node)
	LK.ensure_mats()
	var k := GroundedKit.make()
	k.set("blocks", true)             # stone and wood boxes are drawn as worn block / plank models (grounded_kit.gd)
	k.keep_lanes = false
	# the three valves, left to right (west, middle, east), each an iron wheel on a post beside the pans
	var vp: Array[Vector3] = []
	for off: Vector2 in [Vector2(-11.0, 1.0), Vector2(9.8, 0.6), Vector2(17.5, -10.0)]:       # the forecourt's south end, between the hall and the bin, east of the heaps (realm_pois_east_works.gd)
		var p := Vector3(wc.x + off.x, 0, wc.z + off.y)
		p.y = Kit.gy(sp, p.x, p.z)
		vp.append(p)
	var wheels: Array[MeshInstance3D] = []
	var flames: Array[MeshInstance3D] = []
	for i in 3:
		var p := vp[i]
		k.box("wood", p + Vector3.UP * 0.55, Vector3(0.2, 1.1, 0.2), Basis.IDENTITY, true, 0.7)
		k.box("iron", p + Vector3.UP * 1.1, Vector3(0.3, 0.1, 0.3), Basis.IDENTITY, false, 0.75)
		var wheel := Kit.mi(node, _bx(Vector3(0.6, 0.06, 0.06)), OssKit.mat("iron"), Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.18), 60.0)
		wheels.append(wheel)
		var fl := Kit.mi(node, QuadMesh.new(), Kit.shader_mat("glint"), Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.7), 50.0, false)
		(fl.mesh as QuadMesh).size = Vector2(0.4, 0.4)
		fl.set_instance_shader_parameter(&"tint", Color(0.7, 0.85, 1.0))
		fl.visible = false
		flames.append(fl)
		var idx := i
		var t := Kit.touch(node, p + Vector3(0, 1.1, 0.6), "", func(_by: Node) -> void: turn(idx, flames, vp[idx], wheels), 2.2)
		t.name = "Valve_%d" % i
		var label: String = ["Turn the west valve", "Turn the middle valve", "Turn the east valve"][i]
		t.set("prompt_fn", func() -> String: return "" if State.has("solved", "salt_vault") else label)
	# the strongroom hatch on the crust, by the great crystal: a stone-framed lid that slides off
	var hp := Vector3(cc.x + 4.5, 0, cc.z - 6.5)              # (clear of the small crystals: one stood through its old frame)
	hp.y = Kit.gy(sp, hp.x, hp.z)
	# the hatch's frame: four kerbs round a dark well, the clerk's box at the bottom of it
	for sx: float in [-1.0, 1.0]:
		k.box("stone", hp + Vector3(sx * 1.17, 0.05, 0), Vector3(0.46, 0.6, 2.8), Basis.IDENTITY, true, 0.8)
		k.box("stone", hp + Vector3(0, 0.05, sx * 1.17), Vector3(1.9, 0.6, 0.46), Basis.IDENTITY, true, 0.76)
	k.box("dark", hp + Vector3(0, 0.03, 0), Vector3(1.9, 0.02, 1.9), Basis.IDENTITY, false, 0.2)
	k.box("wood", hp + Vector3(0, 0.14, 0), Vector3(0.9, 0.22, 0.55), Basis(Vector3.UP, 0.3), false, 0.7)
	# the winch that drew the lid, on its two posts beside the frame, the clerk's plate on it
	var wp := hp + Vector3(-1.95, 0, 0)
	wp.y = Kit.gy(sp, wp.x, wp.z)
	for sz: float in [-0.45, 0.45]:
		k.box("wood", wp + Vector3(0, 0.45, sz), Vector3(0.16, 1.1, 0.16), Basis.IDENTITY, true, 0.7)
	k.box("wood", wp + Vector3(0, 0.82, 0), Vector3(0.22, 0.22, 0.84), Basis.IDENTITY, false, 0.6)
	k.box("iron", wp + Vector3(0, 0.82, 0.62), Vector3(0.05, 0.4, 0.05), Basis.IDENTITY, false, 0.8)
	k.box("iron", wp + Vector3(-0.09, 0.62, 0.45), Vector3(0.03, 0.2, 0.26), Basis.IDENTITY, false, 0.95)
	# the clerk's slate, on a stake by the pans
	var sl := Vector3(wc.x - 10.0, 0, wc.z + 3.4)
	sl.y = Kit.gy(sp, sl.x, sl.z)
	k.box("wood", sl + Vector3.UP * 0.5, Vector3(0.12, 1.0, 0.12), Basis.IDENTITY, true, 0.7)
	k.box("slate", sl + Vector3(0, 1.0, 0.08), Vector3(0.5, 0.36, 0.04), Basis.IDENTITY, false, 0.9)
	k.commit(node, "VaultBody")
	var shut := Transform3D(Basis.IDENTITY, hp + Vector3.UP * 0.43)
	var lid := Kit.mi(node, _bx(Vector3(2.2, 0.16, 2.2)), OssKit.mat("stone"), shut, 80.0)
	var box_lid := Kit.mi(node, _bx(Vector3(0.94, 0.06, 0.59)), OssKit.mat("iron"), Transform3D(Basis(Vector3.UP, 0.3), hp + Vector3(0, 0.28, 0)), 50.0)
	# slid off to the east: one edge on the kerb, the other on the crust
	var ly := Kit.gy(sp, hp.x + 3.3, hp.z)
	var lean := atan2(hp.y + 0.35 - ly, 2.1)
	var off := Transform3D(Basis(Vector3.BACK, -lean) * Basis(Vector3.UP, 0.06), Vector3(hp.x + 2.28, (hp.y + 0.35 + ly) * 0.5 + 0.09, hp.z + 0.15))
	var box_open := func(_animate: bool) -> void:
		var r := Basis(Vector3.UP, 0.3) * Basis(Vector3.RIGHT, -1.3)
		box_lid.global_transform = Transform3D(r, hp + Basis(Vector3.UP, 0.3) * Vector3(0, 0.25, -0.295) + r * Vector3(0, 0.03, 0.295))
	var lid_body := Kit.box_body(node, shut.origin, Vector3(2.2, 0.16, 2.2), Basis.IDENTITY)
	State.cache(node, "salt_vault", hp + Vector3(0, 0.5, 0), "the brine-clerk's strongroom", box_open, func() -> bool: return State.has("solved", "salt_vault"))
	State.reading(node, "sc_vault_slate", sl + Vector3(0, 0.85, 0.3))
	State.reading(node, "sc_vault_plate", wp + Vector3(-0.25, 0.7, 0.45))
	Kit.site(root, "secrets_vault", Rect2(hp.x - 2.2, hp.z - 2.2, 4.4, 4.4), hp.y)
	var sync := func(animate: bool) -> void:
		var done := State.has("solved", "salt_vault")
		for m in flames:
			if is_instance_valid(m):
				m.visible = done or (flames.find(m) in _turned)
		for i in wheels.size():                 # a turned valve's wheel stands a quarter round
			if is_instance_valid(wheels[i]):
				wheels[i].rotation.y = PI * 0.5 if done or i in _turned else 0.0
		Kit.set_body(lid_body, not done)
		if State.has("looted", "salt_vault"):
			box_open.call(false)
		if done and animate:
			Kit.play("grind", hp, -4.0, 1.2)
			lid.create_tween().tween_property(lid, "global_transform", off, 1.4).set_trans(Tween.TRANS_SINE)
		elif done:
			lid.global_transform = off
	State.register({"id": "salt_vault", "name": "The Brine-Clerk's Vault", "at": hp, "r": 5.0, "node": node, "sync": sync,
		"lamps": flames, "order": VALVE_ORDER, "tomb": hp, "lid": lid_body,
		"route": {"from": Vector3(hp.x, 0, hp.z) + Vector3(0, 0, -10.0), "pts": [hp + Vector3(0, 0, -2.2)] as Array[Vector3]},
		"goal": hp + Vector3(0, 0, -2.2)})
	sync.call(false)
	print("SECRETS salt vault: hatch at %s, valves %s" % [hp.snapped(Vector3.ONE * 0.1), vp.size()])


## Turn valve `idx`: in the slate's order the hatch opens; out of it the sluice floods and all shut. (30 Nov: the wheels
## were built and never moved: a turned valve's wheel now turns a quarter round, and springs back with the others.)
static func turn(idx: int, flames: Array[MeshInstance3D], at: Vector3, wheels: Array[MeshInstance3D] = []) -> void:
	if State.has("solved", "salt_vault") or idx in _turned:
		return
	var want: int = VALVE_ORDER[_turned.size()]
	if idx != want:
		_turned.clear()
		for m in flames:
			if is_instance_valid(m):
				m.visible = false
		for w in wheels:
			if is_instance_valid(w):
				w.create_tween().tween_property(w, "rotation:y", 0.0, 0.25)
		Kit.play("thud", at, -4.0)
		State.toast("Brine rushes through the sluice and the valves spring shut together. The pans go very quiet.")
		return
	_turned.append(idx)
	if idx < flames.size() and is_instance_valid(flames[idx]):
		flames[idx].visible = true
	if idx < wheels.size() and is_instance_valid(wheels[idx]):
		wheels[idx].create_tween().tween_property(wheels[idx], "rotation:y", PI * 0.5, 0.6).set_trans(Tween.TRANS_SINE)
	Kit.play("chime", at, -8.0, 0.8 + 0.15 * float(_turned.size()))
	if _turned.size() < VALVE_ORDER.size():
		return
	_turned.clear()
	State.mark("solved", "salt_vault")
	State.toast("Three valves open. Out on the crust, stone grinds on stone.")
	State.banner("the brine-clerk's vault is open", "The Brine-Clerk's Vault")
	State.refresh(true)
