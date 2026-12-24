extends Node3D
## THE SETTLEMENTS' HEARTHS (docs/world_aaa/settlements.md): the signs that a house is lived in, read from afar at night.
##   chimney smoke   over every reach-town house's stacks (settle_sites.gd gives them in the house's own frame) and over
##                   Hearthward's cottages (their emitters are found by name); a house's hearth is banked when its lamp goes
##                   out, so the smoke thins with the street (the same bedtimes as the people: settle_clock.gd)
##   lit windows     a registry row (kind WINDOW) per reach-town house, lit and put out by its own bedtime: the far cards, the
##                   ground pools and the lent lights follow (Hearthward's cottages keep the Living Windows: living_windows.gd)
##   fire seats      the logs round each settlement's fire, where the people sit and talk at the gather hour (folk_stage.gd lays
##                   them out clear of the walks: site.logs)
##   the pot         a kettle on a tripod over its own coals beside each reach town's fire: it steams while the fire burns and the
##                   settlement is up and cooking
## One pass every half second over the records (about forty); no allocation per pass; emitters are made once, behind the world.
## Child of the folk stage (folk_stage.gd), which hands it the sites.
## (30 Nov, B3/NPC-5/NPC-6) The seats are the camps' modelled seat logs (camp_log.glb), not bare cylinders; a settlement whose fire
## is a waist-high brazier (Hearthward's green) gets no ground pot beside it; a Hearthward chimney whose house has no named window
## light keeps its house's bedtime (settle_clock.gd lit) instead of being put out for good on the first pass; and the Living Night
## setting no longer takes the smoke away (it is the street's sign of life, not a cost the setting is for).

