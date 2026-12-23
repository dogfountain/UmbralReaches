extends Node3D
## THE NIGHT'S VFX LIBRARY (events in, pooled effects out). Every one reads in the dark by shape and colour, and every one is
## drawn on the real-FX kit (core/vfx/real: textured shapes, pooled) or a Vfx light: capped, and made nothing until the event happens. Together with
## hit_reads.gd (blows and kills), telegraph_glow.gd (enemy casts and breaks) and arena_light.gd (boss phases):
##   CASTS           when the wanderer begins a staged cast (Events.cast_started) a rune ring closes on the ground at his feet over the
##                   cast's time, in the skill's colour (ember orange, umbral violet, light blue-white); finishing it throws a burst
##                   (the ground spells' own waves are the skills': core/vfx/real/skills); breaking it is a red fizzle at his
##                   hand. Since 9 Dec the ring and bursts are the real-FX kit's (RealFx.wave, RealFx.burst), not flat rings and dots;
##   STATUSES        every buff and debuff (Events.status_changed) is a small continuous effect on whoever carries it, in the
##                   status's own colour (core/skills/combat_state.gd DEFS), each one textured shape of the kit (9 Dec, were
##                   sprays of dots): a lick of fire up a foe with an Ember Scar (taller per stack), a violet blot on a Sundered
##                   one, a red star over a Shaken one, a violet ring closing under the Umbral Mark, a faint violet veil round
##                   the wanderer's Resonance and a gold ring at his feet for a Rift Surge;
##                   at most ten carriers at a time, four a second between them;
##   PICKUPS         an item gained (Events.item_gained): a small gold star and a ring of light at the wanderer's feet;
##   LEVEL-UP        the Hearth's leveled_up: a tall column of light (one card, one tween) over the wanderer, two bands of gold
##                   running out, embers rising, a flash, and the landmark cards flare a moment (the registry pulse).
## No work between events beyond the status carriers. Skipped with the Living Night off.

