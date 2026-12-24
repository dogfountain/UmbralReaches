class_name LightPolicy
extends RefCounted
## One table for fade, fog injection, and who may cast shadows.
## Classes: beacon (lit brazier), hero (window spot), hero_fill (window omni),
## fill (crystals, lava, unlit bowl), glimmer, player_lantern, player_orb, moon, bounce (24 Nov: the director's pooled fire bounce).

## Render layer 18: what the fire shadow leaves out (light_director.gd): the terrain (one 142k-triangle mesh: drawn
## twice into a brazier's two shadow hemispheres it was most of that map's cost, and near-flat ground casts nothing
## from a light a metre above it) and the undergrowth. Cameras and every light see the layer as before (default
## masks) and the moon still takes its shadows: only the fire's caster mask skips it.
const NO_FIRE_LAYER := 1 << 17                ## (not 20: the Ossuary hall's UNDER_LAYER, which the moon is told to skip)
const FIRE_CASTERS := 0xFFFFF & ~NO_FIRE_LAYER
## Two layers for the wanderer's two shadow proxies (character_rig.gd; both SHADOWS_ONLY, so no camera draws them): the moon
## (and every other light) takes the ~2.5k-triangle one on layer 17, the hand lantern only the ~600-triangle one on layer 19.
## The lantern's mask also leaves out the terrain and undergrowth, as a fire's does: its cube map was six redraws of the
## wanderer's proxy plus the 142k-triangle ground tile (25 Nov fps pass).
const MOON_PROXY_LAYER := 1 << 16
const LANTERN_PROXY_LAYER := 1 << 18
## 25 Nov (144 fps pass): the lantern throws only the wanderer's own ~600-triangle proxy. Nearby props in its cube map were
## ~340 shadow draws a frame (census at Fallowmere); the moon still shadows them.
const LANTERN_CASTERS := FIRE_CASTERS & ~MOON_PROXY_LAYER   ## (Luke, 25 Nov, no visual costs: props shadowed by the lantern again; the terrain and undergrowth stay out, as in a fire's map)
const MOON_CASTERS := 0xFFFFF & ~LANTERN_PROXY_LAYER

## 30 Nov (the visuals audit LL-35): the ground took every local light at 2.8x (realm_ground.gdshaderinc `lamp_gain`) and everything
## else at 1x, so a fire's pool read on the cobbles while the wall and the people beside it stayed dark. The outdoor fires and lamps
## (beacon, village, kept_lamp, and the Realm's own warm lights in realm_pass) are lifted by WARM_LIFT for every surface and the
## ground's gain comes down by the same factor (2.8 -> 2.24): their pool on the ground is as it was, walls, props, folk and the
## wanderer near them take a quarter more. Their haze is divided by it, so the air round a fire is as it was.
const WARM_LIFT := 1.25

