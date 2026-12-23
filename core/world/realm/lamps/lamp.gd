class_name Lamp
extends Interactable
## A small light the wanderer kindles: a hanging lamp, a candle niche, a standing lantern, a cresset.
## Unlit until she lights it (the staff gesture, E); then it burns for the rest of the night and the
## save remembers it (State "lamps"). Warm and dim: an emissive flame and, where it matters, one small
## shadowless OmniLight with a short range.
##
## It is NOT gameplay light. It is never registered with LightGrid, so it does not clear the Gloom,
## refill a camp or move the checkpoint: the dark is the clock (docs/PILLARS.md 1), and a fire or a
## brazier is the only thing that answers it. A lamp is comfort and wayfinding, light the wanderer made
## and can see by, earned with a gesture (pillar 2). Lamps others keep ("kept") are pre-lit story
## and have no prompt. A "follower" lights when its leader does (the crown of a wall tower).
##
## Built by lamp_places.gd. Local space: origin at the mount (the ground for post/cresset/free niche, the
## wall plane for a bracket or wall niche, the hook for a hung lamp); +z is out of the wall.

const State := preload("res://core/life/secrets/state.gd")
const Kit := preload("res://core/life/secrets/kit.gd")

const GROUP := &"lamp"                   ## every lamp a wanderer can light (the map and the tally read it)
const WARM := Color(1.0, 0.62, 0.28)
const HEART := Color(1.0, 0.74, 0.34)         ## a flame's pale root
const TIP := Color(0.88, 0.28, 0.07)           ## and its red tip
const PANE := Color(0.62, 0.38, 0.16)         ## lit glass (vertex): kept under bloom
const FIRE_SHADER := preload("res://world/brazier_fire.gdshader")   ## the brazier fire's (W32): every lamp flame draws on it
## A glassed flame's card intensity: the glass's own glow (FLAME_GLOW, the "flame" material) lies over it, and the sum stays under
## the 1.15 glow line (umbral-donts); an open flame (cresset, camp, the ember post's coal) has no glass
const CARD_GLASSED := 0.5
const CARD_OPEN := 0.62
## the flame card's size where the look has no model Flame to size it by (the code-built lanterns)
const CARD_SIZE := {"hang": Vector2(0.15, 0.27), "pane": Vector2(0.15, 0.28), "niche": Vector2(0.12, 0.22), "post": Vector2(0.15, 0.28),
	"cresset": Vector2(0.5, 0.78)}
const FLAME_GLOW := 0.10                 ## well under bloom: glass reads warm, never a solid orange plate
const Kit37 := preload("res://core/world/realm/west_marches_kit.gd")
## In-house models (tools/blender/props_lamps.py): the looks that have one. The pane look is glass only (it lights a lantern
## that is already built), so it keeps its code glass; a hanging lamp on a chain keeps its code chain and lantern.
## (30 Nov: art/models/props/lamp_pane.glb is deliberately NOT listed: it is a whole glazed lantern, iron frame, hat and tray,
## and every "pane" lamp (lamp_places.gd: the road's cold lanterns from lore/road.gd lamp_post, Weirford's lamp_street.glb cages)
## stands inside a cage that is already built: listed here it would hang a second frame in the first. Its Glass and Flame alone
## could replace the code glass only once they are checked against those two cages in a render: fix2_l3_render.md.)
const MODELS := {"hang": "lamp_hang.glb", "niche": "lamp_niche.glb", "post": "lamp_post.glb", "cresset": "lamp_cresset.glb"}
const PLINTH_OFF := Vector3(0, 0.66, -0.14)    ## a free niche is lifted onto its plinth
const ASH := 2                           ## grave ash for the first light of each (a small gift)

static var _meshes: Dictionary = {}
static var _kits: Dictionary = {}
static var _mats: Dictionary = {}

var lamp_id := ""
var look := "post"
var kept := false                        ## pre-lit story: no prompt, nothing saved
var follower := false                    ## lights with its leader
var followers: Array[Lamp] = []
var want_light := true                   ## a real (small) OmniLight when lit
var free_niche := false                  ## a niche standing on its own plinth
var chain := 0.0                         ## a hung lamp's chain (metres) from a ceiling
var lit := false
var power := 1.0                         ## scales the flame's light and its reach (a lantern in a vault: the passage is 8 m high)
var cold_fill := 0.0                     ## > 0: a faint cold light while unkindled, so a dark opening reads as an opening (the March gate's vault)
var cold_range := 9.0

