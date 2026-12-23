extends RefCounted
## The shared pieces of the two live task steps, escort (escort.gd) and defend (defend.gd): foes
## near a point, a foe spawned from the enemy scripts, the ground under a point, and the small
## health frame at the top of the screen. Statics only; nothing is held here (no class_name).
## Load by path: const Kit := preload("res://core/story/encounter_kit.gd")

const FRAME_TOP := 84.0
const FRAME_STEP := 52.0             ## a second frame hangs this far under the first
const FRAMES := &"ward_frame"        ## every live step's frame (its CanvasLayer): show_frame stacks them, photo mode hides them
const LAVA := -14.0                  ## the top of the Rift's fire (LavaWorks' kill volume): nothing stands under this there
const HEADROOM := 1.8
const STEP_UP := 3.0                 ## a foe of a wave rises at most this far over or under the place it comes for
const WADE := 0.5                    ## ... and in no deeper water than this
const APART := 1.6
const UIType := preload("res://ui/type.gd")
const TextDirector := preload("res://ui/text_director.gd")
const Tiers := preload("res://core/life/encounters/tiers.gd")


## Living foes within `r` metres (on the ground plane) of `at`.
static func foes_near(tree: SceneTree, at: Vector3, r: float) -> Array[Enemy]:
	var out: Array[Enemy] = []
	for n: Node in tree.get_nodes_in_group(Groups.ENEMY):
		var e := n as Enemy
		if e == null or not e.is_inside_tree() or e.is_queued_for_deletion() or e.hp <= 0.0 or not e.visible:
			continue
		if Vector2(e.global_position.x - at.x, e.global_position.z - at.z).length() < r:
			out.append(e)
	return out


## The floor under x, z (floor_y; the macro shape before the terrain exists).
static func ground_y(node: Node3D, x: float, z: float) -> float:
	var sp := Phys.try_space(node)
	if sp == null and node.is_inside_tree() and Phys.threaded():
		var land: Variant = load("res://core/world/realm/realm_land.gd")
		return float(land.height_at(x, z))         # off the physics tick (its own thread): the terrain's own heights
	return floor_y(sp, x, z)


## Is x, z over the chasm the endgame is built across? The Cinder Way, the Chapel's court, the Ward landing and the dais stand
## up to 48 m over the land there, and the land lies under the lava.
static func over_chasm(x: float, z: float) -> bool:
	return Endgame.wr(Endgame.HOME_ZONE).has_point(Vector2(x, z))


## The deck over x, z that the village's people walk on (its nav's `decks`: Weirford's bridge, Reedholm's boards), NAN where there is none.
static func _deck_y(sp: PhysicsDirectSpaceState3D, x: float, z: float) -> float:
	var v := (Engine.get_main_loop() as SceneTree).get_first_node_in_group(&"village_root")
	var nav: Variant = v.get("nav") if v != null else null
	if nav == null:
		return NAN
	for d: Dictionary in nav.get("decks"):
		if (d.rect as Rect2).has_point(Vector2(x, z)):
			var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, float(d.y) + 1.0, z), Vector3(x, float(d.y) - 0.6, z), Layers.WORLD))
			if not hit.is_empty():
				return (hit.position as Vector3).y
	return NAN


## The floor people walk on at x, z: the land, a deck built over it, and over the chasm the lowest built floor with headroom
## over it (LAVA where nothing is built).
static func floor_y(sp: PhysicsDirectSpaceState3D, x: float, z: float) -> float:
	var y := RealmLayout.ground(sp, x, z)
	if sp == null:
		return y
	if not over_chasm(x, z):
		var d := _deck_y(sp, x, z)
		return y if is_nan(d) else d
	y = maxf(y, LAVA)
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 60.0, z), Vector3(x, LAVA, z), Layers.WORLD)
	q.hit_back_faces = false                    # (the top of each floor, never its underside)
	var over := INF
	for i in 12:
		var hit := sp.intersect_ray(q)
		if hit.is_empty() or String((hit.collider as Node).name).begins_with("Terrain"):
			break
		var p: Vector3 = hit.position
		# (a face just under another is inside the masonry: the rock the paving is laid in)
		if (hit.normal as Vector3).y > 0.7 and over - p.y > HEADROOM and sp.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.1, p + Vector3.UP * HEADROOM, Layers.WORLD)).is_empty():
			y = p.y
		over = p.y
		q.from.y = p.y - 0.05
		if q.from.y <= LAVA:
			break
	return y