# [energy, range, atten] multiplied onto the authored `base` meta. Idempotent.
const ILLUM := {
	&"beacon": [1.25 * WARM_LIFT, 1.4, 1.1],     # braziers: warm pool, not orange flood (24 Nov: 0.85 / 1.15 left a lit henge
	                                             # brazier a speck with no light on its stones under the moon; the AAA pass: range 1.3 -> 1.4,
	                                             # attenuation 0.9 -> 0.78, so the pool holds its warmth to its edge instead of a hot disc)
	                                             # (1 Dec, Luke: "why does light weirdly project onto the trees": at 0.78 a crown 6-8 m off
	                                             # took half the pool's light, shadowless, cut hard at the 13.75 m range: 1.1 with x1.25
	                                             # energy holds the pool to 2 m, a crown at 6 m takes 65 %, at 8 m half, and the edge fades)
	&"fill": [1.35, 1.2, 1.0],
	&"lava": [1.18, 1.12, 1.0],
	&"river": [1.08, 1.05, 1.15],
	&"hero": [0.82, 1.0, 1.0],
	&"hero_fill": [0.72, 1.05, 1.0],
	&"shaft": [0.68, 1.0, 1.0],                  # window/door trail; keep soft, not yard-wash
	&"lamp": [0.85, 1.05, 1.0],                   # tavern/hearth/candles
	&"glimmer": [1.05, 1.05, 1.4],
	&"player_lantern": [0.66, 1.05, 1.0],        # soft personal pool, no robe wash (24 Nov lighting pass: 0.55 -> 0.66, so the lantern reads on his hands and face)
	&"player_orb": [1.0, 1.0, 1.0],
	&"bounce": [0.26, 2.2, 1.2],                 # 24 Nov: the bounce of a fire or lit window (light_director.gd): faint, wide, shadowless,
	                                             # (AAA pass: 0.16 / 1.8 / 1.4 lit nothing past the pool: walls and faces round a fire now take it)
	                                             # x the source's energy; range x its range (>= 9 m); soft falloff (a wash, not a pool)
	# the table is the one place a light's brightness is scaled (Luke, 9 Nov: multipliers had stacked in builders)
	&"kept_lamp": [0.7 * WARM_LIFT, 1.0, 1.0],  # a lamp the wanderer kindles on the roads (lamp.gd: was * 0.48 / * 0.9 there)
	&"village": [1.3 * WARM_LIFT, 1.1, 1.0],    # cottage, camp and window lights in the villages (village_props.gd)
	&"realm": [WARM_LIFT, 1.0, 1.0],             # a warm light nobody classed, and the Crossing's fires (lift_warm: the only thing that puts
	&"prop": [WARM_LIFT, 1.0, 1.0],              # one of these through the table; the row is what the flicker reads)
}


## [energy, range] factors for `kind` from the table (for builders that drive a light's energy themselves: flicker).
static func illum(kind: StringName) -> Vector2:
	var m: Array = ILLUM.get(kind, [1.0, 1.0, 1.0])
	return Vector2(float(m[0]), float(m[1]))


static func classify(light: Light3D) -> StringName:
	if light.has_meta(&"light_class"):
		return StringName(str(light.get_meta(&"light_class")))
	var kind := _classify_raw(light)
	light.set_meta(&"light_class", kind)
	return kind


static func _classify_raw(light: Light3D) -> StringName:
	if light.has_meta("hero"):
		return &"hero" if light is SpotLight3D else &"hero_fill"
	if light.has_meta("glimmer"):
		return &"glimmer"
	if light is DirectionalLight3D:
		return &"moon"
	if _under(light, "Player"):
		var n := String(light.name).to_lower()
		if n.contains("lantern"):
			return &"player_lantern"
		return &"player_orb"
	var brazier := _brazier_of(light)
	if brazier != null:
		return &"beacon" if brazier.lit else &"fill"
	var path := str(light.get_path()).to_lower()
	if path.contains("lava") or _under(light, "Lava"):
		return &"lava"
	if path.contains("river") or _under(light, "RiverGlow"):
		return &"river"
	if path.contains("crystal") or path.contains("glow"):
		return &"fill"
	return &"fill"