var _body: Node3D
var _glow: Node3D
var _glow_parts: Array[MeshInstance3D] = []
var _flames: Node3D                       ## a camp fire's flame cards and halo (camp look only)
var _card: MeshInstance3D                 ## the flame (flame_card), shown while lit; the model's old Flame cone stays hidden
var _sparks: GPUParticles3D               ## an open flame's embers (cresset, camp)
var _light: OmniLight3D
var _cold: OmniLight3D
var _flame_at := Vector3.ZERO
var _light_at := Vector3.ZERO
var _e := 0.4
var _range := 4.2
var _t := 0.0
var _near := true
var _beside := true             ## within 20 m: the flicker is written every frame
var _poll := 0.0
var _flare := 0.0
var _phase := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # its flame is scaled every rendered frame
	var d := _mesh_for(look, free_niche, chain)
	_flame_at = d.flame
	_light_at = d.light
	var lf := LightPolicy.illum(&"kept_lamp")  # the one brightness table (LightPolicy.ILLUM)
	_e = float(d.e) * lf.x * power
	_range = float(d.range) * lf.y * minf(power, 1.7)
	var kit: Dictionary = d.get("kit", {})
	if kit.is_empty():
		var bm := MeshInstance3D.new()
		bm.mesh = d.body
		bm.material_override = _mat("body")
		bm.visibility_range_end = 110.0
		bm.visibility_range_end_margin = 10.0
		bm.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		_body = bm
		var gm := MeshInstance3D.new()
		gm.mesh = d.glow
		gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gm.visibility_range_end = 260.0
		_glow = gm
		_glow_parts.append(gm)
	else:
		_body = Node3D.new()
		if free_niche and look == "niche":
			_body.position = PLINTH_OFF
		for part: Dictionary in kit.parts:
			if part.plinth and not (free_niche and look == "niche"):
				continue
			var pm := MeshInstance3D.new()
			pm.mesh = part.mesh
			pm.material_override = Kit37.mat(String(part.set))
			pm.visibility_range_end = 110.0
			pm.visibility_range_end_margin = 10.0
			pm.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			_body.add_child(pm)
		_glow = Node3D.new()
		for gk: String in ["glass", "flame"]:
			if kit.get(gk) == null:
				continue
			var gp := MeshInstance3D.new()
			gp.mesh = kit[gk]
			gp.position = -(kit.flame_pt as Vector3)           # the models hold the flame at FlamePoint; Glow pivots there
			gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gp.visibility_range_end = 260.0
			gp.set_meta(&"gk", gk)
			_glow.add_child(gp)
			_glow_parts.append(gp)
	_body.name = "Body"
	add_child(_body)
	_glow.name = "Glow"
	_glow.position = _flame_at
	add_child(_glow)
	if look == "camp":
		_camp_fire()
	elif look != "window" and look != "shutter":
		var fm: Mesh = kit.get("flame")
		var a := fm.get_aabb() if fm != null else AABB()
		var sz: Vector2 = Vector2(maxf(a.size.x, a.size.z) * 2.2, a.size.y * 1.45) if fm != null else CARD_SIZE.get(look, Vector2(0.14, 0.25))
		if look == "cresset":
			# an open bowl's fire as the brazier's: two cards of ragged tongues, their own seeds (three on one card read as three
			# cones, a one-tongue inner card as a flat bright block: the first two after-stills); the cores sum to 0.6
			_card = flame_card(sz * Vector2(1.0, 1.25), 5.0, 0.36)
			var back := flame_card(sz * Vector2(0.85, 1.05), 4.0, 0.24)      # (a second card, its own seed: the tongues uneven, as the brazier's)
			back.position = Vector3(0.03, 0.0, -0.02)
			_card.add_child(back)
		else:
			_card = flame_card(sz, 1.0, CARD_GLASSED)
		_glow.add_child(_card)
		if look == "cresset":
			_sparks = DressedProps.embers(0.1, 8, 0.6)
			_sparks.position = Vector3(0.0, 0.06, 0.0)
			_glow.add_child(_sparks)
	_phase = randf() * TAU
	var sense := get_node_or_null("InteractSense") as Node3D
	if sense:
		sense.position = _flame_at
	if not kept and not follower:
		add_to_group(Groups.INTERACTABLE)
		add_to_group(GROUP)
	var saved := (not kept) and (not follower) and lamp_id != "" and State.has("lamps", lamp_id)
	_set_lit(kept or saved, false)
	if saved:
		for f in followers:
			f.light_from_leader(false)


## A travellers' fire's flame: the brazier fire's cards at a camp's size (four tongues and a hot inner one; 1 Dec, they were two
## crossed candle cards), its embers and its halo, over the coals; shown while it burns.
func _camp_fire() -> void:
	_flames = Node3D.new()
	_flames.name = "Flames"
	_flames.position = _flame_at
	add_child(_flames)
	_flames.add_child(flame_card(Vector2(0.6, 0.74), 4.0, 0.4))
	_flames.add_child(flame_card(Vector2(0.3, 0.4), 1.0, 0.34))       # (the two cores summed: 0.74 red, under the 1.15 line)
	_sparks = DressedProps.embers(0.18, 8, 0.8)
	_sparks.position = Vector3(0.0, 0.05, 0.0)
	_flames.add_child(_sparks)
	var hm := MeshInstance3D.new()
	var hq := QuadMesh.new()
	hq.size = Vector2(3.6, 3.6)
	hm.mesh = hq
	hm.material_override = OssKit.mat("halo")
	hm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hm.position = Vector3(0.0, 0.45, 0.0)
	hm.visibility_range_end = 260.0
	_flames.add_child(hm)


