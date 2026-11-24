extends Node
## THE WEATHER'S RENDERER (Luke, 24 Nov: "triple A", "extreme visuals"). Draws every intense weather kind with SHARED systems, driven by the
## eased weights in WxState (the director's), never a pile of per-kind scenes:
##   FOUR PARTICLE POOLS   streak (rain, sleet, sheets), flake (snow, ash, dust, leaves, mist, wraiths, locusts), glow (embers, wisps, void and
##                         aurora motes: additive), chunk (hail, ember hail, rock). Each follows the camera and takes the PROFILE of the
##                         strongest kind that wants it (PROFILES below: colour, size, speed, gravity, turbulence, how hard the wind steers it);
##                         a profile change fades the pool out, swaps, fades it in: no pop. The pools are built once (sized by LightingQuality)
##                         and only an amount_ratio moves.
##   ONE SKY               weather_sky.gdshader on a sphere in the sky layer: cloud deck, fire sky, aurora, blood sky, void veins, the storm wall
##                         on the horizon toward the body that is coming, lightning's light. Blended from every kind present.
##   ONE KEY LIGHT         a shadowless directional light in the weather's colour (fire sky's glow comes from below, a storm's pale from above).
##   ONE LENS              a full-screen overlay (weather_post.gdshader, no screen copy): rain drops on the glass, frost at the edges, a veil
##                         of the weather's colour and a vignette, tiered by LightingQuality.
##   THE FUNNEL            the tornado's nested layers, in the sky layer, scaled about the camera.
## Everything eases per frame (exponential, 0.8 to 1.5 s); toggling a pool, the sky or the lens happens only when it has faded to nothing.
## Cost: nothing when clear (every pool stopped, the sky and lens hidden). Load by path; weather.gd builds it.