static func apply_fade(light: Light3D) -> void:
	var kind := classify(light)
	if kind == &"moon" or kind == &"player_lantern" or kind == &"player_orb":
		light.distance_fade_enabled = false
		if kind == &"player_orb":
			light.light_volumetric_fog_energy = 0.0
		elif kind == &"player_lantern":
			# Near-camera omnis light a froxel slice that reads as a streak that walks with you.
			light.light_volumetric_fog_energy = 0.0
		return
	light.distance_fade_enabled = true
	match kind:
		&"bounce":
			# 24 Nov: a wide faint wash; no haze (a 9-20 m froxel halo of its own would be the "pink ball" below), no shadow
			light.distance_fade_begin = 30.0
			light.distance_fade_shadow = 0.0
			light.distance_fade_length = 8.0
			light.light_volumetric_fog_energy = 0.0
		&"beacon":
			light.distance_fade_begin = 52.0
			light.distance_fade_shadow = 22.0
			light.distance_fade_length = 12.0
			# 24 Nov AAA pass: 0.45 -> 0.9 with the finer froxel grid (LightingQuality.FOG_GRID): on the 24 x 12 grid 0.45 already
			# spread into a 3-6 m blob; at 40 x 32 / 64 x 48 the haze holds to the flame, so it takes more to read as a halo
			# (30 Nov: / WARM_LIFT, the halo as it was under the lifted energy)
			light.light_volumetric_fog_energy = 0.9 / WARM_LIFT
		&"hero":
			light.distance_fade_begin = 40.0                 # (Luke, 25 Nov: no visual costs: 40 m restored, was cut to 30)
			light.distance_fade_shadow = 22.0
			light.distance_fade_length = 10.0
			light.light_volumetric_fog_energy = 1.2
		&"shaft":
			# a cone out of a window or a door. An omni here is a glow sphere; the spot is the trail on the ground.
			light.distance_fade_begin = 40.0                 # (no visual costs: 40 m restored)
			light.distance_fade_shadow = 0.0
			light.distance_fade_length = 12.0
			light.light_volumetric_fog_energy = 0.55      # (polish, LA6: 1.05 drew a window's cone, seen edge-on, as a hard horizontal streak across the Holds' wall)
		&"hero_fill":
			light.distance_fade_begin = 32.0
			light.distance_fade_shadow = 12.0
			light.distance_fade_length = 8.0
			light.light_volumetric_fog_energy = 0.45
		&"lamp":
			# a kindled lamp: comfort light, short range, never a shadow
			light.distance_fade_begin = 26.0
			light.distance_fade_shadow = 0.0
			light.distance_fade_length = 8.0
			light.light_volumetric_fog_energy = 0.22
		&"glimmer":
			light.distance_fade_begin = 16.0
			light.distance_fade_shadow = 8.0
			light.distance_fade_length = 6.0
			light.light_volumetric_fog_energy = 0.28
		&"lava":
			light.distance_fade_begin = 78.0
			light.distance_fade_shadow = 40.0
			light.distance_fade_length = 18.0
			light.light_volumetric_fog_energy = 1.4      # (24 Nov AAA pass: 2.9 -> 1.4: the fog's red albedo is three times what it was)
		&"river":
			light.distance_fade_begin = 28.0
			light.distance_fade_shadow = 12.0
			light.distance_fade_length = 8.0
			light.light_volumetric_fog_energy = 0.9
		_:
			light.distance_fade_begin = 28.0
			light.distance_fade_shadow = 12.0
			light.distance_fade_length = 8.0
			# (map audit: was 1.15, 2.5x a lit beacon and 5x a lamp. The "fill" class is every light nobody classed: an
			# UNLIT brazier's ember, a secret's glint, a room's fill. Near the ground each one lit the froxel fog into a 3-6 m
			# white or pink ball, the brightest thing in its view -- an unlit fire glowing brighter than a kindled one breaks
			# "warmth is earned", and the meadow fire's pink cloud was the rejected "wide fire bloom". A breath of fog only)
			light.light_volumetric_fog_energy = 0.1
	if kind != &"bounce":
		light.distance_fade_begin = maxf(light.distance_fade_begin, _reach(light, kind) * SEEN_PAST + 8.0)


## (24 Dec) A light with a wide reach is seen from farther than a candle. The class's fade alone was gone 28-36 m from the LIGHT, not
## from what it lights: the moon shaft hung 38 m up the Grandmother Oak's crown was out for anyone on the floor it falls on, and the
## Ossuary pit's great lamp (21 m) went out as you looked down from the rim. Only reaches past about 12 m move; the budget still caps
## how many lights burn.
const SEEN_PAST := 1.6