## A flame on the brazier fire's shader (W32, world/brazier_fire.gdshader): one camera-facing card of `tongues` ragged tongues with a
## gold core and red tips, licking on its own noise; its base at the node's origin, `size` in metres. Its own seed (no two lamps
## flicker in step). Shared with the ember post (ember_post.gd).
static func flame_card(size: Vector2, tongues := 1.0, intensity := CARD_GLASSED) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size
	q.center_offset = Vector3(0.0, size.y * 0.44, 0.0)       # (the shader's tongues rise from 6 % up the card: the root on the wick)
	var sm := ShaderMaterial.new()
	sm.shader = FIRE_SHADER
	sm.set_shader_parameter("tongues", tongues)
	sm.set_shader_parameter("intensity", intensity)
	sm.set_shader_parameter("seed", randf() * 10.0)
	sm.set_shader_parameter("speed", 1.25)
	q.material = sm
	var mi := MeshInstance3D.new()
	mi.name = "FlameCard"
	mi.mesh = q
	mi.extra_cull_margin = size.x                         # (the shader turns the card to the camera)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 260.0
	return mi


func interact_reach() -> float:
	return 2.7


func can_interact() -> bool:
	return not lit and not kept and not follower


func interact_text() -> String:
	if lit:
		return ""
	var what: String = {"hang": "lamp", "niche": "candle", "post": "lantern", "pane": "lantern", "cresset": "cresset"}.get(look, "lamp")
	return "[%s]  Light the %s" % [Interactable.prompt_key(), what]


func interact_feel() -> StringName:
	return &"cast"


func interact(_by: Node) -> void:
	if lit or kept or follower:
		return
	_set_lit(true, true)
	var first := lamp_id != "" and State.mark("lamps", lamp_id)
	for f in followers:
		f.light_from_leader(true)
	Kit.fx_sparks(global_transform * _flame_at, Color(1.5, 0.8, 0.35))
	Kit.play("chime", global_position, -9.0, 1.3)
	if first:
		Travel.give("grave_ash", ASH, false, false)
	var t := tally(get_tree())
	Events.toast.emit("A flame takes.  Lamps lit: %d of %d." % [t.x, t.y])


## Attach a follower (a tower's crown); it burns at once when this lamp already does.
func add_follower(f: Lamp) -> void:
	followers.append(f)
	if lit:
		f.light_from_leader(false)


## Put the flame out again (the shots' before frames, the tests); the save is untouched.
func douse() -> void:
	_set_lit(false, false)
	for f in followers:
		f.douse()


## A leader lit: this follower burns too (its own light and flame, no prompt).
func light_from_leader(animate: bool) -> void:
	_set_lit(true, animate)


func _set_lit(on: bool, animate: bool) -> void:
	lit = on
	set_process(on)                          # an unlit lamp has nothing to do a frame
	if _glow == null:
		return
	if _flames != null:
		_flames.visible = on
	if _card != null:
		_card.visible = on
	if _sparks != null:
		_sparks.emitting = on
	for gp in _glow_parts:
		if gp.get_meta(&"gk", "") == "flame":
			gp.visible = on and _card == null
		gp.material_override = _mat(("pane" if look == "pane" else "flame") if on else "cold")
	if on:
		_flare = 1.0 if animate else 0.0
		if want_light and _light == null:
			_light = OmniLight3D.new()
			_light.name = "LampLight"
			_light.position = _light_at
			_light.light_color = WARM
			_light.light_energy = _e
			_light.omni_range = _range
			_light.omni_attenuation = 1.6
			_light.shadow_enabled = false
			_light.light_specular = 0.3
			_light.set_meta(&"light_class", &"lamp")
			_light.set_meta(&"base", {"e": _e, "r": _range, "a": 1.6})
			LightPolicy.apply_fade(_light)
			add_child(_light)
	elif _light:
		_light.queue_free()
		_light = null
	if on and _cold != null:
		_cold.queue_free()
		_cold = null
	elif not on and cold_fill > 0.0 and _cold == null:
		_cold = OmniLight3D.new()
		_cold.name = "ColdFill"
		_cold.position = _light_at
		_cold.light_color = Color(0.55, 0.68, 1.0)
		_cold.light_energy = cold_fill
		_cold.omni_range = cold_range
		_cold.omni_attenuation = 1.3
		_cold.shadow_enabled = false
		_cold.light_specular = 0.0
		_cold.set_meta(&"light_class", &"lamp")
		_cold.set_meta(&"base", {"e": cold_fill, "r": cold_range, "a": 1.3})
		LightPolicy.apply_fade(_cold)
		add_child(_cold)
	_glow.scale = Vector3.ONE


func _process(delta: float) -> void:
	if not lit:
		return
	_poll -= delta
	if _poll <= 0.0:
		_poll = 0.4 + randf() * 0.2
		var pl := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
		var d2 := pl.global_position.distance_squared_to(global_position) if pl != null else 0.0
		_near = d2 < 3600.0
		_beside = d2 < 400.0
		if _light:
			_light.visible = _near
	if not _near:
		# far: asleep till its next look, an engine timer wakes it (the doubled Realm's 132 lamps were a
		# script call each a frame, nearly all of them far or unlit)
		set_process(false)
		get_tree().create_timer(maxf(_poll, 0.05), false).timeout.connect(_wake)
		return
	_t += delta
	_flare = maxf(_flare - delta * 1.8, 0.0)
	# past 20 m the flicker (3 % of the light) is written on every fourth frame, each lamp on its own: a town's lamps wrote a
	# light and a flame each on every one
	if not _beside and _flare <= 0.0 and (Engine.get_process_frames() + get_instance_id()) % 4 != 0:
		return
	var k := 1.0 + 0.025 * sin(_t * 7.1 + _phase) + 0.018 * sin(_t * 17.0 + _phase * 2.0)
	_glow.scale = Vector3(1.0, 0.94 + 0.06 * k, 1.0) * (1.0 + _flare * 0.16)
	if _light:
		_light.light_energy = _e * k * (1.0 + _flare * 0.4)