const WxState := preload("res://core/weather/wx_state.gd")
const Kinds := preload("res://core/weather/weather_kinds.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const SKY_SH := preload("res://core/weather/weather_sky.gdshader")
const POST_SH := preload("res://core/weather/weather_post.gdshader")
const FUNNEL_SH := preload("res://core/weather/weather_funnel.gdshader")
const RL := preload("res://core/world/realm/realm_land.gd")

const SKY_R := 60.0
const PROFILES := {
	# streak pool: a thin quad, fixed about the vertical (the wind slants the fall, not the quad)
	"rain": {"pool": "streak", "col": Color(0.55, 0.66, 0.85, 0.18), "size": Vector2(0.9, 1.3), "vel": Vector2(11.0, 14.0), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -3, 0), "turb": 0.0, "windk": 0.25, "life": 1.3, "yoff": 10.0, "fwd": 7.0, "box": Vector3(17, 0.5, 17), "spread": 3.0},
	"downpour": {"pool": "streak", "col": Color(0.62, 0.74, 0.96, 0.27), "size": Vector2(1.3, 2.0), "vel": Vector2(15.0, 19.0), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -6, 0), "turb": 0.0, "windk": 0.4, "life": 1.1, "yoff": 11.0, "fwd": 7.0, "box": Vector3(20, 0.5, 20), "spread": 3.0},
	"sleet": {"pool": "streak", "col": Color(0.82, 0.9, 1.0, 0.32), "size": Vector2(0.6, 1.0), "vel": Vector2(8.0, 10.5), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -2, 0), "turb": 0.6, "windk": 0.5, "life": 1.6, "yoff": 10.0, "fwd": 6.0, "box": Vector3(17, 0.5, 17), "spread": 5.0},
	# flake pool: soft round billboards
	"snow": {"pool": "flake", "col": Color(0.95, 0.97, 1.0, 0.85), "size": Vector2(0.7, 1.4), "vel": Vector2(1.2, 2.4), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -0.2, 0), "turb": 1.6, "windk": 1.4, "life": 6.0, "yoff": 7.0, "fwd": 3.0, "box": Vector3(16, 4, 16), "spread": 20.0},
	"ash": {"pool": "flake", "col": Color(0.42, 0.4, 0.4, 0.75), "size": Vector2(0.6, 1.3), "vel": Vector2(0.8, 1.8), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -0.15, 0), "turb": 1.1, "windk": 1.0, "life": 6.5, "yoff": 7.0, "fwd": 3.0, "box": Vector3(16, 4, 16), "spread": 25.0},
	"dust": {"pool": "flake", "col": Color(0.7, 0.58, 0.38, 0.35), "size": Vector2(2.0, 4.5), "vel": Vector2(2.0, 5.0), "dir": Vector3(0, 0.05, 0), "grav": Vector3(0, 0, 0), "turb": 1.2, "windk": 5.0, "life": 4.0, "yoff": 1.5, "fwd": 0.0, "box": Vector3(14, 1.5, 14), "spread": 25.0},
	"debris": {"pool": "flake", "col": Color(0.38, 0.28, 0.16, 1.0), "size": Vector2(0.8, 1.5), "vel": Vector2(2.0, 6.0), "dir": Vector3(0, 0.15, 0), "grav": Vector3(0, -0.5, 0), "turb": 1.6, "windk": 6.0, "life": 4.5, "yoff": 2.0, "fwd": 0.0, "box": Vector3(14, 3, 14), "spread": 25.0},
	"rock_dust": {"pool": "flake", "col": Color(0.45, 0.35, 0.28, 0.4), "size": Vector2(3.0, 6.0), "vel": Vector2(0.3, 1.2), "dir": Vector3(0, 1, 0), "grav": Vector3(0, 0.2, 0), "turb": 0.8, "windk": 0.5, "life": 5.0, "yoff": 0.5, "fwd": 0.0, "box": Vector3(12, 1, 12), "spread": 60.0},
	"spray": {"pool": "flake", "col": Color(0.8, 0.85, 0.95, 0.12), "size": Vector2(5.0, 9.0), "vel": Vector2(0.5, 1.5), "dir": Vector3(0, 1, 0), "grav": Vector3(0, 0, 0), "turb": 0.6, "windk": 2.0, "life": 2.2, "yoff": -0.6, "fwd": 0.0, "box": Vector3(16, 0.3, 16), "spread": 50.0},
	"wraith": {"pool": "flake", "col": Color(0.55, 0.85, 0.85, 0.14), "size": Vector2(14.0, 26.0), "vel": Vector2(0.2, 0.7), "dir": Vector3(0, 0.05, 0), "grav": Vector3(0, 0, 0), "turb": 0.8, "windk": 0.6, "life": 9.0, "yoff": 0.2, "fwd": 0.0, "box": Vector3(18, 1, 18), "spread": 180.0},
	"locust": {"pool": "flake", "col": Color(0.12, 0.1, 0.04, 0.95), "size": Vector2(0.5, 0.8), "vel": Vector2(2.0, 5.5), "dir": Vector3(0, 1, 0), "grav": Vector3(0, 0, 0), "turb": 3.2, "windk": 1.5, "life": 3.0, "yoff": 1.5, "fwd": 0.0, "box": Vector3(10, 2.5, 10), "spread": 180.0},
	# glow pool: additive motes (colours above 1 bloom)
	"ember_rise": {"pool": "glow", "col": Color(2.2, 0.9, 0.25, 1.0), "size": Vector2(0.5, 1.2), "vel": Vector2(1.0, 3.0), "dir": Vector3(0, 1, 0), "grav": Vector3(0, 0.3, 0), "turb": 1.4, "windk": 1.2, "life": 4.0, "yoff": 0.0, "fwd": 0.0, "box": Vector3(16, 2, 16), "spread": 35.0},
	"mote_rise": {"pool": "glow", "col": Color(0.4, 1.6, 1.0, 0.8), "size": Vector2(0.5, 1.1), "vel": Vector2(0.4, 1.4), "dir": Vector3(0, 1, 0), "grav": Vector3(0, 0.1, 0), "turb": 0.8, "windk": 0.5, "life": 6.0, "yoff": 1.0, "fwd": 0.0, "box": Vector3(18, 3, 18), "spread": 40.0},
	"void_mote": {"pool": "glow", "col": Color(1.1, 0.45, 2.0, 1.0), "size": Vector2(0.5, 1.4), "vel": Vector2(0.6, 2.2), "dir": Vector3(0, 1, 0), "grav": Vector3(0, 0.4, 0), "turb": 2.4, "windk": 0.3, "life": 5.0, "yoff": -0.5, "fwd": 0.0, "box": Vector3(16, 5, 16), "spread": 70.0},
	"wisp": {"pool": "glow", "col": Color(0.35, 1.7, 0.7, 1.0), "size": Vector2(2.5, 5.0), "vel": Vector2(0.2, 0.8), "dir": Vector3(0, 0.02, 0), "grav": Vector3(0, 0, 0), "turb": 1.3, "windk": 0.2, "life": 8.0, "yoff": -0.5, "fwd": 0.0, "box": Vector3(18, 1.5, 18), "spread": 180.0},
	# chunk pool: small hard round things
	"hail": {"pool": "chunk", "col": Color(0.9, 0.96, 1.0, 0.9), "size": Vector2(0.8, 1.4), "vel": Vector2(18.0, 24.0), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -8, 0), "turb": 0.0, "windk": 0.6, "life": 0.9, "yoff": 14.0, "fwd": 6.0, "box": Vector3(17, 0.5, 17), "spread": 4.0},
	"ember_hail": {"pool": "chunk", "col": Color(2.4, 0.9, 0.2, 1.0), "size": Vector2(1.0, 1.8), "vel": Vector2(15.0, 20.0), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -8, 0), "turb": 0.0, "windk": 0.6, "life": 1.0, "yoff": 14.0, "fwd": 6.0, "box": Vector3(16, 0.5, 16), "spread": 4.0},
	"rocks": {"pool": "chunk", "col": Color(0.2, 0.17, 0.15, 1.0), "size": Vector2(3.0, 6.0), "vel": Vector2(14.0, 22.0), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -10, 0), "turb": 0.0, "windk": 0.0, "life": 1.5, "yoff": 22.0, "fwd": 6.0, "box": Vector3(16, 0.5, 16), "spread": 2.0},
}
const POOLS := ["streak", "flake", "glow", "chunk"]
const POOL_QUAD := {"streak": Vector2(0.011, 0.55), "flake": Vector2(0.07, 0.07), "glow": Vector2(0.1, 0.1), "chunk": Vector2(0.05, 0.05)}