## The deep hall whose end room is at map point `at` (core/world/realm/wonders/r39/deep_halls.gd: metas `reward_at`, its floor,
## and `threshold_at`, its stair's head), null when there is none.
static func hall_at(tree: SceneTree, at: Vector2) -> Node3D:
	for h: Node in tree.get_nodes_in_group(&"deep_hall"):
		var end: Vector3 = h.get_meta(&"reward_at", Vector3.INF)
		if Vector2(end.x, end.z).distance_to(at) < 8.0:
			return h as Node3D
	return null


## Where feet go: the floor, or a hand's breadth under the surface in shallows (never the river bed).
static func walk_y(node: Node3D, x: float, z: float) -> float:
	var g := ground_y(node, x, z)
	var wl := RealmLayout.water_level_at(x, z)
	return g if is_nan(wl) or g >= wl else maxf(g, wl - 0.3)


## One foe of `kind` ("wretch", "husk", ...: core/enemy/<kind>.gd) standing at `at`, tagged so it
## counts for no other task. With a `ward` it goes for that target (Enemy.ward) and its range and
## leash cover the whole step. Null when the kind is not there.
static func spawn_foe(host: Node, kind: String, at: Vector3, tag: String, ward: WardTarget = null) -> Enemy:
	var path := "res://core/enemy/%s.gd" % kind
	if not ResourceLoader.exists(path):
		return null
	var scr := load(path) as GDScript
	if scr == null or not scr.can_instantiate():
		return null
	var e := scr.new() as Enemy
	if e == null:
		return null
	e.set_meta("quest", tag)
	Tiers.scale_stats(e, Tiers.tier_at(at))          # as strong as the country it rises in (a camp's foes are)
	host.add_child(e)
	e.station(at)
	if ward != null:
		e.ward = ward
		e.chase_range = maxf(e.chase_range, 40.0)
		e.hunt_leash = maxf(e.hunt_leash, 60.0)
	return e


## A ring of `n` foes of the given kinds round `centre` at `radius`, starting at angle `a0`
## (`arc` of the circle: TAU = all round). Each rises where it can come from (ring_spot), beside its place on the ring if that
## is in a wall, in deep water, or up or down a cliff.
static func spawn_ring(host: Node3D, kinds: Array, n: int, centre: Vector3, radius: float, a0: float, tag: String, arc := TAU, ward: WardTarget = null) -> Array[Enemy]:
	var out: Array[Enemy] = []
	if kinds.is_empty():
		return out
	var taken: Array[Vector3] = []
	for i in n:
		var at := ring_spot(host, centre, radius, a0 + arc * float(i) / float(maxi(n, 1)), taken)
		taken.append(at)
		var e := spawn_foe(host, String(kinds[i % kinds.size()]), at, tag, ward)
		if e:
			out.append(e)
	return out


## The place nearest bearing `a` on the ring where a foe can rise and reach `centre`: a floor within STEP_UP of it, dry (or no
## deeper than WADE), room for a body, nothing solid between, APART from the ones already `taken`. It turns round the ring first,
## then draws in; with no such place it rises two metres off, on the side it was meant to come from.
static func ring_spot(host: Node3D, centre: Vector3, radius: float, a: float, taken: Array[Vector3]) -> Vector3:
	var sp := Phys.try_space(host)
	var x := centre.x + cos(a) * radius
	var z := centre.z + sin(a) * radius
	if sp == null:
		return Vector3(x, ground_y(host, x, z), z)
	var body := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.4
	body.shape = cap
	body.collision_mask = Layers.WORLD | Layers.PROPS
	for k: float in [1.0, 0.75, 0.5, 0.3]:
		for t in 24:
			var b := a + float((t + 1) / 2) * (1.0 if t % 2 == 1 else -1.0) * TAU / 24.0
			x = centre.x + cos(b) * radius * k
			z = centre.z + sin(b) * radius * k
			var y := floor_y(sp, x, z)
			var wl := RealmLayout.water_level_at(x, z)
			if absf(y - centre.y) > STEP_UP or (not is_nan(wl) and wl - y > WADE):
				continue
			var at := Vector3(x, y, z)
			if taken.any(func(o: Vector3) -> bool: return o.distance_to(at) < APART):
				continue
			body.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 1.25)        # (clear of the turf, and of a slope's rise under it)
			if not sp.intersect_shape(body, 1).is_empty():
				continue
			if sp.intersect_ray(PhysicsRayQueryParameters3D.create(centre + Vector3.UP * 1.6, at + Vector3.UP * 1.6, Layers.WORLD)).is_empty():
				return at
	return Vector3(centre.x + cos(a) * 2.0, centre.y, centre.z + sin(a) * 2.0)