func _wake() -> void:
	if lit:
		_poll = 0.0
		set_process(true)


## (lit, total) of the lamps the wanderer can kindle.
static func tally(tree: SceneTree) -> Vector2i:
	var on := 0
	var all := 0
	for n in tree.get_nodes_in_group(GROUP):
		all += 1
		var l := n as Lamp
		if l != null and l.lit:
			on += 1
	return Vector2i(on, all)


# --- looks -----------------------------------------------------------------------------------

static func _mat(key: String) -> Material:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	match key:
		"body":
			# the vertex colours say wood, iron or stone; a triplanar grain (and its relief) keeps any of them from
			# reading as a flat painted block
			m.vertex_color_use_as_albedo = true
			m.roughness = 0.8
			m.albedo_texture = _grain(false)
			m.normal_enabled = true
			m.normal_texture = _grain(true)
			m.normal_scale = 0.9
			m.uv1_triplanar = true
			m.uv1_scale = Vector3.ONE * 3.2
			m.rim_enabled = true
			m.rim = 0.15
			m.rim_tint = 0.5
		"pane":
			# lit glass: soft emission, not additive — ADD + AgX turned every lamp into an orange plate
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.vertex_color_use_as_albedo = true
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
			m.albedo_color = Color(0.78, 0.44, 0.18, 0.36)
			m.emission_enabled = true
			m.emission = Color(0.95, 0.46, 0.16)
			m.emission_energy_multiplier = FLAME_GLOW
		"flame":
			# unshaded heart: pale core, soft tip — stays under the bloom threshold
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.vertex_color_use_as_albedo = true
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
			m.albedo_color = Color(0.86, 0.52, 0.22, 0.58)
			m.emission_enabled = true
			m.emission = Color(0.95, 0.44, 0.14)
			m.emission_energy_multiplier = FLAME_GLOW
		_:
			# cold: dark glass with a pale pinprick of ember inside; under the glow threshold, no light
			m.albedo_color = Color(0.08, 0.09, 0.11)
			m.roughness = 0.25
			m.emission_enabled = true
			m.emission = Color(0.5, 0.64, 0.95)
			m.emission_energy_multiplier = 0.14
	_mats[key] = m
	return m


static var _grain_tex: Array[Texture2D] = [null, null]


## A seamless fine noise: grey 0.55..1 as albedo, or its bump as a normal map. (Made once; Realm.release_caches leaves
## _grain_tex alone: clearing the two-slot array there would break the index below. Two 128 px textures.)
static func _grain(normal: bool) -> Texture2D:
	var i := 1 if normal else 0
	if _grain_tex[i] != null:
		return _grain_tex[i]
	var n := FastNoiseLite.new()
	n.seed = 31
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.05
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = 4
	var c := FastNoiseLite.new()
	c.seed = 5
	c.noise_type = FastNoiseLite.TYPE_CELLULAR
	c.frequency = 0.07
	c.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_DIV
	var a := n.get_seamless_image(128, 128, false, false, 0.1, true)
	var b := c.get_seamless_image(128, 128, false, false, 0.1, true)
	var img := Image.create(128, 128, false, Image.FORMAT_L8)
	for y in 128:
		for x in 128:
			var v := a.get_pixel(x, y).r * 0.65 + b.get_pixel(x, y).r * 0.35
			img.set_pixel(x, y, Color(v, v, v))
	if normal:
		img.bump_map_to_normal_map(2.5)
		_grain_tex[1] = ImageTexture.create_from_image(img)
	else:
		for y in 128:
			for x in 128:
				var g := 0.55 + 0.45 * img.get_pixel(x, y).r
				img.set_pixel(x, y, Color(g, g, g))
		_grain_tex[0] = ImageTexture.create_from_image(img)
	return _grain_tex[i]