var weather: Variant
var director: Variant
var tier := 1

var _pools := {}                 ## pool name -> {node, pm, cur (profile id), ratio, want (id), dens, base_dir, windk, yoff, fwd, dir_sent}
var _sky: MeshInstance3D
var _sky_mat: ShaderMaterial
var _sky_cache := {}
var _drift := Vector2.ZERO
var _key: DirectionalLight3D
var _post: CanvasLayer
var _post_rect: ColorRect
var _post_mat: ShaderMaterial
var _post_cache := {}
var _funnel: Array[MeshInstance3D] = []
var _funnel_mats: Array[ShaderMaterial] = []
var _funnel_k := 0.0
var _clock := 0.0
var _out := 1.0                   ## 0..1 the camera is under the open sky (eased: a roof does not snap the rain off)
var _wall_k := 0.0
var _wall_ang := 0.0
var _wall_w := 0.5
var _tick := 0.0
var _dens := {}                   ## pool -> {id, dens} wanted now (10 Hz)
var _sky_t := {"cover": 0.0, "glow": 0.0, "aurora": 0.0, "blood": 0.0, "void_k": 0.0}
var _sky_cur := {"cover": 0.0, "glow": 0.0, "aurora": 0.0, "blood": 0.0, "void_k": 0.0}
var _col_a := Color(0.04, 0.05, 0.1)
var _col_b := Color(0.3, 0.36, 0.7)
var _t_col_a := Color(0.04, 0.05, 0.1)
var _t_col_b := Color(0.3, 0.36, 0.7)
var _light_col := Color(0.4, 0.5, 1.0)
var _light_t := 0.0
var _light_e := 0.0
var _light_up := 0.0
var _post_t := {"lens": 0.0, "frost": 0.0, "vig": 0.0, "tint": Color(0, 0, 0, 0)}
var _post_cur := {"lens": 0.0, "frost": 0.0, "vig": 0.0, "tint": Color(0, 0, 0, 0)}
var _warming := false
var _vp_size := Vector2.ZERO
static var _soft_tex: ImageTexture
static var _hard_tex: ImageTexture


func setup(w: Variant, d: Variant, t: int) -> void:
	name = "WeatherFx"
	weather = w
	director = d
	tier = t
	var counts := {"streak": LightingQuality.wx_streak(), "flake": LightingQuality.wx_flake(), "glow": LightingQuality.wx_glow(), "chunk": LightingQuality.wx_chunk()}
	for p: String in POOLS:
		_build_pool(p, int(counts[p]))
	_build_sky()
	_build_key()
	_build_post()
	_build_funnel()