static func _reach(light: Light3D, kind: StringName) -> float:
	if light.has_meta(&"base"):                   # (the authored reach through the table: the same whether the table has been applied or not)
		var b: Variant = light.get_meta(&"base")
		if b is Dictionary and float((b as Dictionary).get("r", 0.0)) > 0.0:
			return float((b as Dictionary)["r"]) * illum(kind).y
	if light is OmniLight3D:
		return (light as OmniLight3D).omni_range
	return (light as SpotLight3D).spot_range if light is SpotLight3D else 0.0


static func apply_shadows(light: Light3D) -> void:
	if light is DirectionalLight3D:
		light.shadow_enabled = Settings.shadow_quality > 0 and not light.has_meta(&"no_shadow")     # the night's fill casts none
		return
	var kind := classify(light)
	var shadows := Settings.shadow_quality > 0
	match kind:
		&"beacon":
			# A lit brazier's own policy is no shadow; the LightDirector gives the one nearest fire a shadow on High shadows (its
			# cost line is in light_director.gd's budget pass: one dual-paraboloid map, two scene renders round the fire).
			light.shadow_enabled = false
		&"hero":
			# a shadowed spot re-renders everything in its cone every frame (the stair-era window
			# rig: ~75k triangles, 11 draws); high world detail only
			light.shadow_enabled = shadows and Settings.shadow_quality > 1 and Settings.detail >= 2
		&"player_lantern":
			# On High shadows the hand lantern casts (Luke, 25 Nov: it lights him from the side, so his body and staff must throw
			# a shadow away from it). Its shadow map follows him and is redrawn every frame, but it reaches only 4.5 m. Low and Off: none.
			light.shadow_enabled = shadows and Settings.shadow_quality > 1
			light.shadow_caster_mask = LANTERN_CASTERS     # his coarse proxy and the props round him (not the ground or undergrowth)
		&"shaft":
			# The trail is the fog cone. A shadow map on every window would re-render that cone.
			light.shadow_enabled = false
		_:
			light.shadow_enabled = false


static func apply_all(root: Node, moon: DirectionalLight3D) -> void:
	_moon(moon)
	if root == null:
		return
	var lights: Array = []
	if root.has_method("cached_lights"):
		lights = root.cached_lights()
	if lights.is_empty():
		lights = root.find_children("*", "Light3D", true, false)
	for node in lights:
		var light := node as Light3D
		if light == null or not is_instance_valid(light):
			continue
		if light.has_meta(&"policy_own"):
			continue                                 # a light whose owner sets its range, energy and fog itself (FixturePool's lent lights)
		if light.get_meta(&"light_class", &"") == &"realm":
			if light.has_meta(&"realm_shadow"):
				light.shadow_enabled = Settings.shadow_quality > 1 and Settings.detail >= 2
			continue
		if light.has_meta(&"ld_gov"):
			# settled when it came into the night (light_director.gd): no setting moves its fade, haze or brightness, and what its
			# builder tuned after the table (a hall's falloff, a landmark's reach) is not the class's to take back
			apply_shadows(light)
			continue
		apply_fade(light)
		apply_shadows(light)
		apply_illumination(light)


static func energy_mult(kind: StringName) -> float:
	return float(ILLUM.get(kind, [1.0, 1.0, 1.0])[0])


static func _base(light: Light3D) -> Dictionary:
	if not light.has_meta(&"base"):
		var o := light as OmniLight3D
		light.set_meta(&"base", {
			"e": light.light_energy,
			"r": o.omni_range if o else 0.0,
			"a": o.omni_attenuation if o else 1.0,
		})
	return light.get_meta(&"base")


## Colored lamps light the ground, not just themselves. Bloom knobs stay locked.
## Pure function of (authored base, class) — safe to call every slider tick.
static func apply_illumination(light: Light3D) -> void:
	var b: Dictionary = _base(light)
	var m: Array = ILLUM.get(classify(light), [1.0, 1.0, 1.0])
	light.light_energy = float(b.e) * float(m[0])
	var o := light as OmniLight3D
	if o:
		o.omni_range = float(b.r) * float(m[1])
		o.omni_attenuation = float(m[2])
	var s := light as SpotLight3D
	if s and float(b.r) > 0.0:
		s.spot_range = float(b.r) * float(m[1])