## The foes still standing when a live step is over. `won`: they fall with it, and pay as any kill does (BossKit.fell, as a great
## one's adds). Else they burn away where they stand and pay nothing.
static func let_go(foes: Array[Enemy], won: bool) -> void:
	prune(foes)
	for e: Enemy in foes:
		if won:
			BossKit.fell(e)
			continue
		e.sleep()                                # (its move called off, its turn given back)
		e.hp = 0.0
		e.collision_layer = 0
		if e._hp_bar != null:
			e._hp_bar.visible = false
		var tw := e.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)     # (it processes no more: a bound tween would wait on it)
		tw.tween_method(e._set_dissolve, 0.0, 1.0, 0.95)
		tw.tween_callback(e.queue_free)
	foes.clear()


## How much harder a foe's blow lands at `at` than on Hearthward's road: a ward (a walker, a standing thing) is that much
## sturdier there, so it takes the same number of them.
static func toughness(at: Vector2) -> float:
	return float(Tiers.info(Tiers.tier_at(Vector3(at.x, 0.0, at.y))).dmg)


## Free the foes still standing from a list.
static func clear_foes(foes: Array[Enemy]) -> void:
	for v: Variant in foes:                  # (a foe freed by its own death is not an Enemy any more)
		if is_instance_valid(v):
			(v as Enemy).queue_free()
	foes.clear()


## Drop the foes that are gone or down from a list.
static func prune(foes: Array[Enemy]) -> void:
	var keep: Array[Enemy] = []
	for v: Variant in foes:
		if is_instance_valid(v) and not (v as Enemy).is_queued_for_deletion() and (v as Enemy).hp > 0.0:
			keep.append(v as Enemy)
	foes.assign(keep)


## The small frame: {"layer", "bar", "label", "panel"}. Parent `layer` anywhere; free it with the encounter.
static func make_frame(title: String, max_hp: float) -> Dictionary:
	var layer := CanvasLayer.new()
	layer.name = "WardFrame"
	layer.layer = 6
	layer.visible = false                       # (show_frame: only while the wanderer is near it)
	layer.add_to_group(FRAMES)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.035, 0.04, 0.82)
	sb.border_color = Color(0.55, 0.36, 0.17)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(6)
	panel.add_theme_stylebox_override("panel", sb)
	panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	panel.offset_top = FRAME_TOP
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	panel.add_child(box)
	var label := Label.new()
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", UIType.title())                 # (14 Dec: 13 px in the default font)
	label.add_theme_font_size_override("font_size", TextDirector.px(16))
	label.add_theme_color_override("font_color", Color(0.93, 0.83, 0.62))
	box.add_child(label)
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(190.0, 9.0)
	bar.show_percentage = false
	bar.max_value = max_hp
	bar.value = max_hp
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.78, 0.3, 0.16)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.1, 0.07, 0.07)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", back)
	box.add_child(bar)
	layer.add_child(panel)
	return {"layer": layer, "bar": bar, "label": label, "panel": panel}


## Show a frame or put it away, hung under the frames already up (two steps can be near at once).
static func show_frame(f: Dictionary, on: bool) -> void:
	var layer := f.layer as CanvasLayer
	layer.visible = on
	if not on or not layer.is_inside_tree():
		return
	var up := 0
	for o: Node in layer.get_tree().get_nodes_in_group(FRAMES):
		if o == layer:
			break
		up += int((o as CanvasLayer).visible)
	(f.panel as Control).offset_top = FRAME_TOP + FRAME_STEP * float(up)


## The audit's view of a live step (escort with a `path`, or defend): [] = fine.
static func audit(id: String, si: int, stp: Dictionary) -> Array[String]:
	var bad: Array[String] = []
	var kind := String(stp.get("kind", ""))
	if not ((kind == "escort" and stp.has("path")) or kind == "defend"):
		return bad
	if not (stp.get("at", stp.get("to")) is Vector2):
		bad.append("%s step %d (%s) has no map target" % [id, si, kind])
	if kind == "escort" and (stp.path as Array).size() < 2:
		bad.append("%s step %d: an escort walks at least two points" % [id, si])
	if float(stp.get("hp", 0.0)) <= 0.0 or (kind == "defend" and float(stp.get("time", 0.0)) <= 0.0):
		bad.append("%s step %d: a %s step has health (and a time to hold)" % [id, si, kind])
	return bad