static func _mesh_for(kind: String, free: bool, chain_len: float) -> Dictionary:
	var key := "%s|%s|%.1f" % [kind, free, chain_len]
	if _meshes.has(key):
		return _meshes[key]
	var iron := Color(0.2, 0.2, 0.21)           # lifted: a dark post took the whole night grade as black
	var wood := Color(0.34, 0.25, 0.17)
	var stone := Color(0.26, 0.255, 0.25)
	var body := LampBuilder.new()
	var glow := LampBuilder.new()
	var d := {"e": 0.9, "range": 5.5, "flame": Vector3.ZERO, "light": Vector3.ZERO}
	match kind:
		"hang":
			var ring := Vector3.ZERO
			if chain_len > 0.05:
				var n := maxi(3, int(chain_len / 0.12))
				for i in n:
					body.box(Vector3(0, -(float(i) + 0.5) * chain_len / float(n), 0), Vector3(0.03, chain_len / float(n) * 0.8, 0.03), Basis(Vector3.UP, 0.8 * float(i)), iron)
				body.box(Vector3.ZERO, Vector3(0.12, 0.04, 0.12), Basis.IDENTITY, iron)
				ring = Vector3(0, -chain_len, 0)
			else:
				body.box(Vector3(0, 0.0, 0.02), Vector3(0.14, 0.34, 0.04), Basis.IDENTITY, iron)
				body.box(Vector3(0, 0.1, 0.34), Vector3(0.045, 0.045, 0.66), Basis.IDENTITY, iron)
				body.bar(Vector3(0, -0.12, 0.03), Vector3(0, 0.08, 0.5), 0.035, iron)
				body.box(Vector3(0, 0.04, 0.64), Vector3(0.03, 0.14, 0.03), Basis.IDENTITY, iron)
				ring = Vector3(0, -0.04, 0.64)
			d.flame = _lantern(body, glow, ring, iron)
			d.light = d.flame
		"post":
			var o45 := Basis(Vector3.UP, PI * 0.25)
			body.box(Vector3(0, 0.05, 0), Vector3(0.42, 0.1, 0.42), Basis.IDENTITY, stone * 0.9)       # a stepped plinth
			body.box(Vector3(0, 0.17, 0), Vector3(0.32, 0.14, 0.32), Basis.IDENTITY, stone)
			body.box(Vector3(0, 0.25, 0), Vector3(0.36, 0.03, 0.36), Basis.IDENTITY, stone * 1.1)
			body.box(Vector3(0, 1.1, 0), Vector3(0.1, 1.7, 0.1), Basis.IDENTITY, wood)                  # an octagonal post
			body.box(Vector3(0, 1.1, 0), Vector3(0.1, 1.7, 0.1), o45, wood * 0.92)
			for by: float in [0.5, 1.2, 1.78]:
				body.box(Vector3(0, by, 0), Vector3(0.135, 0.04, 0.135), Basis.IDENTITY, iron)
				body.box(Vector3(0, by, 0), Vector3(0.135, 0.04, 0.135), o45, iron)
			body.box(Vector3(0, 1.86, 0), Vector3(0.26, 0.04, 0.26), Basis.IDENTITY, iron)
			body.box(Vector3(0, 1.9, 0), Vector3(0.18, 0.04, 0.18), o45, iron)
			for sg: float in [-1.0, 1.0]:                                                               # a scrolled bracket each way
				body.bar(Vector3(sg * 0.04, 1.62, 0.0), Vector3(sg * 0.2, 1.84, 0.0), 0.022, iron)
			d.flame = _lantern(body, glow, Vector3(0, 2.34, 0), iron)
			d.light = d.flame + Vector3(0, 0.05, 0)
			d.e = 1.0
			d.range = 6.0
		"pane":
			# only the glass and what burns in it (the cold lantern already stands there): a faceted belly of
			# amber glass (each face a different brightness, a pale reflection down one) over a candle and its flame
			glow.glass(Vector3(0, -0.15, 0), [Vector2(0.0, 0.0), Vector2(0.07, 0.0), Vector2(0.1, 0.05), Vector2(0.105, 0.15), Vector2(0.09, 0.25), Vector2(0.05, 0.29), Vector2(0.0, 0.3)],
				6, PANE * Color(0.42, 0.34, 0.26), PANE * Color(0.2, 0.14, 0.1), PackedFloat32Array([1.0, 0.7, 1.6, 0.6, 1.0, 0.8]))
			glow.lathe(Vector3(0, -0.14, 0), [Vector2(0.0, 0.0), Vector2(0.024, 0.0), Vector2(0.022, 0.07), Vector2(0.0, 0.07)], 7, Color(0.7, 0.6, 0.44))
			glow.lathe(Vector3(0, -0.065, 0), [Vector2(0.0, 0.0), Vector2(0.04, 0.04), Vector2(0.034, 0.1), Vector2(0.016, 0.17), Vector2(0.0, 0.23)], 6, HEART, TIP, 0.02)
			d.e = 1.0
			d.range = 6.0
		"camp":
			# a travellers' fire: a ring of stones, two crossed logs, a low wide flame
			for i in 9:
				var a := TAU * float(i) / 9.0
				body.box(Vector3(cos(a) * 0.62, 0.09, sin(a) * 0.62), Vector3(0.34, 0.2, 0.22), Basis(Vector3.UP, -a - PI * 0.5), stone)
			body.bar(Vector3(-0.4, 0.1, 0.12), Vector3(0.4, 0.16, -0.16), 0.11, wood)
			body.bar(Vector3(-0.3, 0.1, -0.3), Vector3(0.28, 0.15, 0.3), 0.1, wood * 0.9)
			body.lathe(Vector3(0, 0.02, 0), [Vector2(0.0, 0.0), Vector2(0.4, 0.0)], 8, Color(0.04, 0.03, 0.03))
			# the bed of coals; the flame itself is two flame cards over it (_camp_fire: an 0.8 m lathed cone read as an orange
			# traffic cone; map audit, 18 Nov)
			glow.lathe(Vector3.ZERO, [Vector2(0.0, 0.0), Vector2(0.3, 0.02), Vector2(0.24, 0.07), Vector2(0.0, 0.11)], 7, HEART, TIP, 0.08)
			d.flame = Vector3(0, 0.14, 0)
			d.light = Vector3(0, 0.8, 0)
			d.e = 1.7
			d.range = 8.5
		"shutter":
			# a hooded lantern on the ground, one slit of the shutter open on the front
			body.box(Vector3(0, 0.02, 0), Vector3(0.26, 0.04, 0.26), Basis.IDENTITY, iron)
			body.box(Vector3(0, 0.34, 0), Vector3(0.26, 0.04, 0.26), Basis.IDENTITY, iron)
			body.box(Vector3(0, 0.39, 0), Vector3(0.14, 0.06, 0.14), Basis.IDENTITY, iron)
			for sx: float in [-1.0, 1.0]:
				body.box(Vector3(sx * 0.115, 0.18, 0), Vector3(0.03, 0.3, 0.24), Basis.IDENTITY, iron)
			body.box(Vector3(0, 0.18, -0.115), Vector3(0.24, 0.3, 0.03), Basis.IDENTITY, iron)
			for sx: float in [-1.0, 1.0]:
				body.box(Vector3(sx * 0.07, 0.18, 0.125), Vector3(0.09, 0.3, 0.02), Basis.IDENTITY, iron)
			glow.box(Vector3.ZERO, Vector3(0.05, 0.24, 0.02), Basis.IDENTITY, Color(1.0, 0.82, 0.5))
			d.flame = Vector3(0, 0.18, 0.12)
			d.light = Vector3(0, 0.3, 0.4)
			d.e = 0.5
			d.range = 4.4
		"window":
			# a small window in a ruined wall: frame, mullion, a lit pane
			body.box(Vector3(0, -0.4, 0.07), Vector3(0.8, 0.08, 0.2), Basis.IDENTITY, stone)
			body.box(Vector3(0, 0.44, 0.05), Vector3(0.8, 0.1, 0.14), Basis.IDENTITY, stone)
			for sx: float in [-1.0, 1.0]:
				body.box(Vector3(sx * 0.36, 0.0, 0.05), Vector3(0.08, 0.84, 0.12), Basis.IDENTITY, wood)
			body.box(Vector3(0, 0.0, 0.05), Vector3(0.04, 0.8, 0.06), Basis.IDENTITY, wood)
			body.box(Vector3(0, 0.05, 0.05), Vector3(0.64, 0.04, 0.06), Basis.IDENTITY, wood)
			glow.box(Vector3.ZERO, Vector3(0.62, 0.78, 0.02), Basis.IDENTITY, Color(0.95, 0.66, 0.34))
			d.flame = Vector3(0, 0.0, 0.025)
			d.light = Vector3(0, -0.2, 1.4)
			d.e = 0.8
			d.range = 6.5
		"niche":
			var o := Vector3.ZERO
			if free:
				body.box(Vector3(0, 0.3, 0), Vector3(0.74, 0.6, 0.5), Basis.IDENTITY, stone)
				body.box(Vector3(0, 0.62, 0), Vector3(0.82, 0.07, 0.58), Basis.IDENTITY, stone * 1.1)
				o = Vector3(0, 0.66, -0.14)
			body.box(o + Vector3(-0.26, 0.38, 0.11), Vector3(0.12, 0.76, 0.22), Basis.IDENTITY, stone)
			body.box(o + Vector3(0.26, 0.38, 0.11), Vector3(0.12, 0.76, 0.22), Basis.IDENTITY, stone)
			body.box(o + Vector3(0, 0.78, 0.11), Vector3(0.66, 0.14, 0.24), Basis.IDENTITY, stone * 1.08)
			body.box(o + Vector3(0, 0.03, 0.12), Vector3(0.62, 0.07, 0.26), Basis.IDENTITY, stone * 1.08)
			body.box(o + Vector3(0, 0.4, 0.03), Vector3(0.42, 0.66, 0.06), Basis.IDENTITY, Color(0.07, 0.065, 0.06))
			body.box(o + Vector3(0, 0.12, 0.12), Vector3(0.06, 0.12, 0.06), Basis.IDENTITY, Color(0.78, 0.74, 0.6))
			body.box(o + Vector3(0, 0.07, 0.12), Vector3(0.14, 0.02, 0.14), Basis.IDENTITY, Color(0.7, 0.66, 0.54))
			glow.lathe(Vector3.ZERO, [Vector2(0.0, 0.0), Vector2(0.04, 0.05), Vector2(0.032, 0.13), Vector2(0.0, 0.23)], 6, HEART, TIP, 0.02)
			d.flame = o + Vector3(0, 0.2, 0.12)
			d.light = d.flame + Vector3(0, 0.1, 0.25)
			d.e = 0.55
			d.range = 3.6
		_:
			# cresset: an iron bowl on a tripod; the biggest flame of the four
			for i in 3:
				var a := TAU * float(i) / 3.0
				body.bar(Vector3(cos(a) * 0.3, 0.0, sin(a) * 0.3), Vector3(cos(a) * 0.1, 0.92, sin(a) * 0.1), 0.05, iron)
			body.lathe(Vector3(0, 0.86, 0), [Vector2(0.1, 0.0), Vector2(0.26, 0.12), Vector2(0.3, 0.26)], 8, iron)
			body.lathe(Vector3(0, 0.98, 0), [Vector2(0.0, 0.0), Vector2(0.24, 0.0)], 8, Color(0.05, 0.04, 0.04))
			glow.lathe(Vector3.ZERO, [Vector2(0.0, 0.0), Vector2(0.15, 0.1), Vector2(0.13, 0.26), Vector2(0.06, 0.4), Vector2(0.0, 0.54)], 7, HEART, TIP, 0.05)
			d.flame = Vector3(0, 1.02, 0)
			d.light = Vector3(0, 1.45, 0)
			d.e = 1.5
			d.range = 8.0
	var model: String = MODELS.get(kind, "")
	if model != "" and not (kind == "hang" and chain_len > 0.05):
		d.kit = _kit(model)
	if d.has("kit") and not (d.kit as Dictionary).is_empty():
		d.body = null
		d.glow = null
	else:
		d.erase("kit")
		d.body = body.commit()
		d.glow = glow.commit()
	_meshes[key] = d
	return d


