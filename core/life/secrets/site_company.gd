extends RefCounted
## THE NINTH COMPANY'S OFFERING (r28, agent D): the ritual ring the lore builds in the Thornwood
## (core/world/realm/lore/scenes.gd) keeps an offering in its ninth stone. It only shows itself to
## someone who has read the company's three letters (the camp, Aldo's grave, the ring): a
## collectible story that unlocks something. Until then the stone is only a stone.

const GroundedKit := preload("res://core/world/realm/lore/grounded_kit.gd")
const Kit := preload("res://core/life/secrets/kit.gd")
const State := preload("res://core/life/secrets/state.gd")
const CodexStore := preload("res://core/world/realm/lore/codex_store.gd")
const LETTERS := ["nc_company_1", "nc_company_2", "nc_company_3"]


static func told() -> bool:
	for id: String in LETTERS:
		if not CodexStore.has_read(id):
			return false
	return true


static func build(root: Node, host: Node3D) -> void:
	var Scenes: GDScript = load("res://core/world/realm/lore/scenes.gd")
	var ring: Dictionary = Scenes.get("ring")
	var placed: Dictionary = Scenes.get("placed")
	if ring.is_empty() or not placed.has("ring"):
		print("SECRETS ninth company: no ring placed")
		return
	var node := Node3D.new()
	node.name = "NinthOffering"
	host.add_child(node)
	var stone: Vector3 = ring.at
	var inner: Vector3 = ring.inner
	var size: Vector3 = ring.size
	var c: Vector3 = placed.ring
	# the niche at the stone's foot: a dark hollow and the offering in it, hidden by a stone plug. The stone is a round pebble that
	# narrows to its foot (lore/scenes.gd _ring): its face there is 0.87 of its half depth out, not the whole of it
	var face := size.z * 0.5 * 0.87
	var at := stone + inner * (face + 0.25) + Vector3.UP * 0.45          # where the hand goes
	var k := GroundedKit.make()
	k.set("blocks", true)             # stone and wood boxes are drawn as worn block / plank models (grounded_kit.gd)
	k.keep_lanes = false
	var b := Basis(Vector3.UP, atan2(inner.x, inner.z))
	k.box("dark", stone + inner * (face + 0.01) + Vector3.UP * 0.14, Vector3(0.26, 0.26, 0.04), b, false, 0.3)
	k.commit(node, "OfferingBody")
	# its foot 5 cm in the turf, its back sunk in the stone
	var plug := Kit.mi(node, _box(Vector3(0.35, 0.38, 0.16)), OssKit.mat("lore_moss") if OssKit._mats.has("lore_moss") else OssKit.mat("stone"), Transform3D(b, stone + inner * (face + 0.02) + Vector3.UP * 0.14), 60.0)
	var gift := Kit.mi(node, _box(Vector3(0.16, 0.14, 0.12)), Kit.mat("bronze"), Transform3D(b, stone + inner * (face + 0.08) + Vector3.UP * 0.11), 40.0, false)
	var glint := Kit.glint(node, at + Vector3.UP * 0.25 + inner * 0.2, Color(1.0, 0.75, 0.45), 0.3)
	# (30 Nov: taking it hides the glint too: the watch below stops once the stone has opened)
	var taken_now := func(_a: bool) -> void:
		gift.visible = false
		glint.visible = false
	State.cache(node, "company", at, "the Ninth Company's offering", taken_now, func() -> bool: return told())
	var watch := Timer.new()
	watch.wait_time = 1.0
	watch.autostart = true
	node.add_child(watch)
	var shown := [false]
	var lies := stone + inner * (face + 0.5)          # fallen on its face in the grass
	lies.y = Kit.gy(Kit.space(root), lies.x, lies.z) + 0.07
	var sync := func(animate: bool) -> void:
		var open := told()
		var taken := State.has("looted", "company")
		glint.visible = open and not taken
		gift.visible = open and not taken
		if open and not shown[0]:
			shown[0] = true
			var to := Transform3D(b * Basis(Vector3.RIGHT, 1.4), lies)
			if animate:
				Kit.play("grind", at, -8.0, 1.6)
				plug.create_tween().tween_property(plug, "global_transform", to, 0.9)
			else:
				plug.global_transform = to
	# (30 Nov: once the stone has opened the watch stops: it read three codex entries every second for the rest of the game)
	var tick := func() -> void:
		sync.call(true)
		if shown[0]:
			watch.stop()
	watch.timeout.connect(tick)
	State.register({"id": "company", "name": "The Ninth Company's Ring", "at": c, "r": 5.5, "node": node, "sync": sync,
		"route": {"from": Vector3(c.x + 9.0, 0.0, c.z + 2.0), "pts": [Vector3(c.x + 5.5, 0, c.z + 1.0), Vector3(c.x + 1.5, 0, c.z - 1.6)] as Array[Vector3]},
		"goal": Vector3(c.x + 1.5, 0, c.z - 1.6)})
	sync.call(false)


static func _box(size: Vector3) -> BoxMesh:
	var bx := BoxMesh.new()
	bx.size = size
	return bx