## The moon's shadow (r29, the "weird shadow lines"). Under the 34 deg moon of the time (46 deg now) the open ground was
## striped with acne: curved bands along every shadow-map texel row, crawling as the camera moved
## (zz/perf_lines --debug=2 shows them plainly; shots/critE_shadowlines_*). Cause: too little bias for
## the soft (angular 2.5 deg) blocker search on 1024-atlas texels (two splits over 30 m at fov 90, the
## far ones ~10 cm): the sloped ground read as its own blocker along every texel row. Now:
##   bias 0.06, normal bias 2.5 (normal bias is in texels): the stripes are gone at every view tried
##   High: the near split is 0.25 x 30 m = 7.5 m, so the wanderer and the ground round him sit in one
##     split (the old 3 m boundary ran right under his feet with its blend band)
## Tried and left out for the frame budget (perf_tour --attrib --reps=6 and hub A/B, 4x pixels):
## 4096 (+1.1-2.3 ms more), soft filter Low 2 (+1.0-2.6 ms; it clears the fine penumbra grain), four
## splits (+355 shadow draws, +560k primitives), a 34 m reach (+34 shadow draws at the hub).
## a 2048 atlas (+0.22-0.31 ms, and more on Windows GPUs; crisper contacts: LightingQuality.moon_atlas() sets it by tier).
## Luke, 9 Nov: 2048 and an 86 m reach (a Cursor look pass) took a Windows build from 144 to ~90 fps.
const OFF_ATLAS := 1024                       ## the atlas with the moon's shadow off (30 Nov, the visuals audit VIS-8: this was a
                                              ## by-quality row [1024 x3] of which only the "off" entry was ever read)
## RenderingServer.ShadowQuality. 3 medium (9 Dec, 4K pass): very low (1) drew a screen-stable screen-door over the wanderer's mantle,
## sleeves and satchel that TAA cannot average; low (2) left a faint pattern; medium is the first clean one: +0.16 ms GPU / +0.21 frame
## at 4K from 960 rows (meadow, 3 pairs). (The old "2 low costs 1-2.6 ms" was the 1600x1000 stress pass at 4x pixels.)
const MOON_FILTER := [3, 3, 3]
const MOON_BIAS := 0.06
const MOON_NORMAL_BIAS := 2.5
const MOON_FAR := [22.0, 28.0, 44.0]         ## shorter (Luke, 14 Nov; was 34 and 64 m): the far tree shadows were 0.33 ms of a fight frame
const MOON_SPLIT_1 := 0.23                   ## the near split still ends about 10 m out
## The leaves stay in the map until the near edge of their crown's own shadow (flora_leaf.gdshader `crown`) lies this far past the reach:
## the ground is not flat, and they shrink out over the last 4 m of it.
const LEAF_SHADOW_PAST := 8.0
static var _atlas := 0
static var _filter := -1
## The fires' and the hand lantern's own shadows, by LightingQuality tier (24 Dec). They were left at the engine's lowest: 4 samples of
## a soft shadow, so with no anti-aliasing (the default) the edge of every shadow a fire threw was a coarse dither; and a 1024 atlas,
## whose first quarter holds one map, which an omni (two maps) can never use: each half of a fire's shadow was 256 pixels. Medium and
## 2048 (512 a half) on High. Only pixels in reach of the one casting fire and the lantern (4.5 m) pay: the same step on the moon was
## +0.16 ms with the whole screen at 4K; +6 MB.
const LOCAL_FILTER := [1, 2, 3]
const LOCAL_ATLAS := [1024, 1024, 2048]
static var _local_filter := -1