# --- building --------------------------------------------------------------------------------------------------

func _build_pool(pool: String, amount: int) -> void:
	var g := GPUParticles3D.new()
	g.name = "Wx" + pool.capitalize()
	g.amount = amount
	g.lifetime = 4.0
	g.local_coords = false
	g.visibility_aabb = AABB(Vector3(-40, -30, -40), Vector3(80, 60, 80))
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.amount_ratio = 0.0
	g.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(16, 1, 16)
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 10.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 2.0
	pm.gravity = Vector3.ZERO
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.turbulence_enabled = true                  # always on, strength per profile (a flag change would be a new shader variant: no mid-play compile)
	pm.turbulence_noise_scale = 3.0
	pm.turbulence_noise_strength = 0.0
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.25
	g.process_material = pm
	var q := QuadMesh.new()
	q.size = POOL_QUAD[pool]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.disable_receive_shadows = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if pool == "streak":
		m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		m.billboard_keep_scale = true
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		m.distance_fade_min_distance = 2.2
		m.distance_fade_max_distance = 7.0          # no bright stripe across the lens at arm's length
	else:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.particles_anim_h_frames = 1
		m.particles_anim_v_frames = 1
		m.albedo_texture = _hard() if pool == "chunk" else _soft()
		if pool == "glow":
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = m
	g.draw_pass_1 = q
	add_child(g)
	_pools[pool] = {"node": g, "pm": pm, "cur": "", "ratio": 0.0, "want": "", "dens": 0.0, "base_dir": Vector3(0, -1, 0), "windk": 0.0, "yoff": 8.0, "fwd": 0.0, "dir_sent": Vector3.ZERO}


func _build_sky() -> void:
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = SKY_SH
	var n := FastNoiseLite.new()
	n.seed = 11
	n.frequency = 0.02
	n.fractal_octaves = 5
	_sky_mat.set_shader_parameter("cloud", ImageTexture.create_from_image(n.get_seamless_image(128, 128)))
	_sky_mat.render_priority = 0
	_sky = MeshInstance3D.new()
	_sky.name = "WeatherSky"
	var sm := SphereMesh.new()
	sm.radius = SKY_R
	sm.height = SKY_R * 2.0
	sm.radial_segments = 32
	sm.rings = 16
	_sky.mesh = sm
	_sky.material_override = _sky_mat
	_sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sky.extra_cull_margin = 16384.0
	_sky.visible = false
	add_child(_sky)


func _build_key() -> void:
	_key = DirectionalLight3D.new()
	_key.name = "WeatherKey"
	_key.light_energy = 0.0
	_key.shadow_enabled = false
	_key.light_specular = 0.4
	_key.visible = false
	add_child(_key)


func _build_post() -> void:
	_post = CanvasLayer.new()
	_post.name = "WeatherLens"
	_post.layer = -10                                # over the 3D world, under every HUD layer
	_post_mat = ShaderMaterial.new()
	_post_mat.shader = POST_SH
	_post_rect = ColorRect.new()
	_post_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_post_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post_rect.material = _post_mat
	_post_rect.visible = false
	_post.add_child(_post_rect)
	add_child(_post)


func _build_funnel() -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 34.0
	cyl.bottom_radius = 2.2
	cyl.height = 150.0
	cyl.radial_segments = 24
	cyl.rings = 8
	cyl.cap_top = false
	cyl.cap_bottom = false
	for i in LightingQuality.wx_funnel():
		var m := ShaderMaterial.new()
		m.shader = FUNNEL_SH
		m.set_shader_parameter("spin", 1.2 + 0.7 * float(i))
		m.set_shader_parameter("alpha", 0.5 - 0.07 * float(i))
		m.set_shader_parameter("col_b", Vector3(0.45, 0.42, 0.38).lerp(Vector3(0.25, 0.27, 0.32), float(i) * 0.25))
		m.render_priority = i
		var mi := MeshInstance3D.new()
		mi.name = "Funnel%d" % i
		mi.mesh = cyl
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 16384.0
		mi.top_level = true
		mi.visible = false
		add_child(mi)
		_funnel.append(mi)
		_funnel_mats.append(m)


