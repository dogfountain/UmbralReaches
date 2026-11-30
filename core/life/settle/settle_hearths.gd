extends Node3D
## THE SETTLEMENTS' HEARTHS (docs/world_aaa/settlements.md): the signs that a house is lived in, read from afar at night.
##   chimney smoke   over every reach-town house (settle_sites.gd gives each house's chimney in its own frame) and over
##                   Hearthward's cottages (their emitters are found by name); a house's hearth is banked when its lamp goes
##                   out, so the smoke thins with the street (the same bedtimes as the people: settle_clock.gd)
##   lit windows     a registry row (kind WINDOW) per reach-town house, lit and put out by its own bedtime: the far cards, the
##                   ground pools and the lent lights follow (Hearthward's cottages keep the Living Windows: living_windows.gd)
##   fire seats      a ring of six logs round each settlement's fire, where the people sit and talk at the gather hour
##   steam           a pot by each fire: steam while the settlement is up and cooking
## One pass every half second over the records (about forty); no allocation per pass; emitters are made once, behind the world.
## Child of the folk stage (folk_stage.gd), which hands it the sites.
## (30 Nov, B3/NPC-5/NPC-6) The seats are the camps' modelled seat logs (camp_log.glb), not bare cylinders; a settlement whose fire
## is a waist-high brazier (Hearthward's green) gets no ground pot beside it; a Hearthward chimney whose house has no named window
## light keeps its house's bedtime (settle_clock.gd lit) instead of being put out for good on the first pass; and the Living Night
## setting no longer takes the smoke away (it is the street's sign of life, not a cost the setting is for).

const Reg := preload("res://core/world/night_life/night_registry.gd")
const Clock := preload("res://core/life/settle/settle_clock.gd")
const Trades := preload("res://core/life/folk/folk_trades.gd")
const Towns := preload("res://core/world/realm/reach_towns.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const Stage := preload("res://core/life/folk/folk_stage.gd")     ## (the stage loads this node by path: no cycle)
const SiteProps := preload("res://core/world/realm/site_props.gd")

const SMOKE_END := 150.0
const TICK := 0.5

var stage: Stage
var _built := false
var _wait := 0.0
var _tick := 0.0
var _houses: Array[Dictionary] = []          ## {key, em (GPUParticles3D), lights (Array of Light3D: Hearthward's) }
var _steam: Array[GPUParticles3D] = []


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
		var fire: Vector2 = s.fire
		if fire != Vector2.INF:
			_ring(fire, float(s.seat_r))
			if String(s.id) != "h":
				_pot(fire)                          # (Hearthward's fire is the spawn brazier, waist high: a ground pot by it read wrong)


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
	var top: Vector3 = xf * (h.chimney as Vector3)
	var em := Vfx.emitter(Color(0.34, 0.33, 0.34, 0.5), {"count": 8, "life": 4.4, "speed": Vector2(0.2, 0.5), "size": 0.9, "gravity": 0.14, "radius": 0.22, "additive": false, "damping": 0.2})
	if em == null:
		return
	em.name = "Smoke_" + String(h.key)
	em.visibility_range_end = SMOKE_END
	add_child(em)
	em.global_position = top
	em.emitting = Clock.lit(String(h.key), Reg.clock)
	var glow: Vector3 = xf * (h.glow as Vector3)
	Reg.put("settle_win_" + String(h.key), glow, Reg.Kind.WINDOW, 0.62, xf.origin.y, false, em.emitting)
	_houses.append({"key": String(h.key), "em": em, "lights": []})


## Six logs round the fire, each lying along the ring (the people's seats: folk_trades.gd seat_for): the camps' seat log.
func _ring(fire: Vector2, r: float) -> void:
	var parts: Array = SiteProps.parts("camp_log")
	for i in Trades.SEATS:
		var ang := TAU * float(i) / float(Trades.SEATS)
		var p := fire + Vector2(cos(ang), sin(ang)) * r
		var xf := Transform3D(Basis(Vector3.UP, -ang + PI * 0.5), Vector3(p.x, stage.ground_at(p), p.y))      # its length along the ring
		for pd: Dictionary in parts:
			var m := MeshInstance3D.new()
			m.mesh = pd.mesh
			if pd.get("mat") != null:
				m.material_override = pd.mat
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.visibility_range_end = 70.0
			add_child(m)
			m.global_transform = xf


## A cooking pot a metre from the fire, steaming.
func _pot(fire: Vector2) -> void:
	var p := fire + Vector2(1.15, 0.5)
	var gy := stage.ground_at(p)
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.26
	c.bottom_radius = 0.2
	c.height = 0.3
	c.radial_segments = 10
	c.rings = 1
	m.mesh = c
	m.material_override = Stage.iron_material()
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visibility_range_end = 50.0
	add_child(m)
	m.global_position = Vector3(p.x, gy + 0.2, p.y)
	var em := Vfx.emitter(Color(0.8, 0.8, 0.84, 0.28), {"count": 8, "life": 2.6, "speed": Vector2(0.15, 0.35), "size": 0.45, "gravity": 0.22, "radius": 0.14, "additive": false, "damping": 0.3})
	if em == null:
		return
	em.name = "Steam"
	em.visibility_range_end = 60.0
	add_child(em)
	em.global_position = Vector3(p.x, gy + 0.42, p.y)
	em.emitting = true
	_steam.append(em)


func _step() -> void:
	var c := Reg.clock
	for h: Dictionary in _houses:
		var em: GPUParticles3D = h.em
		if not is_instance_valid(em):
			continue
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
		if em.emitting != on:
			em.emitting = on                    # (a smoke already in the air drifts out: the particles' own lifetimes)
	var cooking := c > 0.02 and c < 0.78
	for s: GPUParticles3D in _steam:
		if is_instance_valid(s) and s.emitting != cooking:
			s.emitting = cooking