static func _moon(moon: DirectionalLight3D) -> void:
	if moon == null:
		return
	var q := clampi(Settings.shadow_quality, 0, 2)
	moon.shadow_enabled = q > 0
	_moon_maps(q)
	_local_maps(moon)
	# r35: no split blending. Godot samples both splits (two PCSS lookups) for every pixel of the near
	# split when blending is on; off, the near 7.5 m keep only their own (sharper) map. perf_tour
	# --attrib --stress=2 --reps=4..6: +0.25..0.7 ms for blending at r_spawn_north, r_rim, r_glade,
	# r_meadow; no seam was visible at the 7.5 m boundary under the soft (2.5 deg) moon (look_shots).
	moon.directional_shadow_blend_splits = false
	moon.directional_shadow_fade_start = 0.8
	moon.shadow_caster_mask = MOON_CASTERS         # not the lantern's own coarse proxy (the moon has the finer one)
	moon.shadow_bias = MOON_BIAS
	moon.shadow_normal_bias = MOON_NORMAL_BIAS
	moon.directional_shadow_max_distance = _moon_far(q)
	# the leaf cards leave the shadow maps once their shadow lies past the moon's reach (flora_leaf.gdshader), whatever the reach is
	RenderingServer.global_shader_parameter_set(&"flora_shadow_end", _moon_far(q) + LEAF_SHADOW_PAST)
	if q > 1:
		moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		moon.directional_shadow_split_1 = MOON_SPLIT_1
	else:
		moon.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	# soft moon shadows (angular distance) cost a blocker search per shadowed pixel: low world
	# detail draws them hard; the authored softness comes back on medium/high. Atmosphere
	# authors the soft value each apply; keep the last non-zero so a detail-0 pass cannot stick 0.
	var ang := moon.light_angular_distance
	if ang > 0.01:
		moon.set_meta(&"angular", ang)
	elif not moon.has_meta(&"angular"):
		moon.set_meta(&"angular", 0.55)
	# (30 Nov, the visuals audit VIS-5: with no anti-aliasing (Luke's choice, the default) the soft moon's blocker search renders
	# as salt-and-pepper dither and costs 0.6-0.8 ms at 4x pixels; Balanced without AA draws it hard. Cinematic keeps it soft; any
	# AA method or FSR 2 brings it back on Balanced.)
	var hard := Settings.detail <= 0 or (LightingQuality.tier() == 1 and Settings.aa_mode == 0)
	moon.light_angular_distance = 0.0 if hard else float(moon.get_meta(&"angular"))


## MOON_FAR, or `--moon-far=` (A/B in perf runs).
static func _moon_far(q: int) -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--moon-far="):
			return float(a.trim_prefix("--moon-far="))
	return MOON_FAR[q]