static func _soft() -> ImageTexture:
	if _soft_tex:
		return _soft_tex
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var r := Vector2(float(x) + 0.5 - n * 0.5, float(y) + 0.5 - n * 0.5).length() / (n * 0.5)
			var a := clampf(1.0 - r, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a * (3.0 - 2.0 * a)))
	_soft_tex = ImageTexture.create_from_image(img)
	return _soft_tex


static func _hard() -> ImageTexture:
	if _hard_tex:
		return _hard_tex
	var n := 16
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var r := Vector2(float(x) + 0.5 - n * 0.5, float(y) + 0.5 - n * 0.5).length() / (n * 0.5)
			img.set_pixel(x, y, Color(1, 1, 1, clampf((1.0 - r) * 4.0, 0.0, 1.0)))
	_hard_tex = ImageTexture.create_from_image(img)
	return _hard_tex


# --- per frame ---------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _warming:
		return
	_clock += delta
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.1
		_targets()
	var roof := float(weather.get("outdoor")) if weather != null else 1.0
	_out = lerpf(_out, roof * (1.0 - Reg.indoor), 1.0 - exp(-delta / 0.6))
	_pools_step(cam, delta)
	_sky_step(cam, delta)
	_post_step(delta)
	_funnel_step(cam, delta)


## 10 Hz: what the eased weights ask of each pool, the sky, the light and the lens.
func _targets() -> void:
	_dens.clear()
	for p: String in POOLS:
		_dens[p] = {"id": "", "dens": 0.0}
	var sky_sum := 0.0
	var ca := Vector3.ZERO
	var cb := Vector3.ZERO
	for k in _sky_t:
		_sky_t[k] = 0.0
	var lens := 0.0
	var frost := 0.0
	var vig := 0.0
	var tint := Vector4.ZERO
	var tint_sum := 0.0
	var lcol := Vector3.ZERO
	var lsum := 0.0
	var le := 0.0
	var up := 0.0
	for id: String in WxState.w:
		var we := float(WxState.w[id])
		if we < 0.01 or not Kinds.KINDS.has(id):
			continue
		for pair in [["pre", "pn"], ["pre2", "pn2"]]:
			var pid := String(Kinds.f(id, pair[0], ""))
			if pid == "" or not PROFILES.has(pid):
				continue
			var d := we * float(Kinds.f(id, pair[1], 1.0))
			var pool := String((PROFILES[pid] as Dictionary).pool)
			if d > float((_dens[pool] as Dictionary).dens):
				_dens[pool] = {"id": pid, "dens": d}
		var sk: Dictionary = Kinds.f(id, "sky", {})
		var strength := maxf(maxf(float(sk.get("cover", 0.0)), float(sk.get("glow", 0.0))), maxf(float(sk.get("aurora", 0.0)), maxf(float(sk.get("blood", 0.0)), float(sk.get("void_k", 0.0)))))
		if not sk.is_empty():
			for key: String in _sky_t:
				_sky_t[key] = maxf(float(_sky_t[key]), float(sk.get(key, 0.0)) * we)
			var sw := we * maxf(strength, 0.05)
			sky_sum += sw
			var a: Color = sk.get("a", Color(0.04, 0.05, 0.1))
			var b: Color = sk.get("b", Color(0.3, 0.36, 0.7))
			ca += Vector3(a.r, a.g, a.b) * sw
			cb += Vector3(b.r, b.g, b.b) * sw
		var li: Dictionary = Kinds.f(id, "light", {})
		if not li.is_empty():
			var lc: Color = li.col
			var lw := we * float(li.e)
			lsum += lw
			lcol += Vector3(lc.r, lc.g, lc.b) * lw
			le = maxf(le, lw)
			up = maxf(up, we * (1.0 if float(sk.get("glow", 0.0)) > 0.25 else 0.0))
		var po: Dictionary = Kinds.f(id, "post", {})
		if not po.is_empty():
			lens = maxf(lens, float(po.get("lens", 0.0)) * we)
			frost = maxf(frost, float(po.get("frost", 0.0)) * we)
			vig = maxf(vig, float(po.get("vig", 0.0)) * we)
			if po.has("tint"):
				var tc: Color = po.tint
				tint += Vector4(tc.r, tc.g, tc.b, tc.a) * we
				tint_sum += we
	if sky_sum > 0.001:
		ca /= sky_sum
		cb /= sky_sum
		_t_col_a = Color(ca.x, ca.y, ca.z)
		_t_col_b = Color(cb.x, cb.y, cb.z)
	if lsum > 0.001:
		lcol /= lsum
		_light_col = Color(lcol.x, lcol.y, lcol.z)
	_light_t = le * LightingQuality.wx_key()
	_light_up = up
	_post_t.lens = lens * LightingQuality.wx_lens()
	_post_t.frost = frost if LightingQuality.wx_frost() else 0.0
	_post_t.vig = vig
	if tint_sum > 0.001:
		var tv := tint / tint_sum
		_post_t.tint = Color(tv.x, tv.y, tv.z, tv.w * minf(tint_sum, 1.0))
	else:
		_post_t.tint = Color(0, 0, 0, 0)
	_wall_want = director.storm_wall() if director != null else {}       # (eased per frame in _sky_step)