## The shared meshes of one model: its textured parts (`<part>__<set>`), the Glass and Flame meshes the game dresses with its own
## emissive materials, and FlamePoint. Built once per file, shared by every lamp of the look; {} when the file is missing.
static func _kit(file: String) -> Dictionary:
	if _kits.has(file):
		return _kits[file]
	var out := {}
	var ps := load("res://art/models/props/" + file) as PackedScene
	if ps != null:
		var root := ps.instantiate()
		var parts: Array[Dictionary] = []
		for n in root.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			var nm := String(mi.name)
			if nm == "Glass":
				out["glass"] = mi.mesh
			elif nm == "Flame":
				out["flame"] = mi.mesh
			elif nm.contains("__"):
				parts.append({"mesh": mi.mesh, "set": nm.get_slice("__", 1).get_slice(".", 0).get_slice("_", 0), "plinth": nm.begins_with("Plinth")})
		var fpn := root.get_node_or_null("FlamePoint") as Node3D
		out["flame_pt"] = fpn.position if fpn != null else Vector3.ZERO
		out["parts"] = parts
		root.free()
	_kits[file] = out
	return out


## An iron lantern whose ring is at `ring`; its glass goes to the glow mesh (centred on the flame).
## Returns the flame point.
static func _lantern(body: LampBuilder, glow: LampBuilder, ring: Vector3, iron: Color) -> Vector3:
	body.box(ring, Vector3(0.06, 0.07, 0.025), Basis.IDENTITY, iron)
	body.box(ring + Vector3(0, -0.03, 0), Vector3(0.025, 0.07, 0.06), Basis.IDENTITY, iron)           # the ring, seen from either side
	body.box(ring + Vector3(0, -0.08, 0), Vector3(0.24, 0.05, 0.24), Basis(Vector3.UP, 0.78), iron)    # hat: stepped, a pyramid
	body.box(ring + Vector3(0, -0.12, 0), Vector3(0.18, 0.04, 0.18), Basis.IDENTITY, iron)
	body.box(ring + Vector3(0, -0.15, 0), Vector3(0.12, 0.04, 0.12), Basis(Vector3.UP, 0.78), iron)
	body.box(ring + Vector3(0, -0.44, 0), Vector3(0.24, 0.04, 0.24), Basis.IDENTITY, iron)           # foot
	body.box(ring + Vector3(0, -0.47, 0), Vector3(0.14, 0.04, 0.14), Basis(Vector3.UP, 0.78), iron)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			body.box(ring + Vector3(sx * 0.1, -0.28, sz * 0.1), Vector3(0.03, 0.3, 0.03), Basis.IDENTITY, iron)
	for sg: float in [-1.0, 1.0]:                                                                   # a cross-bar on each face
		body.box(ring + Vector3(sg * 0.1, -0.28, 0), Vector3(0.022, 0.02, 0.2), Basis.IDENTITY, iron)
		body.box(ring + Vector3(0, -0.28, sg * 0.1), Vector3(0.2, 0.02, 0.022), Basis.IDENTITY, iron)
	# the glass: a six-sided belly, wider in the middle, warm at the heart and deeper toward the rim
	glow.lathe(Vector3(0, -0.14, 0), [Vector2(0.0, 0.0), Vector2(0.07, 0.0), Vector2(0.092, 0.1), Vector2(0.092, 0.17), Vector2(0.065, 0.26), Vector2(0.0, 0.265)], 6, PANE, PANE * Color(1.0, 0.8, 0.7))
	return ring + Vector3(0, -0.28, 0)