## The directional atlas and soft filter are global renderer state: set only when they change
## (a new atlas size reallocates it). Headless runs have no shadow maps to size.
static func _moon_maps(q: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	# 24 Nov lighting pass: High (Cinematic) takes a 2048 atlas for crisper contact edges and canopy shadows on the ground (+0.25 ms,
	# measured 9 Nov: +0.22-0.31); Low and Medium stay 1024 (the 9 Nov Windows drop was 2048 with an 86 m reach: the reach stays 44 m)
	var size: int = LightingQuality.moon_atlas() if q > 0 else OFF_ATLAS
	if size != _atlas:
		_atlas = size
		RenderingServer.directional_shadow_atlas_set_size(size, true)
	var f: int = MOON_FILTER[q]
	if f != _filter:
		_filter = f
		RenderingServer.directional_soft_shadow_filter_set_quality(f as RenderingServer.ShadowQuality)


## The positional atlas (the view's) and soft filter (global), set only when they change: a new size reallocates the atlas, a new
## filter is another set of pipelines, so both belong to the load and to a preset change, never to play.
static func _local_maps(moon: Node) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var t := LightingQuality.tier()
	var f: int = LOCAL_FILTER[t]
	if f != _local_filter:
		_local_filter = f
		RenderingServer.positional_soft_shadow_filter_set_quality(f as RenderingServer.ShadowQuality)
	var vp := moon.get_viewport() if moon.is_inside_tree() else null
	if vp != null and vp.positional_shadow_atlas_size != LOCAL_ATLAS[t]:
		vp.positional_shadow_atlas_size = LOCAL_ATLAS[t]


static func _brazier_of(light: Light3D) -> Brazier:
	var n: Node = light
	while n:
		if n is Brazier:
			return n as Brazier
		n = n.get_parent()
	return null


static func _under(node: Node, type_name: String) -> bool:
	var n := node
	while n:
		if n.get_class() == type_name or n.name == type_name:
			return true
		if type_name == "Player" and n is Player:
			return true
		n = n.get_parent()
	return false


## Lights the Realm modules add after the zone's first LightPolicy pass (lore windows and candles,
## camps, the rift). Their authored energy and range stay as they are (apply_illumination would
## rescale them); they get a distance fade so the clustered renderer can drop the far ones, and a
## shadowed omni/spot (two to six extra scene renders a frame) keeps its shadow only within
## REALM_SHADOW_FADE m and only on high world detail. Returns [lights, faded, shadows kept, shadows off].
const REALM_FADE_BEGIN := 46.0
const REALM_FADE_LEN := 10.0
const REALM_SHADOW_FADE := 18.0


## The Realm's own warm lights (camp and hearth fires, lanterns, braziers its modules light) take WARM_LIFT as the table's fires do (the
## ground's gain came down by it), once, and their haze is divided by it. The authored energy stays in `base`, so a flicker
## (Interiors.Flicker) moves about the lifted one. False for a cold light, or one that has been through the table already.
static func lift_warm(light: Light3D) -> bool:
	if light.light_color.r <= light.light_color.b * 1.25 or light.has_meta(&"base"):
		return false
	_base(light)
	light.light_energy *= WARM_LIFT
	light.light_volumetric_fog_energy /= WARM_LIFT
	return true


static func realm_pass(root: Node) -> Array:
	var faded := 0
	var kept := 0
	var off := 0
	var lights := root.find_children("*", "Light3D", true, false)
	for node in lights:
		var light := node as Light3D
		if light == null or light is DirectionalLight3D or _under(light, "Player"):
			continue
		if light.has_meta(&"light_class"):
			# classified by its builder (the Crossing's "prop" lanterns, the summit orb): keep it, but
			# a light with no fade at all is shaded out to the far plane
			if not light.distance_fade_enabled and light.get_meta(&"light_class") != &"moon":
				light.distance_fade_enabled = true
				light.distance_fade_begin = REALM_FADE_BEGIN
				light.distance_fade_length = REALM_FADE_LEN
				light.distance_fade_shadow = REALM_SHADOW_FADE
				faded += 1
			continue
		light.set_meta(&"light_class", &"realm")
		lift_warm(light)
		if not light.distance_fade_enabled:
			light.distance_fade_enabled = true
			light.distance_fade_begin = REALM_FADE_BEGIN
			light.distance_fade_length = REALM_FADE_LEN
			light.distance_fade_shadow = REALM_SHADOW_FADE
			faded += 1
		if light.shadow_enabled:
			light.set_meta(&"realm_shadow", true)
		if light.has_meta(&"realm_shadow"):
			light.shadow_enabled = Settings.shadow_quality > 1 and Settings.detail >= 2
			light.distance_fade_shadow = minf(light.distance_fade_shadow, REALM_SHADOW_FADE)
			if light.shadow_enabled:
				kept += 1
			else:
				off += 1
	# the zone's light cache (what apply_all walks on every Shadows or preset change) was taken before the Realm's lights existed:
	# hand it the full list this pass already walked (30 Nov, the visuals audit LL-17)
	if root is Zone:
		(root as Zone).set_cached_lights(lights)
	return [lights.size(), faded, kept, off]