const Reg := preload("res://core/world/night_life/night_registry.gd")
const Clock := preload("res://core/life/settle/settle_clock.gd")
const Towns := preload("res://core/world/realm/reach_towns.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const Stage := preload("res://core/life/folk/folk_stage.gd")     ## (the stage loads this node by path: no cycle)
const SiteProps := preload("res://core/world/realm/site_props.gd")

const SMOKE_END := 150.0
const TICK := 0.5
const POT_LIP := 1.3                        ## the kettle's mouth over the ground (camp_spit.glb)

var stage: Stage
var _built := false
var _wait := 0.0
var _tick := 0.0
var _houses: Array[Dictionary] = []          ## {key, em (GPUParticles3D), lights (Array of Light3D: Hearthward's) }
var _pots: Array = []                        ## [coals and steam (Node3D), the brazier it cooks by]


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_tick = TickPhase.first(self, TICK)


func _process(delta: float) -> void:
	if not _built:
		_wait += delta
		if _wait > 1.0:
			_wait = 0.0
			var ctx: Dictionary = stage.ctx
			if bool(ctx.get("ready", false)):
				_built = true
				Phys.at_tick(_build)            # the build casts rays (FolkStage.ground_at): only inside a physics tick
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = TickPhase.next(_tick, TICK)
	_step()


func _build() -> void:
	var sites: Dictionary = stage.sites
	_hearthward_smoke()
	for g: String in sites:
		var s: Dictionary = sites[g]
		for h: Dictionary in s.houses:
			_town_house(h, g)
		_ring(s.get("logs", []))
		if String(s.id) != "h" and s.fire != Vector2.INF:
			_pot(s)                                     # (Hearthward cooks indoors, at the Keg)


## Hearthward's chimneys already smoke (village_props.gd windows); tie each to its house's lamp.
func _hearthward_smoke() -> void:
	var root := get_tree().current_scene
	if root == null:
		return
	for n: Node in root.find_children("ChimneySmoke", "GPUParticles3D", true, false):
		var em := n as GPUParticles3D
		var host := n.get_parent()
		var lights: Array = []
		for c: Node in host.get_children():
			if c is Light3D and (String(c.name).begins_with("WindowTrail_") or String(c.name).begins_with("WinTrail_")):
				lights.append(c)
		em.visibility_range_end = SMOKE_END
		# a house with no named window light keeps a bedtime of its own (its smoke was put out on the first pass, for good)
		_houses.append({"key": "", "em": em, "lights": lights, "own": "hw_" + String(host.name)})


func _town_house(h: Dictionary, tid: String) -> void:
	var at: Vector2 = h.at
	var xf := Transform3D(Basis(Vector3.UP, float(h.yaw)), Vector3(at.x, 0.0, at.y))
	var found := false
	for p: Dictionary in Towns.placed:
		if String(p.town) == tid and String(p.kind) == String(h.kind):
			var o: Vector3 = (p.xf as Transform3D).origin
			if Vector2(o.x, o.z).distance_to(at) < 1.0:
				xf = p.xf
				found = true
				break
	if not found:
		xf.origin.y = stage.ground_at(at)
	var key := String(h.key)
	var lit := Clock.lit(key, Reg.clock)
	Reg.put("settle_win_" + key, xf * (h.glow as Vector3), Reg.Kind.WINDOW, 0.62, xf.origin.y, false, lit)
	var tops: Array = h.chimneys
	_houses.append({"key": key, "em": _smoke(xf * (tops[0] as Vector3), key, lit) if not tops.is_empty() else null, "lights": []})
	for i in range(1, tops.size()):                      # (a second stack keeps the same hours)
		_houses.append({"key": key, "em": _smoke(xf * (tops[i] as Vector3), "%s_%d" % [key, i], lit), "lights": []})


func _smoke(top: Vector3, nm: String, lit: bool) -> GPUParticles3D:
	var em := Vfx.emitter(Color(0.52, 0.51, 0.55, 0.5), {"count": 8, "life": 4.4, "speed": Vector2(0.55, 0.9), "size": 0.9, "gravity": 0.14, "radius": 0.22, "additive": false, "damping": 0.05})
	if em == null:
		return null
	em.name = "Smoke_" + nm
	em.visibility_range_end = SMOKE_END
	add_child(em)
	em.global_position = top
	em.emitting = lit
	return em


## The logs round the fire, each lying along the ring (the people's seats: folk_stage.gd `_ring_of`): the camps' seat log, solid
## (0.38 m: a step, not a wall).
func _ring(logs: Array) -> void:
	for l: Array in logs:
		stage.place_solid("camp_log", l[0], float(l[1]), float(l[2]), 70.0)


## A kettle hung on a tripod over its own coals, just outside the ring (the camps' spit: art/models/props/camp_spit.glb). It was a
## pot on the cold grass beside a waist-high brazier.
func _pot(s: Dictionary) -> void:
	var fire: Vector2 = s.fire
	var at := stage.clear_near(fire, float(s.ring) + 2.1, 1.2)
	if at == Vector2.INF:
		return
	var gy := stage.ground_near(at, stage.ground_at(fire))
	stage.place_solid("camp_spit", at, 0.6, gy, 60.0)
	var root := Node3D.new()
	root.name = "Cooking"
	add_child(root)
	root.global_position = Vector3(at.x, gy, at.y)
	var coal := MeshInstance3D.new()
	var cb := CylinderMesh.new()
	cb.top_radius = 0.2
	cb.bottom_radius = 0.34
	cb.height = 0.1
	cb.radial_segments = 10
	cb.rings = 1
	coal.mesh = cb
	coal.material_override = Stage.coal_material()
	coal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	coal.visibility_range_end = 60.0
	root.add_child(coal)
	coal.position.y = 0.05
	var em := Vfx.emitter(Color(0.8, 0.8, 0.84, 0.28), {"count": 8, "life": 2.6, "speed": Vector2(0.25, 0.5), "size": 0.45, "gravity": 0.22, "radius": 0.14, "additive": false, "damping": 0.05})
	if em != null:
		em.name = "Steam"
		em.visibility_range_end = 60.0
		root.add_child(em)
		em.position.y = POT_LIP
	_pots.append([root, s.get("fire_node")])


func _step() -> void:
	var c := Reg.clock
	for h: Dictionary in _houses:
		var em: Variant = h.em
		var key: String = h.key
		var on := false
		if key == "":
			var ls: Array = h.lights
			if ls.is_empty():
				on = Clock.lit(String(h.get("own", "")), c)
			for l: Variant in ls:
				if is_instance_valid(l) and (l as Light3D).visible:
					on = true
					break
		else:
			on = Clock.lit(key, c)
			Reg.set_on("settle_win_" + key, on)
		if is_instance_valid(em) and em.emitting != on:
			em.emitting = on                    # (a smoke already in the air drifts out: the particles' own lifetimes)
	var cooking := c > 0.02 and c < 0.78
	for pt: Array in _pots:
		var root: Node3D = pt[0]
		var on := cooking and (not is_instance_valid(pt[1]) or bool(pt[1].get("lit")))
		if root.visible != on:
			root.visible = on
			var em := root.get_node_or_null("Steam") as GPUParticles3D
			if em != null:
				em.emitting = on