var _wall_want := {}


# --- the pools ---------------------------------------------------------------------------------------------------

func _pools_step(cam: Camera3D, delta: float) -> void:
	var cp := cam.global_position
	var fwd := -cam.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var wv := Vector3(WxState.dir.x, 0.0, WxState.dir.y) * WxState.strength
	for p: String in POOLS:
		var pl: Dictionary = _pools[p]
		var want: Dictionary = _dens.get(p, {"id": "", "dens": 0.0})
		var g: GPUParticles3D = pl.node
		var want_id := String(want.id)
		var dens := float(want.dens) * _out
		var cur := String(pl.cur)
		# a profile change: fade the pool out, swap while it is empty, fade in
		var goal := dens
		if want_id != cur and dens > 0.01:
			if float(pl.ratio) > 0.02 and cur != "":
				goal = 0.0
			else:
				_apply(pl, want_id)
				cur = want_id
		var tau := 1.0 if goal > float(pl.ratio) else 1.4
		pl.ratio = lerpf(float(pl.ratio), goal, 1.0 - exp(-delta / tau))
		if float(pl.ratio) < 0.004 and goal <= 0.0:
			pl.ratio = 0.0
		var r := float(pl.ratio)
		if g.amount_ratio != r:
			g.amount_ratio = r
		var on := r > 0.01
		if g.emitting != on:
			g.emitting = on
		if not on or cur == "":
			continue
		g.global_position = cp + fwd * float(pl.fwd) + Vector3(0, float(pl.yoff), 0)
		var base: Vector3 = pl.base_dir
		var dv := (base + wv * float(pl.windk)).normalized() if base.length() > 0.01 else Vector3(0, 1, 0)
		if dv.distance_squared_to(pl.dir_sent) > 0.0004:
			pl.dir_sent = dv
			(pl.pm as ParticleProcessMaterial).direction = dv


func _apply(pl: Dictionary, id: String) -> void:
	var pr: Dictionary = PROFILES[id]
	var pm: ParticleProcessMaterial = pl.pm
	var g: GPUParticles3D = pl.node
	pm.color = pr.col
	pm.scale_min = (pr.size as Vector2).x
	pm.scale_max = (pr.size as Vector2).y
	pm.initial_velocity_min = (pr.vel as Vector2).x
	pm.initial_velocity_max = (pr.vel as Vector2).y
	pm.gravity = pr.grav
	pm.spread = float(pr.spread)
	pm.turbulence_noise_strength = float(pr.turb)
	pm.emission_box_extents = pr.box
	g.lifetime = float(pr.life)
	pl.cur = id
	pl.base_dir = pr.dir
	pl.windk = float(pr.windk)
	pl.yoff = float(pr.yoff)
	pl.fwd = float(pr.fwd)
	pl.dir_sent = Vector3.ZERO


# --- the sky, the light and the lens ---------------------------------------------------------------------------