class LampBuilder extends RefCounted:
	var st := SurfaceTool.new()
	var n_tris := 0

	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	func _tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color, ca := Color.TRANSPARENT, cb := Color.TRANSPARENT, cc := Color.TRANSPARENT) -> void:
		n_tris += 1
		var pts: Array[Vector3] = [a, c, b]
		var cols: Array[Color] = []
		if ca.a == 0.0:
			cols.assign([col, col, col])
		else:
			cols.assign([ca, cc, cb])
		for i in 3:
			st.set_color(cols[i])
			st.set_normal(n)
			st.add_vertex(pts[i])

	func box(c: Vector3, s: Vector3, b: Basis, col: Color) -> void:
		var h := s * 0.5
		for ax in 3:
			for sg: float in [-1.0, 1.0]:
				var n := Vector3.ZERO
				n[ax] = sg
				var u := Vector3.ZERO
				u[(ax + 1) % 3] = 1.0
				var v := n.cross(u)
				var hu := h[(ax + 1) % 3]
				var hv := h[(ax + 2) % 3]
				var base := n * h[ax]
				var nn := (b * n).normalized()
				var p0 := c + b * (base - u * hu - v * hv)
				var p1 := c + b * (base + u * hu - v * hv)
				var p2 := c + b * (base + u * hu + v * hv)
				var p3 := c + b * (base - u * hu + v * hv)
				_tri(p0, p1, p2, nn, col)
				_tri(p0, p2, p3, nn, col)

	## A square bar from `a` to `b`.
	func bar(a: Vector3, b: Vector3, thick: float, col: Color) -> void:
		var y := (b - a).normalized()
		var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
		var z := x.cross(y)
		box((a + b) * 0.5, Vector3(thick, a.distance_to(b), thick), Basis(x, y, z), col)

	## A lathe round +y from `at`: profile is [Vector2(radius, height)] bottom to top. With `col_top` the colour
	## fades from `col` at the bottom to `col_top` at the top; `lean` bends the upper rings sideways (a flame).
	func lathe(at: Vector3, profile: Array, sides: int, col := Color.WHITE, col_top := Color.TRANSPARENT, lean := 0.0) -> void:
		var h_top := maxf((profile[profile.size() - 1] as Vector2).y, 0.001)
		for i in profile.size() - 1:
			var p0: Vector2 = profile[i]
			var p1: Vector2 = profile[i + 1]
			var f0 := p0.y / h_top
			var f1 := p1.y / h_top
			var c0 := col.lerp(col_top, f0) if col_top.a > 0.0 else col
			var c1 := col.lerp(col_top, f1) if col_top.a > 0.0 else col
			var o0 := Vector3(lean * f0 * f0, 0, 0)
			var o1 := Vector3(lean * f1 * f1, 0, 0)
			for k in sides:
				var a0 := TAU * float(k) / float(sides)
				var a1 := TAU * float(k + 1) / float(sides)
				var b0 := at + o0 + Vector3(cos(a0) * p0.x, p0.y, sin(a0) * p0.x)
				var b1 := at + o0 + Vector3(cos(a1) * p0.x, p0.y, sin(a1) * p0.x)
				var t0 := at + o1 + Vector3(cos(a0) * p1.x, p1.y, sin(a0) * p1.x)
				var t1 := at + o1 + Vector3(cos(a1) * p1.x, p1.y, sin(a1) * p1.x)
				var am := (a0 + a1) * 0.5
				var n := Vector3(cos(am), 0.3, sin(am)).normalized()
				if col_top.a > 0.0:
					_tri(b0, b1, t1, n, col, c0, c0, c1)
					_tri(b0, t1, t0, n, col, c0, c1, c1)
				else:
					_tri(b0, b1, t1, n, col)
					_tri(b0, t1, t0, n, col)

	## A lathe of glass: like lathe() but each of the `sides` faces is scaled in brightness by facets[k] and the
	## colour fades `col` -> `col_top` up the profile; the alpha channel is left at 1 (the material adds it).
	func glass(at: Vector3, profile: Array, sides: int, col: Color, col_top: Color, facets: PackedFloat32Array) -> void:
		var h_top := maxf((profile[profile.size() - 1] as Vector2).y, 0.001)
		for i in profile.size() - 1:
			var p0: Vector2 = profile[i]
			var p1: Vector2 = profile[i + 1]
			var c0 := col.lerp(col_top, p0.y / h_top)
			var c1 := col.lerp(col_top, p1.y / h_top)
			for k in sides:
				var a0 := TAU * float(k) / float(sides)
				var a1 := TAU * float(k + 1) / float(sides)
				var f := facets[k % facets.size()]
				var b0 := at + Vector3(cos(a0) * p0.x, p0.y, sin(a0) * p0.x)
				var b1 := at + Vector3(cos(a1) * p0.x, p0.y, sin(a1) * p0.x)
				var t0 := at + Vector3(cos(a0) * p1.x, p1.y, sin(a0) * p1.x)
				var t1 := at + Vector3(cos(a1) * p1.x, p1.y, sin(a1) * p1.x)
				var am := (a0 + a1) * 0.5
				var n := Vector3(cos(am), 0.3, sin(am)).normalized()
				var d0 := Color(c0.r * f, c0.g * f, c0.b * f, 1.0)
				var d1 := Color(c1.r * f, c1.g * f, c1.b * f, 1.0)
				_tri(b0, b1, t1, n, d0, d0, d0, d1)
				_tri(b0, t1, t0, n, d0, d0, d1, d1)

	func commit() -> ArrayMesh:
		return st.commit() if n_tris > 0 else null
