extends Node3D
## The Hearthward races begun from the rail, with no world: a flat floor, the Reeds' house and its barrels as boxes, the real
## stables, a real Player on foot. Each course must start from the ground (the panel opens on foot only), seat him on his own
## horse, set every rival down on the land with nothing solid in it, and lay its gates on the land; and the tied horses and
## their rails must stand clear and be solid. "RACE ok|FAIL ..." and "horse_race_test: PASS|FAIL n"; nonzero on a FAIL.
##   godot --headless --path . res://zz/horse_race_test.tscn

const Stables := preload("res://core/world/mount/stables.gd")
const HorseRaceScript := preload("res://core/world/mount/horse_race.gd")
const Horse := preload("res://core/world/mount/horse.gd")
const Data := preload("res://core/world/mount/horse_race_data.gd")

var bad := 0
var p: Player


func ok(cond: bool, what: String) -> void:
	print("RACE %s %s" % ["ok" if cond else "FAIL", what])
	bad += 0 if cond else 1


func _ready() -> void:
	Travel._busy = true                    # (nothing here is saved)
	_run.call_deferred()


func _box(n: String, pos: Vector3, size: Vector3, layer := Layers.WORLD) -> void:
	var b := StaticBody3D.new()
	b.name = n
	b.collision_layer = layer
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	add_child(b)
	b.position = pos


func _player(at: Vector3) -> void:
	var pl := CharacterBody3D.new()
	pl.name = "Player"
	pl.set_script(load("res://core/player/player.gd"))
	var col := CollisionShape3D.new()
	col.name = "Collision"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	col.shape = cap
	col.position.y = 0.85
	pl.add_child(col)
	var vis := Node3D.new()
	vis.name = "Visual"
	vis.set_script(load("res://core/player/character_rig.gd"))
	pl.add_child(vis)
	var at_node: Node = pl
	for part: Array in [["CameraRig", Node3D.new()], ["Pitch", Node3D.new()], ["SpringArm", SpringArm3D.new()], ["Camera", Camera3D.new()]]:
		(part[1] as Node).name = part[0]
		at_node.add_child(part[1])
		at_node = part[1]
	pl.position = at
	add_child(pl)
	p = pl as Player


## What a horse's body at `at`, turned `yaw`, touches (its own body and the player's aside).
func _touches(h: Node3D, own: Array[RID]) -> String:
	var sh := CapsuleShape3D.new()
	sh.radius = 0.3
	sh.height = 1.9
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.collision_mask = Layers.WORLD | Layers.PROPS
	q.transform = Transform3D(Basis(Vector3.UP, h.global_rotation.y) * Basis(Vector3.RIGHT, PI * 0.5), h.global_position + Vector3.UP * 0.9)
	q.exclude = own
	var hit := get_world_3d().direct_space_state.intersect_shape(q, 1)
	return "" if hit.is_empty() else String((hit[0].collider as Node).name)


func _run() -> void:
	_box("TerrainFloor", Vector3(0, -0.5, 0), Vector3(1240, 1, 1000))
	_box("House", Vector3(22.0, 2.5, 42.0), Vector3(9.2, 5.0, 7.2))
	for x: float in [23.0, 23.74, 24.5]:
		_box("Barrel", Vector3(x, 0.45, 47.08), Vector3(0.7, 0.9, 0.7), Layers.PROPS)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var st: Node = Stables.new()
	st.name = "Stables"
	add_child(st)
	await get_tree().physics_frame
	await get_tree().physics_frame
	for b: String in st.horses:
		var h: Horse = st.horses[b]
		var body := h.get_node_or_null("HorseBody") as CollisionObject3D
		ok(body != null and _touches(h, [body.get_rid()] as Array[RID]) == "", "%s stands clear at its rail" % b)
		ok(_touches(h, [] as Array[RID]) == "HorseBody", "%s is solid" % b)
	var rail := Courier.post_of(get_tree(), "palfrey")
	ok(rail != null and rail.get_node_or_null("RailBody") != null, "the rail is solid")
	var side := rail.global_basis * Vector3(0.0, 0.0, -1.2)         # the rail's front
	_player(rail.global_position + side + Vector3.UP * 0.05)
	Horse.state()["owned"] = ["palfrey"]
	Horse.state()["ride"] = "palfrey"
	HorseRaceScript.line_at = Vector3.ONE                          # (as a race left for the title had left it)
	var race: Node = HorseRaceScript.new()
	add_child(race)
	ok(HorseRaceScript.line_at == Vector3.INF, "no line is left from the night before")
	for i in 20:
		await get_tree().physics_frame
	for id: String in Data.ORDER:
		p.teleport(rail.global_position + side + Vector3.UP * 0.05)
		await get_tree().physics_frame
		ok(p.riding == null and String(race.why_not()) == "", "%s: may begin on foot at the rail (%s)" % [id, race.why_not()])
		ok(String(race.begin(id)) == "", "%s: begins" % id)
		await get_tree().physics_frame
		await get_tree().physics_frame
		ok(HorseRaceScript.active() and p.riding == st.horses["palfrey"], "%s: he is on his own horse" % id)
		var seen: Array[Vector3] = []
		for r: Node3D in st.rivals:
			var hit := _touches(r, [(st.horses["palfrey"].get_node("HorseBody") as CollisionObject3D).get_rid(), p.get_rid()] as Array[RID])
			ok(r.visible and absf(r.global_position.y) < 0.3 and hit == "", "%s: %s stands on the land, clear (y %.1f, %s)" % [id, r.name, r.global_position.y, hit])
			for s: Vector3 in seen:
				ok(s.distance_to(r.global_position) > 2.5, "%s: the field stands apart" % id)
			seen.append(r.global_position)
		var low := true
		for g: Vector3 in race.get("_pts"):
			low = low and absf(g.y) < 0.3
		ok(low, "%s: its gates are on the land" % id)
		race.call("_end", "")
		(p.riding as Horse).dismount()
		await get_tree().physics_frame
	print("horse_race_test: %s" % ("FAIL %d" % bad if bad > 0 else "PASS"))
	get_tree().quit(1 if bad > 0 else 0)