const TickPhase := preload("res://core/util/tick_phase.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const Access := preload("res://ui/access.gd")

const MAX_CARRIERS := 10

var _carriers := {}                       ## instance id -> {"n": Node3D, "st": {status id -> stacks}}
var _tick := 0.0
var _slot := 0
var _column: MeshInstance3D
var _col_t := -1.0
var _hearth: Node
var _hearth_t := 1.0
var _hearth_tries := 0
var _wounded := {}                        ## instance id -> msec the wound read ends
static var _col_tex: ImageTexture
static var _red_pal := {}


func _ready() -> void:
	_tick = TickPhase.first(self, 0.25)
	Events.cast_started.connect(_on_cast_started)
	Events.cast_stopped.connect(_on_cast_stopped)
	Events.skill_cast.connect(_on_skill_cast)
	Events.status_changed.connect(_on_status)
	Events.combat_damage.connect(_on_damage)
	Events.item_gained.connect(_on_item)
	_build_column()


func _player() -> Node3D:
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D


## The colour a skill's effects take, from what its name says of it.
static func skill_colour(id: StringName) -> Color:
	var s := String(id)
	if s.contains("lance") or s.contains("ember") or s.contains("fire"):
		return Color(2.4, 0.9, 0.25)
	if s.contains("ward") or s.contains("peal") or s.contains("light") or s.contains("kindle"):
		return Color(1.3, 1.7, 2.4)
	return Color(1.4, 0.6, 2.6)


# --- casts -----------------------------------------------------------------------------------------

func _on_cast_started(id: StringName, total: float) -> void:
	if not Reg.enabled or total < 0.2:
		return
	var p := _player()
	if p == null:
		return
	RealFx.wave(p.global_position, 1.7, skill_colour(id), total, Vector3.UP, true)      # (9 Dec: was a flat ring; a band of light drawn in)


func _on_cast_stopped(id: StringName, reason: StringName) -> void:
	if not Reg.enabled:
		return
	var p := _player()
	if p == null:
		return
	var at := p.global_position + Vector3(0.0, 1.1, 0.0)
	if reason == &"done":
		RealFx.burst(at, skill_colour(id))
	elif reason == &"interrupted" or reason == &"moved":
		RealFx.burst(at, Color(2.0, 0.4, 0.3), {"gravity": -7.0})


func _on_skill_cast(id: StringName) -> void:
	if not Reg.enabled:
		return
	var p := _player()
	if p == null:
		return
	var s := String(id)
	var r := 0.0
	if s.contains("nova"):
		r = 6.0
	elif s.contains("peal"):
		r = 9.0
	elif s.contains("ward"):
		r = 3.2
	if r > 0.0:
		var c := skill_colour(id)           # (9 Dec: the flat white hoop over the spell is gone; each skill draws its own wave)
		Vfx.light(p.global_position + Vector3(0.0, 0.8, 0.0), c, 2.8, r + 3.0, 0.3, 2)


# --- statuses --------------------------------------------------------------------------------------

## A foe struck below a third of its health is WOUNDED for eight seconds: it leaks dim red sparks as a status does (a read of "nearly down" in the dark).
func _on_damage(target: Node, _amount: float, _crit: bool, _school: StringName, _at: Vector3) -> void:
	if not Reg.enabled or not (target is Enemy):
		return
	var e := target as Enemy
	if e.is_alive() and float(e.hp) < 0.3 * float(e.max_hp) and not e.boss:
		_on_status(e, &"wounded", 1, 8.0)
		if _carriers.has(e.get_instance_id()):          # a refused carrier (cap) would leave an entry nothing sweeps
			_wounded[e.get_instance_id()] = Time.get_ticks_msec() + 8000


func _on_status(target: Node, id: StringName, stacks: int, _left: float) -> void:
	if not (target is Node3D):
		return
	var key := target.get_instance_id()
	if stacks <= 0:
		if _carriers.has(key):
			(_carriers[key].st as Dictionary).erase(id)
			if (_carriers[key].st as Dictionary).is_empty():
				_carriers.erase(key)
		return
	if not _carriers.has(key):
		if _carriers.size() >= MAX_CARRIERS:
			return
		_carriers[key] = {"n": target, "st": {}}
	_carriers[key].st[id] = stacks


func _process(delta: float) -> void:
	if _hearth == null:
		_hearth_t -= delta
		if _hearth_t <= 0.0:
			_hearth_tries += 1
			_hearth_t = 2.0 if _hearth_tries < 8 else 40.0     # (a group lookup now; still not forever at two seconds)
			_look_for_hearth()
	if _col_t >= 0.0:
		_col_t += delta
		var u := _col_t / 2.2
		if u >= 1.0:
			_col_t = -1.0
			_column.visible = false
		else:
			var a := (1.0 - u) * smoothstep(0.0, 0.08, u)
			(_column.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.85, 0.5, a * Access.flash())
			_column.scale = Vector3(1.6 + 2.0 * u, 26.0, 1.0)
	if not Reg.enabled or _carriers.is_empty():
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = TickPhase.next(_tick, 0.25)
	# one carrier a quarter second (four bursts a second between however many there are)
	var keys := _carriers.keys()
	_slot = (_slot + 1) % keys.size()
	var key: int = keys[_slot]
	var rec: Dictionary = _carriers[key]
	var o: Variant = rec.n
	if not is_instance_valid(o) or not (o as Node).is_inside_tree() or (o is Enemy and not (o as Enemy).is_alive()):      # (nothing burns or bleeds on over a body)
		_carriers.erase(key)
		_wounded.erase(key)
		return
	if _wounded.has(key) and Time.get_ticks_msec() > int(_wounded[key]):
		_wounded.erase(key)
		_on_status(o as Node, &"wounded", 0, 0.0)
		return
	var n := o as Node3D
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_to(n.global_position) > 38.0:
		return
	for sid: StringName in rec.st:
		_status_burst(n, sid, int(rec.st[sid]))


## One carrier's status, on the real-FX kit (9 Dec, Luke: no "fake particles": these were sprays of round dots). Each is one
## small textured SHAPE on the body, under a second long, so the four a second played here hold a handful of the kit's pooled
## shapes and none of its particle emitters (a skill's own embers are never stolen for a status).
func _status_burst(n: Node3D, id: StringName, stacks: int) -> void:
	var feet := n.global_position
	var at := feet + Vector3(0.0, 1.0, 0.0)
	match id:
		&"ember_scar":                     # a lick of fire up the body, taller with the stacks
			var h := float(n.get("hp_bar_y")) if "hp_bar_y" in n else 1.9
			AfflictFx.lick(feet + Vector3.UP * h * 0.5, 0.45 + 0.1 * float(stacks), n)
		&"sundered":                       # a pale violet blot where the guard broke
			RealFx.card(at + Vector3(0.0, 0.25, 0.0), &"umbral", &"splat", 0.3, 0.5, {"to": 0.75, "tin": 0.0, "tout": 0.7, "grow": 3.0, "distort": 0.07,
				"edge": 0.2, "soft": 0.06, "energy": 0.7})
		&"shaken":                         # a red star over the head
			RealFx.card(at + Vector3(0.0, 0.6, 0.0), _red(), &"star", 0.2, 0.3, {"to": 0.6, "erode": Vector2(0.02, 0.5), "tin": 0.0, "tout": 0.7, "solid": 0.0})
		&"wounded":                        # a dim red blot at the chest: nearly down
			RealFx.card(at, _red(), &"splat", 0.25, 0.5, {"to": 0.55, "tin": 0.0, "tout": 0.7, "grow": 3.0, "distort": 0.07, "edge": 0.2, "soft": 0.06,
				"energy": 0.5})
		&"resonance":                      # a thin veil of violet rising round the wanderer, fuller with the stacks (kept faint: the lens is behind him)
			RealFx.pillar(feet, &"umbral", &"wisp", 0.5, 0.42, 1.7, 1.0, {"body": 0.0, "tile": Vector2(2.0, 0.4), "scroll": Vector2(0.05, -0.7), "distort": 0.2,
				"erode": Vector2(0.2, 0.6), "fade": Vector3(0.1, 0.6, 0.0), "tin": 0.3, "tout": 0.5, "fresnel": 0.6, "depth": 0.8, "soft": 0.08, "twist": 0.6,
				"energy": 0.1 + 0.05 * float(stacks)})
		&"surge":                          # a gold ring running out at the feet
			RealFx.wave(feet, 0.8, &"lantern", 0.45)
		_:                                 # the Umbral Mark: a violet ring closing on the ground under it (at the chest it was a hairline hoop)
			RealFx.wave(feet, 0.8, &"umbral", 0.6, Vector3.UP, true)


## The red of a shaken or wounded foe as a kit palette, made once (a Color element would build one at every play).
static func _red() -> Dictionary:
	if _red_pal.is_empty():
		_red_pal = RealPalette.custom(Color(1.6, 0.4, 0.35))
	return _red_pal


# --- pickups and the level -------------------------------------------------------------------------

func _on_item(_id: String, amount: int, _total: int) -> void:
	if not Reg.enabled or amount <= 0:
		return
	var p := _player()
	if p == null:
		return
	RealFx.pop(p.global_position + Vector3(0.0, 0.6, 0.0), 0.3, &"lantern", 0.3)      # (9 Dec: was eight dots and a flat ring)
	RealFx.wave(p.global_position, 0.9, &"lantern", 0.4)


func _on_level(_level: int, _points: int) -> void:
	if not Reg.enabled:
		return
	var p := _player()
	if p == null:
		return
	var c := Color(2.4, 1.8, 0.7)
	# (9 Dec: were two flat rings and sixty dots) two bands of golden light running out, and embers rising through the column
	var o := {"body": 0.14, "width": 0.5, "tout": 0.55, "distort": 0.08, "edge": 0.2, "depth": 0.6, "energy": Access.flash()}
	RealFx.ring(p.global_position, Vector3.UP, &"lantern", &"wisp", 1.6, 8.0, 1.0, o)
	RealFx.ring(p.global_position, Vector3.UP, &"lantern", &"wisp", 0.8, 4.0, 0.7, o)
	RealFx.embers(p.global_position + Vector3(0.0, 0.3, 0.0), &"lantern", {"life": 1.8, "radius": 1.0, "lift": 1.6, "cone": 0.4, "speed": Vector2(0.5, 2.0)})
	Vfx.light(p.global_position + Vector3(0.0, 1.2, 0.0), c, 4.0, 14.0, 1.2, 3)
	Reg.pulse = Access.flash()
	_column.global_position = p.global_position + Vector3(0.0, 13.0, 0.0)
	_column.visible = true
	_col_t = 0.0


## The column of light over a level: one tall billboard card, stretched and faded by a clock (no tween object, no light).
func _build_column() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mat := column_material()
	_column = MeshInstance3D.new()
	_column.mesh = quad
	_column.material_override = mat
	_column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_column.top_level = true
	_column.visible = false
	_column.extra_cull_margin = 40.0
	add_child(_column)


## The Hearth (progression) is built after this node: looked for every two seconds until it exists (then its level-up is
## listened to, and the looking stops). By its group: a find_child by name searched the whole tree (56,000 nodes) and could
## stop at the tavern's fire light, also "Hearth", and so search again every forty seconds for ever (Living Night costs, 21 Nov).
func _look_for_hearth() -> void:
	var h := get_tree().get_first_node_in_group(&"hearth")
	if h != null and h.has_signal("leveled_up"):
		_hearth = h
		h.connect("leveled_up", _on_level)


## The level-up column's material: an additive billboard card (NightWarm draws one behind the loading cover).
static func column_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = _beam_tex()
	m.albedo_color = Color(1.0, 0.85, 0.5, 0.0)
	m.disable_fog = true
	return m


static func _beam_tex() -> ImageTexture:
	if _col_tex:
		return _col_tex
	var w := 32
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var u := absf(float(x) + 0.5 - w * 0.5) / (w * 0.5)
			var v := float(y) / float(h)
			var a := pow(clampf(1.0 - u, 0.0, 1.0), 2.5) * (0.25 + 0.75 * sin(v * PI))
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_col_tex = ImageTexture.create_from_image(img)
	return _col_tex