func _sky_step(cam: Camera3D, delta: float) -> void:
	var k := 1.0 - exp(-delta / 1.2)
	var any := 0.0
	for key: String in _sky_cur:
		_sky_cur[key] = lerpf(float(_sky_cur[key]), float(_sky_t[key]), k)
		any = maxf(any, float(_sky_cur[key]))
	# the storm wall on the horizon: eased by angle and strength
	var wk := 0.0
	var wang := _wall_ang
	var ww := _wall_w
	if not _wall_want.is_empty():
		wk = float(_wall_want.k)
		var wd: Vector2 = _wall_want.dir
		wang = wd.angle()
		ww = float(_wall_want.width)
	if wk > 0.01 and _wall_k < 0.01:
		_wall_ang = wang
	_wall_k = lerpf(_wall_k, wk, 1.0 - exp(-delta / 1.5))
	_wall_ang = lerp_angle(_wall_ang, wang, 1.0 - exp(-delta / 2.0))
	_wall_w = lerpf(_wall_w, ww, k)
	var flash := WxState.flash
	any = maxf(any, maxf(_wall_k, flash * 0.5))
	var vis := any > 0.008
	if _sky.visible != vis:
		_sky.visible = vis
	if vis:
		_col_a = _col_a.lerp(_t_col_a, k)
		_col_b = _col_b.lerp(_t_col_b, k)
		_sky.global_position = cam.global_position
		var wd2 := Vector2(WxState.dir.x, WxState.dir.y)
		_drift += wd2 * (0.004 + WxState.strength * 0.012 + WxState.shear * 0.01) * delta
		_drift = Vector2(fposmod(_drift.x, 64.0), fposmod(_drift.y, 64.0))
		_s(_sky_mat, _sky_cache, "cover", float(_sky_cur.cover))
		_s(_sky_mat, _sky_cache, "glow", float(_sky_cur.glow))
		_s(_sky_mat, _sky_cache, "aurora", float(_sky_cur.aurora))
		_s(_sky_mat, _sky_cache, "blood", float(_sky_cur.blood))
		_s(_sky_mat, _sky_cache, "void_k", float(_sky_cur.void_k))
		_s(_sky_mat, _sky_cache, "col_a", Vector3(_col_a.r, _col_a.g, _col_a.b))
		_s(_sky_mat, _sky_cache, "col_b", Vector3(_col_b.r, _col_b.g, _col_b.b))
		_s(_sky_mat, _sky_cache, "wall", _wall_k)
		_s(_sky_mat, _sky_cache, "wall_dir", Vector2(cos(_wall_ang), sin(_wall_ang)))
		_s(_sky_mat, _sky_cache, "wall_w", _wall_w)
		_s(_sky_mat, _sky_cache, "flash", flash)
		_s(_sky_mat, _sky_cache, "drift", _drift)
		_s(_sky_mat, _sky_cache, "clock", _clock)
	# the key light: the weather's colour on the land, eased
	_light_e = lerpf(_light_e, _light_t, k)
	var lv := _light_e > 0.004
	if _key.visible != lv:
		_key.visible = lv
	if lv:
		_key.light_energy = _light_e
		_key.light_color = _light_col
		var up := clampf(_light_up, 0.0, 1.0)
		var d := Vector3(-0.3, -1.0, -0.2).lerp(Vector3(0.25, 0.9, 0.2), up)
		_key.global_basis = Basis.looking_at(d.normalized(), Vector3.RIGHT if up > 0.5 else Vector3.UP)
		_key.global_position = cam.global_position


func _post_step(delta: float) -> void:
	var k := 1.0 - exp(-delta / 0.9)
	_post_cur.lens = lerpf(float(_post_cur.lens), float(_post_t.lens) * _out, k)
	_post_cur.frost = lerpf(float(_post_cur.frost), float(_post_t.frost), k)
	_post_cur.vig = lerpf(float(_post_cur.vig), float(_post_t.vig), k)
	var tc: Color = _post_cur.tint
	_post_cur.tint = tc.lerp(_post_t.tint, k)
	var any := maxf(maxf(float(_post_cur.lens), float(_post_cur.frost)), maxf(float(_post_cur.vig), (_post_cur.tint as Color).a))
	var vis := any > 0.006
	if _post_rect.visible != vis:
		_post_rect.visible = vis
	if not vis:
		return
	_s(_post_mat, _post_cache, "lens", float(_post_cur.lens))
	_s(_post_mat, _post_cache, "frost", float(_post_cur.frost))
	_s(_post_mat, _post_cache, "vig", float(_post_cur.vig))
	_s(_post_mat, _post_cache, "tint", _post_cur.tint)
	_s(_post_mat, _post_cache, "clock", _clock)
	var vs := get_viewport().get_visible_rect().size
	if vs != _vp_size and vs.y > 1.0:
		_vp_size = vs
		_post_mat.set_shader_parameter("aspect", vs.x / vs.y)


## A shader parameter written only when it moved (a uniform write is a material update).
func _s(mat: ShaderMaterial, cache: Dictionary, key: String, v: Variant) -> void:
	var old: Variant = cache.get(key)
	if old != null and typeof(old) == typeof(v) and old == v:
		return
	cache[key] = v
	mat.set_shader_parameter(key, v)


