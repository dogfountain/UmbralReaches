class_name Brazier
extends Interactable
## A kindle-able light: checkpoint, Gloom cleanse, and the warm accent that marks gameplay.

@export var start_lit := false
@export var light_radius := 11.0
@export var lit_energy := 8.5        ## warm pool on dark ground; 20 washed yards orange
@export var lit_range := 11.5

signal lit_changed(on: bool)              ## _set_lit: the ember post and the cold glint follow it
var lit := false
var _spawn_at := Vector3(INF, 0.0, 0.0)           ## spawn_point(), found once for the 'already resting here' test
var _t := 0.0
var _energy := 0.0

@onready var _light: OmniLight3D = $Light
@onready var _flame: GPUParticles3D = $Flame
@onready var _coals: MeshInstance3D = $Coals
var _coal_mat: StandardMaterial3D
var _crackle: AudioStreamPlayer3D


const BRAZIER_LOOP := preload("res://art/audio/brazier_loop.wav")
const EmberPost := preload("res://core/world/ember_post.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const FirePlume := preload("res://core/world/fire_plume.gd")
## The fires' names, by node name (the Ember Road's menu, the maps, the tasks): every fire the Realm places (realm_bosses.gd) has its
## own. Asked of the ground, two in one country's ring were both its fire, and one named before it was set down took Hearthward's.
const FIRE_NAMES := {"Sanctuary": "Hearthward's fire", "StairFoot": "The meadow fire", "Shrine": "The henge-stair fire",
	"Landing": "The Barrow Field fire", "Threshold": "The fen fire", "SummitFire": "The summit fire",
	"OssuaryGate": "The Ossuary's gate fire", "CrossingFire": "The Crossing fire",
	"QuarryFire": "The Saints' Quarry fire", "HoldsFire": "The Rooted Holds fire", "FoundryFire": "The Founder's Pits fire",
	"MoorFire": "The Lanternless Moor fire", "OrchardFire": "The Cinder Orchard fire", "FieldFire": "The Waiting Field fire",
	"MereFire": "Corvin's Mere fire", "OakFire": "The Grandmother Oak fire", "WellFire": "The Southern Downs fire",
	"WeirfordFire": "The Weirford fire", "SorrowFire": "The Sorrow's Banks fire", "HierarchFire": "The Empty Plinth fire",
	"SiegeFire": "The siege road fire", "StillwaterFire": "The Stillwater fire", "AnchorFire": "The Anchorholds fire",
	"SaltFire": "The Saltmarket fire", "GreyfellFire": "The Greyfell fire", "LanternFire": "The Lanternwood fire",
	"BarrowFire": "The Kings' Barrows fire", "ReedFire": "The Reedholm fire", "FallowFire": "The Fallowmere fire",
	"ArchesFire": "The Long Arches fire", "SouthwoodFire": "The Southwood fire", "BellfallFire": "The Bellfall fire",
	"LastlightFire": "The Lastlight fire", "NaveFire": "The Drowned Nave fire", "CairnFire": "The Thousand Cairns fire"}
const FIRE_LIGHT := Color(1.0, 0.52, 0.18)         ## a kindled fire throws a deep orange (about 1900 K) on the dark ground
const MAP_LIT := Color(1.0, 0.62, 0.3)
const MAP_COLD := Color(0.5, 0.48, 0.52)
const StaffSfx := preload("res://core/vfx/staff_sfx.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const NightReg := preload("res://core/world/night_life/night_registry.gd")
const Wayfinding := preload("res://core/world/realm/realm_wayfinding.gd")
## The lit coals' emission (the cold ones 0): they stay gold-orange under AgX, not a white blob (were 4.0, then 1.6)
const COAL_GLOW := 0.85
const COAL_LAYER := 1 << 13                ## render layer 14: the coal bed, left out of its own fire's light (nothing else uses it)
static var _ember_tex: Texture2D


## The coal bed's ember mask, shared: cellular noise, black on the lumps, bright in the seams between them.
static func ember_mask() -> Texture2D:
	if _ember_tex == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		n.frequency = 0.06
		var ramp := Gradient.new()
		ramp.set_color(0, Color.WHITE)
		ramp.set_color(1, Color.BLACK)
		ramp.set_offset(1, 0.2)
		ramp.add_point(0.07, Color(0.6, 0.6, 0.6))      # (1 Dec still: 0.45 lit most of the lump: a pale peach bed; the seams only now)
		var t := NoiseTexture2D.new()
		t.width = 128
		t.height = 128
		t.seamless = true
		t.noise = n
		t.color_ramp = ramp
		_ember_tex = t
	return _ember_tex


## The kit's "coals" (OssKit.mat; 1 Dec, section 3: "glow"'s coal mottle drew square cells on top and a leaded lattice on the sides,
## a yellow checker with X marks at the Keg's hearth): a lit brazier bed's look, world-triplanar (the kit's boxes have no UVs).
static func kit_coals(m: StandardMaterial3D) -> void:
	m.albedo_color = Color(0.085, 0.075, 0.07)
	m.roughness = 1.0
	m.emission_enabled = true
	m.emission_texture = ember_mask()
	m.emission = Color(1.0, 0.36, 0.08)
	m.emission_energy_multiplier = COAL_GLOW
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * 3.0


func _ready() -> void:
	_far_t = TickPhase.first(self, 0.5)       # the Realm's fires look at the camera on frames of their own
	DressedProps.dress_brazier(self)
	add_to_group(Groups.INTERACTABLE)
	add_to_group(Groups.BRAZIER)
	# r33 world: every fire is a stop on the Ember Road (fire_road.gd): a map marker, and an ember-post
	# beside it to travel from once it is lit
	add_to_group(&"map_marker")
	set_meta(&"map_kind", "travel")
	set_meta(&"map_label", display_name())
	var dup := get_node_or_null("EmberPost")
	if dup != null and dup.get("brazier") != self:
		dup.name = "EmberPostCopy"               # Area.make_brazier duplicates a dressed fire: a fresh post
		dup.queue_free()
	for stale in ["FarPlume", "Beacon_"]:                  # Area.make_brazier duplicates a dressed fire with its far plume and beacon: they belong to Hearthward's
		var old := get_node_or_null(stale)
		if old != null and old.get("brazier") != self:
			old.name = stale + "Copy"
			old.queue_free()
	if get_node_or_null("EmberPost") == null:
		var post := EmberPost.new()
		post.name = "EmberPost"
		post.brazier = self
		add_child(post)
	_t = randf() * 10.0
	if String(name) == "Sanctuary":
		_far_glow.call_deferred()
	# Each shadowed point light re-renders scene geometry into both faces of a dual-paraboloid map.
	# Past ~22 m the shadow is not readable anyway, so drop it there and keep the light itself.
	_light.set_meta("light_class", "beacon")
	LightPolicy.apply_fade(_light)
	_coal_mat = (_coals.material_override as StandardMaterial3D).duplicate()
	# (1 Dec: coals.tres glows 0.35 everywhere, so a cold bed drew as a flat orange disc) dark coal and ash, lit only in the
	# cracks of a cellular mask: cold the mask is off (energy 0), lit the embers glow under the flame
	_coal_mat.albedo_color = Color(0.085, 0.075, 0.07)
	_coal_mat.roughness = 1.0
	_coal_mat.emission_texture = ember_mask()
	_coal_mat.emission = Color(1.0, 0.36, 0.08)       # a deep ember orange in the seams
	_coal_mat.uv1_triplanar = true                   # (the bed's own UVs drew the mask as one flat orange)
	_coal_mat.uv1_scale = Vector3.ONE * 3.0
	_coals.material_override = _coal_mat
	# the bed is not lit by its own fire (0.7 m under the light it drew as a flat peach disc, the 1 Dec still): its glow is its seams
	_coals.layers = COAL_LAYER
	_light.light_cull_mask &= ~COAL_LAYER
	_set_lit(start_lit, false)
	_crackle = AudioStreamPlayer3D.new()
	_crackle.bus = &"Ambience"
	_crackle.name = "Crackle"
	var loop := (BRAZIER_LOOP as AudioStreamWAV).duplicate()
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_crackle.stream = loop
	Brazier.fire_voice(_crackle)
	add_child(_crackle)
	if lit:
		_crackle.play(_loop_start())


## Hearthward's fire is the Realm's home: it reads from afar as a warm point (the landmark beacon's glow), like every landmark's.
func _far_glow() -> void:
	if is_inside_tree() and Vector2(global_position.x, global_position.z).distance_to(Vector2(RealmLayout.SPAWN.x, RealmLayout.SPAWN.z)) < 8.0:     # Hearthward's only (other areas have a Sanctuary too)
		Wayfinding.beacon(self, global_position + Vector3.UP * 1.4, "", Color(1.0, 0.66, 0.34), 0.0, 1.5, 4.0, true, 0.0)
		var plume := MeshInstance3D.new()
		plume.set_script(FirePlume)
		plume.set("brazier", self)
		plume.name = "FarPlume"
		plume.add_to_group(Groups.CULL_SKIP)          # before it enters the tree: the Realm's size ranges would end a thin card at ~130 m
		add_child(plume)
		plume.global_position = global_position + Vector3.UP * 2.2


func can_interact() -> bool:
	return not lit                         # lit: the fire's FireSpot speaks for it ("Claim the fire · Kindling")


## Already the wanderer's checkpoint (FireSpot then offers "Tend the fire", not "Rest").
func is_checkpoint() -> bool:
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Player if is_inside_tree() else null
	if p == null:
		return false
	if _spawn_at.x == INF:
		_spawn_at = spawn_point()
	return p.checkpoint.distance_to(_spawn_at) < 1.0


func interact_text() -> String:
	if lit:
		return "[%s]  Rest" % Interactable.prompt_key()
	return "[%s]  Kindle the brazier" % Interactable.prompt_key()


func interact_feel() -> StringName:
	return &"cast"


func interact(by: Node) -> void:
	if lit:
		remember(by)                         # resting at any lit fire moves the checkpoint here (relics swap in the satchel)
		return
	_set_lit(true, true)
	var pl := by as Player
	if pl != null:
		pl.set_checkpoint(spawn_point())
	else:
		push_warning("Brazier %s: kindled by %s, which is not a Player: no checkpoint saved" % [name, by])
	Events.brazier_kindled.emit(self)
	# every fire by its one name (display_name: FIRE_NAMES, else its place's); 30 Nov: a second table named only four
	Events.toast.emit("%s burns." % display_name())       # (the lesson is Hints' one "gloom" line, not a second sentence here)


## r33: what the Ember Road and the map call this fire (one made elsewhere, Area.make_brazier: named for its place).
func display_name() -> String:
	if FIRE_NAMES.has(String(name)):
		return String(FIRE_NAMES[String(name)])
	if not is_inside_tree():
		return "A brazier"
	var r := RealmLayout.region_at(global_position.x, global_position.z)
	return ("The %s fire" % String(r.name).trim_prefix("The ")) if r.has("name") else "A brazier"


## Make this fire the wanderer's respawn (a rest here, r30). The checkpoint used to move only on
## the first kindle, so a death went back to the last fire LIT, not the last fire rested at.
## Says so once per change; returns true when it moved.
func remember(by: Node, quiet := false) -> bool:
	if not lit or by == null:
		return false
	var pl := by as Player
	if pl == null:
		push_warning("Brazier %s: remember(%s) is not a Player: the checkpoint did not move" % [name, by])
		return false
	var at := spawn_point()
	if pl.checkpoint.distance_to(at) < 1.0:
		return false
	pl.set_checkpoint(at)
	if not quiet:                                # (the camp says it in its own line)
		Events.toast.emit("The fire will remember you.")
	return true


## The lit brazier whose light covers `pos` (the nearest), or null.
static func lit_at(tree: SceneTree, pos: Vector3) -> Brazier:
	var best: Brazier = null
	var best_d := INF
	for n in tree.get_nodes_in_group(Groups.LIGHT_SOURCE):
		var b := n as Brazier
		if b == null or not b.lit:
			continue
		var d := b.global_position.distance_to(pos)
		if d <= b.light_radius * WxState.fire_reach and d < best_d:       # rain and hail dampen a fire's reach, a fire sky feeds it (core/weather)
			best_d = d
			best = b
	return best


## The Hearthfire (core/life/progression/hearth.gd) widens every fire's sanctuary: `r` is the new
## LightGrid radius. The light's own range grows with it so the warm circle reads as far as it
## holds (the pool equals the sanctuary).
func set_reach(r: float) -> void:
	if not has_meta(&"reach_base"):
		set_meta(&"reach_base", Vector2(light_radius, lit_range))      # the hearth reads this as the base
	if is_equal_approx(r, light_radius):
		return
	light_radius = r
	lit_range = _pool_range()
	if lit:
		LightGrid.register(self, light_radius)
		var b: Variant = _light.get_meta(&"base", {})
		if b is Dictionary:
			(b as Dictionary)["r"] = lit_range * POOL_PAST     # (30 Nov, LL-32: 1.0 here and 1.25 at the kindle: one rule now)
			_light.set_meta(&"base", b)
			LightPolicy.apply_fade(_light)
			LightPolicy.apply_illumination(_light)


## A fire's voice (A-FIRE, 14 Dec, Luke: "why does fire sound horrible and so loud"): it was 0 dB with the default 10 m unit
## size and +3 dB cap, so inside 10 m every fire played its whole bright loop over the steps, as loud as a bolt's impact. Now
## a fire is heard at a few steps, under the steps and the score: full level inside CRACKLE_UNIT, -6 dB a doubling past it,
## dulled with distance, gone by CRACKLE_REACH (-20 dB there already, so no edge). Each fire on its own pitch, so two side by
## side do not snap the same snaps. Measured on the real buses (PROBLEMS A-FIRE): from the camera 4 m off a fire is -48 LUFS
## against walking steps -44, the score -31 and a bolt's hits -29 (it was -24, over all of them).
const CRACKLE_DB := -18.0
const CRACKLE_UNIT := 3.0
const CRACKLE_REACH := 30.0


static func fire_voice(p: AudioStreamPlayer3D, db := CRACKLE_DB) -> void:
	p.volume_db = db
	p.unit_size = CRACKLE_UNIT
	p.max_db = db + 4.0                                  # standing in it is no louder than 4 dB over its unit-size level
	p.max_distance = CRACKLE_REACH
	p.attenuation_filter_cutoff_hz = 3500.0              # farther is a little duller (mild: Godot drives this filter by the
	p.attenuation_filter_db = -8.0                       # attenuation after volume_db, so at -24 a quiet voice lost its snaps)
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	p.pitch_scale = randf_range(0.9, 1.08)


## Where in the crackle's loop a fire starts (WX-11, 30 Nov: every fire started at 0, so fires side by side crackled in step).
func _loop_start() -> float:
	var len_s := _crackle.stream.get_length() if _crackle != null and _crackle.stream != null else 0.0
	return randf() * len_s if len_s > 0.1 else 0.0


## The light's range over the pool's (LL-32, verified 30 Nov: the visible light reaches 1.25 x the sanctuary once the beacon
## policy's x1.4 is divided out, where an omni light's falloff leaves the bright edge at about the sanctuary's own; the audit's
## 15.4 m against 11 was from before _set_lit used _pool_range, and set_reach dropped the 1.25, now it keeps it).
## (1 Dec: 1.25 -> 1.05 with the beacon's steeper falloff, LightPolicy.ILLUM: the light's window ends at 11.5 m, the canopies past the
## sanctuary no longer take its tail)
const POOL_PAST := 1.05
## A lit fire in rain hisses (WX-22): the rain bed on the fire, pitched up, as loud as the rain at the camera is heavy.
const HISS := preload("res://art/audio/weather/rain_water.ogg")
var _hiss: AudioStreamPlayer3D


func _hiss_tick() -> void:
	var want := 0.0
	if lit and not _far:
		want = clampf(maxf(WxState.wet, WxState.front_rain) * (1.0 - WxState.shelter), 0.0, 1.0)
	if want < 0.05:
		if _hiss != null and _hiss.playing:
			_hiss.stop()
		return
	if _hiss == null:
		_hiss = AudioStreamPlayer3D.new()
		_hiss.name = "RainHiss"
		_hiss.bus = &"Ambience"
		_hiss.stream = HISS
		_hiss.pitch_scale = 1.7
		_hiss.unit_size = CRACKLE_UNIT                  # (A-FIRE: the default 10 m held the hiss at full level all round the fire)
		_hiss.attenuation_filter_cutoff_hz = 3000.0
		_hiss.attenuation_filter_db = -8.0
		_hiss.max_distance = 12.0
		_hiss.position = Vector3.UP * 0.8
		add_child(_hiss)
	_hiss.volume_db = linear_to_db(want) + CRACKLE_DB - 6.0
	if not _hiss.playing:
		_hiss.play(randf() * HISS.get_length())


## The authored range that, after the beacon class widens it, ends exactly where the sanctuary ends (x POOL_PAST at the light).
func _pool_range() -> float:
	return light_radius / float((LightPolicy.ILLUM[&"beacon"] as Array)[1])


func kindle_quiet() -> void:
	if not lit:
		_set_lit(true, false)


## Where a kindle sends you back: 1.8 m in front of the bowl, ON the ground there. The fixed +0.3 m
## put the Threshold's point 0.6 m under the fen's rising slope (a respawn inside the terrain);
## now the point is dropped onto whatever is below it, trying the other sides if the front is bad.
func spawn_point() -> Vector3:
	var front := global_position + global_basis * Vector3(0.0, 0.3, 1.8)
	if not is_inside_tree():
		return front
	var space := Phys.try_space(self)
	if space == null:
		# outside the physics window (physics on its own thread): the point last found in it for this placement
		if _sp_at != Vector3.INF and _sp_xf.is_equal_approx(global_transform):
			return _sp_at
		Phys.at_tick(spawn_point)
		return _sp_at if _sp_at != Vector3.INF else front
	_sp_xf = global_transform
	_sp_at = _find_spawn_point(space, front)
	return _sp_at


## Round the bowl, its front first.
const SIDES: Array[Vector3] = [Vector3(0, 0, 1.8), Vector3(0.9, 0, 1.56), Vector3(-0.9, 0, 1.56), Vector3(1.8, 0, 0), Vector3(-1.8, 0, 0),
	Vector3(1.27, 0, -1.27), Vector3(-1.27, 0, -1.27), Vector3(0, 0, -1.8)]
var _sp_at := Vector3.INF                ## spawn_point() as last found in the physics window, for _sp_xf
var _sp_xf := Transform3D()


func _find_spawn_point(space: PhysicsDirectSpaceState3D, front: Vector3) -> Vector3:
	var excl: Array[RID] = []
	for c in find_children("*", "CollisionObject3D", true, false):
		excl.append((c as CollisionObject3D).get_rid())
	var room := PhysicsShapeQueryParameters3D.new()          # a body has room there (the Ossuary's gate fire woke you with a shoulder in a pillar)
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.7
	room.shape = cap
	room.collision_mask = Layers.WORLD | Layers.PROPS
	for side: Vector3 in SIDES:
		var p := global_position + global_basis * side
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.5, p + Vector3.DOWN * 3.0, Layers.WORLD | Layers.PROPS, excl)
		var hit := space.intersect_ray(q)
		if hit.is_empty() or (hit.normal as Vector3).y < 0.7:
			continue                             # nothing under it, or a wall / steep face
		room.transform = Transform3D(Basis.IDENTITY, (hit.position as Vector3) + Vector3.UP * 1.25)
		if not space.intersect_shape(room, 1).is_empty():
			continue
		return (hit.position as Vector3) + Vector3.UP * 0.15
	return front


func _set_lit(on: bool, animate: bool) -> void:
	lit = on
	lit_changed.emit(on)
	set_meta(&"map_color", MAP_LIT if on else MAP_COLD)       # r33: the map shows which fires can carry you
	_flame.emitting = on
	var cards := _flame.get_node_or_null("Cards")
	if cards:
		cards.visible = on
	_light.set_meta("light_class", "beacon" if on else "fill")
	var target_energy := lit_energy if on else 0.25
	_light.set_meta(&"base", {
		"e": target_energy,
		"r": _pool_range() * POOL_PAST if on else 2.5,      # the glow reaches a little past the sanctuary's edge
		"a": 1.0,
	})
	LightPolicy.apply_fade(_light)
	LightPolicy.apply_shadows(_light)
	LightPolicy.apply_illumination(_light)
	_light.light_color = FIRE_LIGHT if on else _light.light_color
	if on:
		LightGrid.register(self, light_radius)
	else:
		LightGrid.unregister(self)
	if animate:
		var tw := create_tween().set_parallel(true)
		tw.tween_property(self, "_energy", target_energy, 0.8).from(0.25).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tw.tween_property(_coal_mat, "emission_energy_multiplier", COAL_GLOW, 0.8).from(0.0)
	else:
		_energy = target_energy
		_coal_mat.emission_energy_multiplier = COAL_GLOW if on else 0.0
	if _crackle:
		if on:
			_crackle.volume_db = CRACKLE_DB - 30.0 if animate else CRACKLE_DB
			_crackle.play(_loop_start())
			if animate:
				# kindled in front of you (not a fire already burning when the night loads): the fire catches with a
				# whoosh (the staff's fire roar, pitched down, prewarmed) and the crackle swells in over ~0.8 s
				StaffSfx.play("lance_fire", global_position + Vector3.UP * 0.6, -9.0, 0.6, 0.03)
				create_tween().tween_property(_crackle, "volume_db", CRACKLE_DB, 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		else:
			_crackle.stop()


var _kind_src: Variant = &""
var _kind_mult := 1.0
var _far_t := 0.0
var _far := false


## Far: no script call a frame until the next look (an engine timer wakes it; the 35 fires cost a call each a
## frame); its clock takes the game time it slept, so the flame's phase is as if it had run.
func _nap(s: float) -> void:
	set_process(false)
	get_tree().create_timer(s, false).timeout.connect(_wake.bind(s))


func _wake(s: float) -> void:
	_t += s
	_far_t = 0.0
	set_process(true)


func _process(delta: float) -> void:
	_t += delta
	# perf: past its distance fade the light is not drawn, so its flicker is not set (checked twice
	# a second); the class multiplier is looked up only when the class meta changes
	_far_t -= delta
	if _far_t <= 0.0:
		_far_t = TickPhase.next(_far_t, 0.5)     # (30 Nov: "= 0.5" put every fire back on one phase, umbral-donts)
		var cam := get_viewport().get_camera_3d()
		var gone := _light.distance_fade_begin + _light.distance_fade_length + 6.0
		_far = cam != null and _light.distance_fade_enabled and cam.global_position.distance_squared_to(_light.global_position) > gone * gone
		_hiss_tick()
	if _far:
		_nap(_far_t)
		return
	# a lit fire under the sky flickers harder in the wind's gusts and gutters lower in rain (as the night's far cards and
	# the other open fires do: night_registry shimmer, Interiors.Flicker WEATHER)
	var wind := 1.0 + 0.9 * NightReg.gust
	# (W32, 30 Nov: two sines beat into a visible pulse) a slow breath under fast, incommensurate stutters, as a real fire's light moves
	var flicker := 1.0 - 0.08 * NightReg.rain + (sin(_t * 1.7) * 0.035 + sin(_t * 7.3 + 1.1) * 0.04 + sin(_t * 13.7 + 0.4) * 0.025 \
		+ sin(_t * 23.1 + 2.7) * 0.015) * wind if lit else 1.0 + sin(_t * 2.0) * 0.2
	var src: Variant = _light.get_meta(&"light_class")
	if src != _kind_src:
		_kind_src = src
		_kind_mult = LightPolicy.energy_mult(StringName(str(src)))
	_light.light_energy = _energy * _kind_mult * (1.0 + (flicker - 1.0) * NightReg.lamp_flicker) * (NightReg.fire_mul if lit else 1.0)