# --- the funnel ------------------------------------------------------------------------------------------------------

func _funnel_step(cam: Camera3D, delta: float) -> void:
	var want := 0.0
	var at := Vector2.ZERO
	var near_d := 1.0e9
	if director != null:
		for e: Dictionary in director.events:
			if bool(Kinds.f(e.id, "funnel", false)) and float(e.env) > 0.05:
				var c: Vector2 = e.c
				var d := Vector2(cam.global_position.x, cam.global_position.z).distance_to(c)
				if d < near_d:
					near_d = d
					at = c
					want = float(e.env) * (1.0 - smoothstep(1100.0, 1700.0, d))
	_funnel_k = lerpf(_funnel_k, want, 1.0 - exp(-delta / 2.0))
	var vis := _funnel_k > 0.02
	for i in _funnel.size():
		var mi := _funnel[i]
		if mi.visible != vis:
			mi.visible = vis
		if not vis:
			continue
		var ground := Vector3(at.x, RL.height_at(at.x, at.y), at.y)
		var rel := ground - cam.global_position
		var dist := maxf(Vector2(rel.x, rel.z).length(), 30.0)
		var k := SKY_R / dist                         # scaled about the camera: same directions, drawn in the sky layer
		var sc := (1.0 - 0.12 * float(i)) * k
		# a funnel's foot wanders a little, its top leans with the wind
		var sway := sin(_clock * 0.7 + float(i)) * 3.0
		mi.global_position = cam.global_position + rel * k + Vector3(0, 75.0 * sc, 0) + Vector3(sway, 0, 0) * k
		mi.scale = Vector3(sc, sc, sc)
		_funnel_mats[i].set_shader_parameter("clock", _clock)
		_funnel_mats[i].set_shader_parameter("flash", WxState.flash)
		_funnel_mats[i].set_shader_parameter("alpha", (0.5 - 0.07 * float(i)) * _funnel_k)


# --- the loading cover ------------------------------------------------------------------------------------------------

## Show every pool with each profile's colours once, the sky, the lens and a funnel layer at `at` so their shaders and particle processes compile
## under the loading screen; warm(false) puts everything back.
func warm(on: bool, at := Vector3.ZERO) -> void:
	_warming = on
	if on:
		for p: String in POOLS:
			var pl: Dictionary = _pools[p]
			var g: GPUParticles3D = pl.node
			for id: String in PROFILES:
				if String((PROFILES[id] as Dictionary).pool) == p:
					_apply(pl, id)
					break
			g.global_position = at
			g.amount_ratio = 1.0
			g.emitting = true
		_sky.global_position = at
		_sky_mat.set_shader_parameter("cover", 0.5)
		_sky_mat.set_shader_parameter("aurora", 0.5)
		_sky_mat.set_shader_parameter("wall", 0.5)
		_sky.visible = true
		_post_mat.set_shader_parameter("lens", 0.5)
		_post_mat.set_shader_parameter("frost", 0.5)
		_post_mat.set_shader_parameter("tint", Color(0.3, 0.2, 0.1, 0.1))
		_post_rect.visible = true
		_key.visible = true
		_key.light_energy = 0.001
		_key.global_position = at
		for i in _funnel.size():
			_funnel[i].global_position = at
			_funnel[i].scale = Vector3(0.02, 0.02, 0.02)
			_funnel[i].visible = true
	else:
		for p: String in POOLS:
			var pl: Dictionary = _pools[p]
			var g: GPUParticles3D = pl.node
			g.amount_ratio = 0.0
			g.emitting = false
			pl.cur = ""
			pl.ratio = 0.0
		_sky.visible = false
		_sky_cache.clear()
		_post_rect.visible = false
		_post_cache.clear()
		_post_mat.set_shader_parameter("lens", 0.0)
		_post_mat.set_shader_parameter("frost", 0.0)
		_post_mat.set_shader_parameter("tint", Color(0, 0, 0, 0))
		_sky_mat.set_shader_parameter("cover", 0.0)
		_sky_mat.set_shader_parameter("aurora", 0.0)
		_sky_mat.set_shader_parameter("wall", 0.0)
		_key.visible = false
		_key.light_energy = 0.0
		for mi in _funnel:
			mi.visible = false
