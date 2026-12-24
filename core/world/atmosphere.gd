class_name Atmosphere
extends RefCounted
## Shared lighting, fog, and culling. Traditional fog is far-depth only; volumetric
## carries the night colour. High aerial-perspective and ambient-inject turned the
## mid-ground grey. Visibility ranges for open scenes, occlusion for trunks/ruins,
## light distance fade so off-screen lamps drop.
##
## Image pipeline (zz/lane_a_bench: paired A/B windows, medians, --stress=2):
## - Volumetric froxels by tier since the 24 Nov AAA pass (LightingQuality.FOG_GRID: 24 x 12 / 48 x 32 / 96 x 64, the blur off on
##   High; set in _fog_grid). Only 24 x 12 is priced (0.23-0.35 ms at 4x pixels); the finer grids are unmeasured.
## - SSIL: +2.8 to +5.6 ms. SSAO quality Low (vs Very Low): +0.5 to +1.5 ms, no visible gain. Both off (Luke cut SSAO on 14 Nov;
##   docs/DECISIONS.md, 16 Nov: either one also brings the macOS depth pre-pass back). calm_ao.gd turns them on only with --calm-ao.
## - Viewport debanding: free, but the grade's grain already dithers; no banding to fix (grade on or off).


static func apply(root: Node, env: Environment, cam: Camera3D, moon: DirectionalLight3D, far_m: float, fog_light: Color, vol_albedo: Color, vol_emit: Color) -> void:
	var t0 := Time.get_ticks_usec()
	cam.near = 0.08
	cam.far = far_m
	_fog(env, fog_light, vol_albedo, vol_emit)
	_moon(moon, far_m)
	_fog_volumes(root)
	LightPolicy.apply_all(root, moon)
	_cull_geometry(root, far_m)
	_occluders(root)
	_aim_sky_moon(env, moon)
	_swirl_vortex(env)
	_thin_particles(root)
	SurfaceDetail.apply()
	apply_quality(env, cam)
	print("ATMOS apply %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))


static func _thin_particles(root: Node) -> void:
	for node in root.find_children("*", "GPUParticles3D", true, false):
		var p := node as GPUParticles3D
		var n := String(p.name).to_lower()
		if n.contains("flame"):
			continue
		var keep := 1.0
		if n.contains("rift") or n.contains("spirit"):
			keep = 0.22
		elif n.contains("ember") or n.contains("spore") or n.contains("firefly"):
			keep = 0.30
		elif n.contains("spark"):
			keep = 0.38
		elif p.amount > 80:
			keep = 0.35
		else:
			continue
		p.amount = maxi(int(round(float(p.amount) * keep)), 14)


static func apply_zone_settings(root: Node, env: Environment, cam: Camera3D, moon: DirectionalLight3D) -> void:
	set_fog(env, Settings.fog_enabled)
	apply_quality(env, cam)
	env.ssao_enabled = false                     # out of the game (Luke, 14 Nov): 0.6 ms of a fight frame, barely seen at night
	env.ssil_enabled = false                     # (and SSIL, +2.8-5.6 ms: either one also brings back the macOS depth pre-pass, DECISIONS.md 16 Nov)
	env.glow_enabled = Settings.glow_enabled
	LightPolicy.apply_all(root, moon)
	_flora_detail(root)


## The setting is the volumetric fog (the costly part). Plain distance fog is the night's depth
## and always stays on. (The Performance preset used to switch volumetric off behind the toggle's
## back; it now does it through the toggle, which the menu shows.)
static func set_fog(env: Environment, on: bool) -> void:
	env.fog_enabled = true
	env.volumetric_fog_enabled = on


const HAZE_TOP := 4.0            ## world y below which the ground haze thickens (Realm ground sits about 0)
const HAZE_DENSITY := 0.03
const FOG_BEGIN := 30.0          ## m; clear foreground, then layered depth (weather.gd OFF_BEGIN_* pulls mist/rain in)
const FOG_END := 470.0           ## (30 Nov: was 1000, then 520; see _fog)
const FOG_CURVE := 1.0           ## (30 Nov: was 0.48, then 0.8)
const FOG_LIGHT_ENERGY := 0.8    ## the depth haze's light and its share of the sky's radiance on a full moon's night (moon_course.gd _haze takes them down with the moon)
const FOG_AERIAL := 0.6
const FOG_SKY := 0.06            ## how much of the depth haze lies on the clear sky (24 Dec: was 0.18; see _fog)
const FOG_AIR := Color(0.32, 0.38, 0.52)   ## the depth haze's own light: moonlit air, silver-blue (30 Nov, VIS-6; was the dusk ink 0.28, 0.34, 0.52 at 0.28)
## How much of the froxel fog's veil the clear night's sky takes (weather.gd adds the rest, up to 1, as a weather's fog comes in).
## It was 1.0 from 26 Nov to 28 Nov: the veil was grey then (the fog's albedo read as white, night_air.gd) and grey land under a
## clear sky was worse than both grey. The veil is the night's dark blue again, and at 1.0 it only halved the stars and the sky's
## colour on the presets that have the fog (stills of the Realm, 28 Nov: the sky's brightest half-percent 0.27 against 0.42).
const VOL_SKY_AFFECT := 0.15
const VOL_DENSITY := 0.011       ## the froxel fog's own density at tier factor 1 (weather.gd's room and cave offsets are sized to it)
const AMBIENT_ENERGY := 0.11     ## the night's ambient (night_air.gd scales it by the weather's ambient_mul as an offset)


static func _fog(env: Environment, fog_light: Color, vol_albedo: Color, vol_emit: Color) -> void:
	env.fog_enabled = true
	# 30 Nov (the visuals audit, VIS-6: "distance has no value structure, the fog is the colour of the land"): the depth haze is a
	# moonlit air a step lighter and less saturated than the land, so ridges stack lighter with distance (a night's aerial
	# perspective). The fog's own light now takes 40 % of its colour (was 22 %: the sky's blue horizon band took the rest), in a
	# silver-blue instead of the dusk ink: the fog's colour comes out ~(0.13, 0.175, 0.32) away from the vortex, blue over red
	# 2.45 (was 3.2) and about 30 % lighter (the arithmetic: fix_08_visuals.md).
	env.fog_light_color = fog_light.lerp(FOG_AIR, 0.7)
	env.fog_light_energy = FOG_LIGHT_ENERGY
	env.fog_sun_scatter = 0.22                 # the moon side of the haze is the brighter
	# Depth fog, not exponential: the near ~40 m stays clear (roofs, trunks and the player read dark and
	# crisp), then haze builds with distance into near / mid / far layers. fog_density is the ceiling.
	# The weather's mist pulls fog_depth_begin in (weather.gd), as it used to add to the density.
	# (30 Nov: end 1000 -> 520 and curve 0.48 -> 0.8. The engine eases the ramp with a smoothstep, so 0.48 over 1000 m was 5 % at
	# 60 m, 12 % at 100 m, 40 % at 300 m and only 55 % at the 420 m far plane: a near-flat veil with nothing swallowed. Now 2 %, 9 %,
	# 58 % and 82 %: the near ground clearer, the far ridges layered. The froxel fog ends at 50 m, so the two no longer overlap.)
	# (24 Dec: end 520 -> 470, curve 0.8 -> 1.0, ceiling 0.9 -> 1.0. 18 % of the land still stood in the fog where the camera's far plane
	# cuts it, 420 m, so from a height the Realm ended in a hard line that crept over the hills as you walked. Now 4 % is left there and
	# the cut is a faint step in the haze; 100 m is 7 %, 200 m 33 % (as before), 300 m 67 % (was 58). far_fog.gdshaderinc holds the same numbers.)
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_density = 1.0
	env.fog_depth_begin = FOG_BEGIN
	env.fog_depth_end = FOG_END
	env.fog_depth_curve = FOG_CURVE
	env.fog_aerial_perspective = FOG_AERIAL   # far land takes the sky's horizon colour, which falls off with height (vortex.gdshader); 0.78 -> 0.6 (30 Nov)
	# (24 Dec: 0.18 -> 0.06) the engine lays the haze's moon lobe (fog_sun_scatter) over the sky too, a flat grey disc 45 degrees wide round
	# the moon, over the clouds in front of it as well, and a veil on the zenith. The sky shader draws its own halo and horizon haze,
	# which know about the clouds; the land's haze is as it was
	env.fog_sky_affect = FOG_SKY
	# ENS art pass (docs/enshrouded/art.md): low ground haze that pools in hollows (the fen, the
	# rift floor) and thins on high ground. Plain depth fog, so it costs nothing per froxel.
	env.fog_height = HAZE_TOP
	# 24 Nov lighting pass: the mist in the hollows and over water, a tier up (LightingQuality.GROUND_MIST; depth fog, free)
	env.fog_height_density = HAZE_DENSITY * LightingQuality.ground_mist()
	env.set_meta(&"mist_k", LightingQuality.ground_mist())
	env.volumetric_fog_enabled = true
	# ENS night: froxels catch moon shafts and window cones without orange soup at the tavern.
	env.volumetric_fog_density = VOL_DENSITY  # x LightingQuality.FOG_DENSITY_K by tier, in _fog_grid (the finer grid's tuning)
	env.set_meta(&"fog_k", 1.0)
	env.volumetric_fog_albedo = vol_albedo
	env.volumetric_fog_emission = vol_emit
	env.volumetric_fog_emission_energy = 0.07   # 24 Nov AAA pass (was 0.11): less glow from nowhere, more light from the moon and the fires
	env.volumetric_fog_anisotropy = 0.62      # 24 Nov lighting pass (was 0.55): light scatters forward, so the moon's beams through the canopy read and the haze toward the moon is brighter than away from it. Free (a fog parameter)
	env.volumetric_fog_length = 50.0
	env.volumetric_fog_detail_spread = 1.15
	# (the froxels' last slice veils all land past volumetric_fog_length alike; how much of that the sky takes: VOL_SKY_AFFECT)
	env.volumetric_fog_sky_affect = VOL_SKY_AFFECT
	env.volumetric_fog_ambient_inject = 0.06
	# COLOR ambient, not SKY: the vortex cubemap is lilac-navy and was greying every midtone.
	# Slightly lifted so moonlit ground still reads after warm lights were dialed down.
	# 24 Nov lighting pass (Luke: AAA lighting): the ambient takes a share from the sky (LightingQuality.SKY_AMBIENT), and the
	# radiance cubemap carries only a dark blue-violet tint overhead and a darker warm bounce below (vortex.gdshader, the
	# ambient bake: the horizon, which the fog reads, is untouched). Shaded roofs and ground read violet-blue, shaded undersides
	# and lower walls warm, the sides between. Energy kept at or under today's: an up-facing face took 0.0292 luminance from the
	# flat colour; now 0.4 x that plus 0.6 x 0.125 x (0.8 x the up tint + 0.2 x the horizon band) = 0.0262, walls and
	# undersides less (never brighter on average). Zero per-frame cost. Interiors.warm_ambient still takes the sky share to 0.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = AMBIENT_ENERGY  # 24 Nov AAA pass (was 0.125): the shade a step darker under the stronger moon key
	env.ambient_light_sky_contribution = LightingQuality.sky_ambient()
	env.ambient_light_color = Color(0.24, 0.22, 0.34)
	env.tonemap_exposure = 1.0
	# 24 Nov lighting pass: a filmic AgX contrast (was Godot's 1.25 default, left alone since the 14 Nov bench, where 1.5 darkened 10-15 % and
	# greyed the colour). 1.3 deepens the blacks a touch and holds the fires and windows as the top of the curve without
	# that loss; the grade's own S-curve (grade_material.tres) does the rest, so this stays small. Free.
	env.tonemap_agx_contrast = 1.3
	# (r35) no tonemap_white here: the night is AgX (environment.tres), which ignores it (white 1.0
	# against 6.5 moved nothing, exposure 2.0 moved YAVG 42 -> 70; zz/lane_a_bench env:). AgX has
	# its own tonemap_agx_white / _contrast, left at Godot's defaults: contrast 1.5 darkened the
	# frame 10-15 % and lowered saturation (duller), white 10 changed nothing that read.
	# Binding budget. A wider intensity or a lower threshold turns every flame into a fog bank.
	env.glow_intensity = 0.62
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.15
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	_glow_budget(env)


## The moon as the night's key light (13 Nov, the lighting pass). Luke preferred the survey stills, which had a second,
## steep white light over the moon: form, colour and a cast shadow on everything. The moon now does that work itself:
## it stands higher (46 deg, was 29: the ground and the roofs take the light, a shadow is about as long as the thing
## is tall), in the south-east (bearing 135 deg, was 55: on the way north to the rift the walls that face the camera
## are lit, where they were backlit silhouettes; looking back south-east the moon hangs over the land), and it is
## 3.75 times as strong (1.5, was 0.4) and bluer (it stays a cool light: warm on screen is still fire). The ambient,
## the grade and the glow are untouched, so shadow and unlit ground are as dark as they were, and a brazier's or the
## lantern's pool still reads warm against the blue. zz/light_pass: every value here A/B'd from fourteen views.
const MOON_ELEVATION := 46.0          ## degrees above the horizon
const MOON_BEARING := 135.0           ## where it stands: degrees east of north (north is -z)
const MOON_ENERGY := 1.12             ## darker (Luke, "darker moon"): the land is dark, the landmarks carry the night
                                      ## (24 Nov AAA night pass: 0.88 -> 1.12 with the fill cut from 0.48 to 0.22 and the ambient 0.125 -> 0.11,
                                      ## so the moon is the KEY: lit faces about 4:1 over shaded ones (was under 2:1), the shade darker than
                                      ## before, the lit side brighter. Forms read by value, not by outline (captures: lighting.md).)
                                      ## (24 Nov lighting pass: 1.05 still lit the meadow grass evenly teal and the henge's lit braziers read as two
                                      ## orange specks with no pool on the stones; a step darker so the fires carry their ground)
const MOON_COLOR := Color(0.76, 0.83, 1.0)   ## 24 Nov AAA pass (was 0.66, 0.78, 1.0): silver-blue, not cyan, so local colour (rust earth,
                                             ## moss, heather) survives in the moonlit faces; the blue lives in the shade and the fog
const MOON_FOG := 0.22                ## its share in the volumetric fog (0.62 at the old energy: the haze takes about twice the moonlight, not 3.75 times)


static func _moon(moon: DirectionalLight3D, far_m: float) -> void:
	# the sky's moon, the flare, the Star Crater's glints and the Thornwood's shafts all read this light's direction
	var el := deg_to_rad(MOON_ELEVATION)
	var b := deg_to_rad(MOON_BEARING)
	var to_moon := Vector3(sin(b) * cos(el), sin(el), -cos(b) * cos(el))
	moon.global_basis = Basis.looking_at(-to_moon, Vector3.UP)
	moon.light_color = MOON_COLOR
	moon.light_energy = MOON_ENERGY
	# 24 Nov lighting pass: the fog share by tier (LightingQuality.MOON_FOG_ENERGY: Medium 0.9, High 1.5 since the AAA pass), so the
	# beams through canopies and ruins show against the dark haze (MOON_FOG 0.22 when a tier has none). Free (fog parameter).
	moon.light_volumetric_fog_energy = LightingQuality.moon_fog(MOON_FOG)
	moon.light_angular_distance = 0.42
	moon.shadow_opacity = maxf(moon.shadow_opacity, 0.97)
	# the shadow map itself (atlas, splits, bias, range) is LightPolicy._moon's alone: it runs right
	# after this and again on every settings change (two copies here had drifted: fade 0.82 vs 0.78)
	moon.directional_shadow_max_distance = minf(moon.directional_shadow_max_distance, far_m * 0.5)
	_fill(moon)


## The night's fill (14 Nov, the visual pass): a weak, shadowless light from the moon's far side, low over the north-west.
## Looking south toward the moon every wall and trunk was a flat black cut-out (only the 0.125 ambient on it); this
## gives their faces form without lifting the shadows the moon casts (it casts none itself) or drawing a second moon.
const FILL_ENERGY := 0.22             ## (24 Nov: was 0.6, then 0.48; the AAA pass: 0.22, under a quarter of the moon. At 0.48 the moon's far side
                                      ## was lit to half the near side and every wall read flat; the fill only keeps a shaded face from black)
const FILL_COLOR := Color(0.432, 0.455, 0.589)  ## a neutral cool (30 Nov, the visuals audit VIS-2; was a deep blue-violet 0.44, 0.42, 0.92, one of
                                               ## nine things pushing the night blue): the shade keeps its own colour. The same luminance
                                               ## (0.46), so shaded faces keep the value the 24 Nov look-dev gave them; blue over red 1.36 (was 2.1)
const FILL_ELEVATION := 24.0


static func _fill(moon: DirectionalLight3D) -> void:
	var host := moon.get_parent()
	if host == null:
		return
	var f := host.get_node_or_null(^"NightFill") as DirectionalLight3D
	if f == null:
		f = DirectionalLight3D.new()
		f.name = "NightFill"
		f.set_meta(&"no_shadow", true)
		host.add_child(f)
	var el := deg_to_rad(FILL_ELEVATION)
	var b := deg_to_rad(MOON_BEARING + 180.0)
	var to_fill := Vector3(sin(b) * cos(el), sin(el), -cos(b) * cos(el))
	f.global_basis = Basis.looking_at(-to_fill, Vector3.UP)
	f.light_color = FILL_COLOR
	f.light_energy = FILL_ENERGY
	f.light_specular = 0.15
	f.light_volumetric_fog_energy = 0.0
	f.shadow_enabled = false
	f.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	f.light_cull_mask = moon.light_cull_mask


static func _fog_volumes(root: Node) -> void:
	for fv in root.find_children("*", "FogVolume", true, false):
		var mat: FogMaterial = fv.material as FogMaterial
		if mat == null:
			continue
		mat = mat.duplicate()
		fv.material = mat
		var fog_name := String(fv.name).to_lower()
		if fog_name.begins_with("shaft"):
			continue
		mat.edge_fade = maxf(mat.edge_fade, 0.55)
		if fog_name.contains("ground") or fog_name.contains("mist"):
			mat.density = minf(mat.density, 0.028)
			fv.position.y = 0.38
			var s: Vector3 = fv.size
			fv.size = Vector3(s.x, minf(s.y, 2.2), s.z)
		elif fog_name.contains("wood"):
			mat.density = minf(mat.density, 0.016)
		elif fog_name.contains("river") or fog_name.contains("water"):
			mat.density = minf(mat.density, 0.03)
		elif mat.density > 0.1:
			mat.density *= 0.65


## Tight halo only. The wide levels turned every flame into a fog bank.
static func _glow_budget(env: Environment) -> void:
	for i in 7:
		env.set_glow_level(i, i <= 1)


static func apply_quality(env: Environment, cam: Camera3D) -> void:
	env.ssr_enabled = Settings.ssr_enabled
	# 32 steps (was 4, set under the old marcher). The engine's SSR since 4.6 traces a depth pyramid, and at 4 steps the
	# ray ends a few pixels from where it starts: on a test floor (lavapipe, 27 Nov) 4 steps drew a sliver under each
	# box and the floor's mean brightness was the same as with SSR off; 24 steps gave 98% of what the engine's default 64
	# gives, 16 gave banded halves. Only where the player has reflections on (Cinematic, or the checkbox).
	env.ssr_max_steps = 32
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.2
	_glow_budget(env)
	_fog_grid(env)
	# the sky's share of the ambient is a tier row too (set at boot only until 27 Nov). Outdoors it is the row; in a room
	# Interiors.warm_ambient holds it under the fire's bounce and eases back to the row on the way out.
	if env.ambient_light_sky_contribution >= minf(LightingQuality.SKY_AMBIENT[0], LightingQuality.SKY_AMBIENT[2]) - 0.001:
		env.ambient_light_sky_contribution = LightingQuality.sky_ambient()
	var attrs := cam.attributes as CameraAttributesPractical
	if attrs == null:
		attrs = CameraAttributesPractical.new()
		cam.attributes = attrs
	# The sky is the far plane. Far blur smears the stars, so it stays off.
	attrs.dof_blur_far_enabled = false
	attrs.dof_blur_near_enabled = false
	_detail(cam)


## The froxel grid by tier (LightingQuality.FOG_GRID; global renderer state, set only when it changes) and the density that
## goes with it. The density is scaled by the ratio to the last tier's factor, so the weather's additive offsets on it stay.
static var _grid := Vector2i.ZERO
static var _filter_on := true                 ## the project's default (rendering/environment/volumetric_fog/use_filter)


static func _fog_grid(env: Environment) -> void:
	var g := LightingQuality.fog_grid()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fog-grid="):                     # A/B in look-dev and perf runs (memory only): --fog-grid=64x48
			g = Vector2i(int(a.trim_prefix("--fog-grid=").get_slice("x", 0)), int(a.trim_prefix("--fog-grid=").get_slice("x", 1)))
	if g != _grid and DisplayServer.get_name() != "headless":
		_grid = g
		RenderingServer.environment_set_volumetric_fog_volume_size(g.x, g.y)
	var flt := LightingQuality.fog_filter()
	if flt != _filter_on and DisplayServer.get_name() != "headless":
		_filter_on = flt
		RenderingServer.environment_set_volumetric_fog_filter_active(flt)
	var k := LightingQuality.fog_density_k()
	var was := float(env.get_meta(&"fog_k", 1.0))
	if not is_equal_approx(k, was):
		# the night's own share moves, as an amount: the weather and the night air keep theirs on this property as offsets
		# (weather.gd, night_air.gd) and take off exactly what they put on. Multiplying the sum scaled their share too, and
		# a preset changed in mist or in a room left the difference on the fog for the rest of the night.
		env.volumetric_fog_density += VOL_DENSITY * (k - was)
		env.set_meta(&"fog_k", k)
	# the ground mist's tier row, live as the fog's is (it was set at boot only: a preset changed in play kept the old mist)
	var gm := LightingQuality.ground_mist()
	var gm_was := float(env.get_meta(&"mist_k", gm))
	if not is_equal_approx(gm, gm_was):
		env.fog_height_density += HAZE_DENSITY * (gm - gm_was)
		env.set_meta(&"mist_k", gm)


## World detail (Settings.detail, set by the presets): how many pixels a mesh may lose before it
## drops a LOD level, and occlusion culling. Colours, fog and light values are untouched.
const LOD_THRESHOLD := [4.0, 1.6, 1.0]        ## pixels; Godot's default is 1.0
## Texture sharpness at a slant (24 Dec): roads, paving and the ground seen along their length. The viewport's anisotropy sat at the
## engine's 4x on every preset; the ground and stone shaders all ask for anisotropic sampling. A sampler setting: no compile, no memory.
const ANISO := [Viewport.ANISOTROPY_4X, Viewport.ANISOTROPY_8X, Viewport.ANISOTROPY_16X]


static func _detail(cam: Camera3D) -> void:
	var vp := cam.get_viewport() if cam and cam.is_inside_tree() else null
	if vp == null:
		return
	var d := clampi(Settings.detail, 0, 2)
	vp.mesh_lod_threshold = LOD_THRESHOLD[d]
	vp.anisotropic_filtering_level = ANISO[d]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lod-k="):
			vp.mesh_lod_threshold *= float(a.trim_prefix("--lod-k="))     # A/B in perf runs (measurement only)
	vp.use_occlusion_culling = not ("--no-occlusion" in OS.get_cmdline_user_args())


## Undergrowth density and ranges follow the detail level (realm_flora.gd apply_detail).
static func _flora_detail(root: Node) -> void:
	var flora: Node = root.get_node_or_null("RealmFlora") if root else null
	if flora:
		(load("res://core/world/realm/realm_flora.gd") as GDScript).call("apply_detail", flora, clampi(Settings.detail, 0, 2))


const FIRE_RANGE := 240.0          ## a whole fire's one visibility range


static func _cull_geometry(root: Node, far_m: float) -> void:
	for gi in root.find_children("*", "GeometryInstance3D", true, false):
		if _under_player(gi) or _under_enemy(gi):
			continue
		var n := String(gi.name).to_lower()
		# a fire keeps bowl, legs and flame as far as its light carries: cut at 45 m its glow hung in the air
		if _under_brazier(gi):
			if gi.visibility_range_end <= 0.01 and not gi is GPUParticles3D:
				gi.visibility_range_end = FIRE_RANGE
			continue
		# Visibility range is distance to the *node origin*, not the mesh. The
		# stair is one ArrayMesh at (0,0,0) that runs 75 m to the summit — a
		# 57 m fade hid the treads underfoot, then one step toward origin
		# brought the whole flight back. Same trap as ForestFloor / lava.
		if gi.is_in_group(Groups.CULL_SKIP) or _named_under(gi, "Lava"):
			continue
		if gi.is_in_group(Groups.CULL_SPAN) or _is_span_mesh(gi, n):
			if not gi.is_in_group(Groups.CULL_SPAN):
				gi.add_to_group(Groups.CULL_SPAN)
			_pin_span(gi)
			continue
		if _skips_range(n):
			gi.add_to_group(Groups.CULL_SKIP)
			continue
		var end := 0.0
		var margin := 6.0
		var cull := 0.0
		if gi.is_in_group(Groups.CULL_FOLIAGE) or n.begins_with("spore") or n.begins_with("cap") or n.begins_with("night") or n.begins_with("pebble") or n.begins_with("fern") or n.begins_with("grass"):
			gi.add_to_group(Groups.CULL_FOLIAGE)
			end = 32.0
			margin = 10.0
			cull = 8.0
			if n.begins_with("spore"):
				end = 24.0
			elif n.begins_with("pebble"):
				end = 28.0
				margin = 8.0
		elif gi is GPUParticles3D:
			end = 22.0
			margin = 6.0
		elif gi.visibility_range_end > 0.01:
			end = minf(gi.visibility_range_end, far_m * 0.62)
			margin = maxf(gi.visibility_range_end_margin, 6.0)
		else:
			end = far_m * 0.55
			margin = 8.0
		gi.visibility_range_end = end
		gi.visibility_range_end_margin = margin
		gi.visibility_range_fade_mode = (
			GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED if end <= 0.01
			else GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		)
		if cull > 0.0:
			gi.extra_cull_margin = maxf(gi.extra_cull_margin, cull)
	_pin_named_spans(root)


static func _skips_range(n: String) -> bool:
	const SKIP := [
		"terrain", "water", "river", "glass", "mirror", "nave", "window",
		"masonry", "starburst", "flare", "flame", "fire", "coals", "lava", "ember",
	]
	for key in SKIP:
		if n.contains(key):
			return true
	return false


## Walkable / unique world meshes sit at the zone origin with vertices tens of
## metres away. A visibility_range on those is a close-range vanish.
static func _is_span_mesh(gi: GeometryInstance3D, n: String) -> bool:
	const KEEP := [
		"stair", "sanctuary", "ruin", "boulder", "bridge", "dock",
		"walk", "approach", "path", "deck", "arch", "gate", "column",
		"pillar", "wall", "canopy", "leaf", "trunk", "bark", "tree",
		"haven", "grotto", "cave", "tablet", "lore", "forest",
		"tavern", "keg", "dwarf", "landmark", "cairn", "watch",
	]
	for key in KEEP:
		if n.contains(key):
			return true
	var mi := gi as MeshInstance3D
	if mi != null and mi.mesh != null:
		if mi.mesh.get_aabb().size.length() > 22.0:
			return true
	return false


static func _pin_span(gi: GeometryInstance3D) -> void:
	gi.visibility_range_end = 0.0
	gi.visibility_range_end_margin = 0.0
	gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	gi.extra_cull_margin = maxf(gi.extra_cull_margin, 40.0)
	gi.ignore_occlusion_culling = true
	var mi := gi as MeshInstance3D
	if mi != null and mi.mesh != null and mi.custom_aabb.size.length() < 1.0:
		mi.custom_aabb = mi.mesh.get_aabb().grow(8.0)


static func _pin_named_spans(root: Node) -> void:
	for mesh_name in ["Terrain", "TerrainHeart"]:
		var mi := root.find_child(mesh_name, true, false) as MeshInstance3D
		if mi == null:
			continue
		_pin_span(mi)


static func _occluders(root: Node) -> void:
	if root.get_node_or_null("Occluders") != null:
		return
	var group := Node3D.new()
	group.name = "Occluders"
	root.add_child(group)
	for col in root.find_children("*", "CollisionShape3D", true, false):
		# Only trunks. Architecture boxes ate the stair when you stood on it,
		# and spawning an occluder per rock is more raster work than it saves.
		if not col.is_in_group(Groups.OCCLUDER_TRUNK) and not String(col.name).begins_with("Trunk"):
			continue
		if not col.is_in_group(Groups.OCCLUDER_TRUNK):
			col.add_to_group(Groups.OCCLUDER_TRUNK)
		if _under_player(col) or _skip_occluder(col):
			continue
		var shape: Shape3D = (col as CollisionShape3D).shape
		if shape == null:
			continue
		var size := Vector3.ZERO
		if shape is BoxShape3D:
			size = (shape as BoxShape3D).size
		elif shape is CylinderShape3D:
			var c := shape as CylinderShape3D
			size = Vector3(c.radius * 1.7, c.height, c.radius * 1.7)
		elif shape is CapsuleShape3D:
			var k := shape as CapsuleShape3D
			size = Vector3(k.radius * 1.7, k.height, k.radius * 1.7)
		else:
			continue
		if size.x > 14.0 or size.y > 16.0 or size.z > 14.0:
			continue
		if size.x < 0.35 or size.y < 0.8:
			continue
		var occ := OccluderInstance3D.new()
		var box := BoxOccluder3D.new()
		box.size = size
		occ.occluder = box
		group.add_child(occ)
		occ.global_transform = (col as CollisionShape3D).global_transform


# --- occlusion culling (r22) ----------------------------------------------------------------------
## The viewport's occlusion culling is switched on in apply_quality (it was never on: the old trunk
## occluders did nothing). Occluders must sit *inside* what they stand for, or things behind an
## occluder vanish while the real surface would have shown them; everything below is built shrunk.

const OCC_SHRINK := 0.07          ## OssKit bevels every arris by up to 4.5 cm: stay inside that
const OCC_MIN_FACE := 1.2         ## a kit box must be at least this wide and tall to occlude
const OCC_MIN_THICK := 0.14


## Builders' solid boxes (OssKit.commit hands them over): one ArrayOccluder3D per kit commit, in the
## parent's space, from the boxes big enough to hide something (walls, piers, floors, towers).
## Thin rails, bars and trim stay out. Returns how many boxes went in.
static func kit_occluder(parent: Node3D, solids: Array) -> int:
	if parent == null or solids.is_empty() or "--no-occluders" in OS.get_cmdline_user_args():
		return 0
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	for sb: Array in solids:
		var c: Vector3 = sb[0]
		var b: Basis = sb[1]
		var h: Vector3 = (sb[2] as Vector3).abs()
		var dims := [h.x * 2.0, h.y * 2.0, h.z * 2.0]
		dims.sort()
		if dims[0] < OCC_MIN_THICK or dims[1] < OCC_MIN_FACE:
			continue
		h = (h - Vector3.ONE * OCC_SHRINK).max(Vector3.ONE * 0.02)
		var base := verts.size()
		for k in 8:
			verts.append(c + b.x * (h.x if k & 1 else -h.x) + b.y * (h.y if k & 2 else -h.y) + b.z * (h.z if k & 4 else -h.z))
		for f: Array in _BOX_TRIS:
			idx.append(base + int(f[0]))
			idx.append(base + int(f[1]))
			idx.append(base + int(f[2]))
	if idx.is_empty():
		return 0
	var occ := OccluderInstance3D.new()
	occ.name = "KitOccluder"
	var ao := ArrayOccluder3D.new()
	ao.set_arrays(verts, idx)
	occ.occluder = ao
	parent.add_child(occ)
	return verts.size() / 8


const _BOX_TRIS := [[0, 1, 3], [0, 3, 2], [4, 6, 7], [4, 7, 5], [0, 4, 5], [0, 5, 1],
	[2, 3, 7], [2, 7, 6], [0, 2, 6], [0, 6, 4], [1, 5, 7], [1, 7, 3]]


## After the Realm is built (PerfWatch calls this once `realm_done` is set; skipped headless):
## flora detail, LightPolicy.realm_pass, _realm_render_pass (below, spread over frames) and the
## terrain as an occluder. Hills hide whole tree chunks behind them in the Thornwood and on the crags. Built at
## 4 m from the final terrain grid (after TerrainStamp), each vertex lowered to the lowest ground in
## its 4 m neighbourhood (so every occluder triangle stays under the real surface) and a little
## more; the Ossuary (a crypt under the ground) and its fen cut are left out.
static func post_build(root: Node) -> void:
	if root == null or root.has_meta("post_built") or DisplayServer.get_name() == "headless":
		return                                      # nothing is drawn headless: tests keep the built tree
	root.set_meta("post_built", true)
	var t := Time.get_ticks_usec()
	var tris := _terrain_occluder(root)
	var t_occ := Time.get_ticks_usec() - t
	_flora_detail(root)
	var lp: Array = LightPolicy.realm_pass(root)
	print("ATMOS realm lights %d: %d given a distance fade, shadows kept %d, off %d" % lp)
	root.set_meta("post_ready", true)               # the loading screen goes on to its tour; the passes below run beside it
	_mem_line("before the render pass")
	var st: Vector4i = await _realm_render_pass(root)
	if not is_instance_valid(root):
		return
	print("ATMOS post-build: terrain occluder %d triangles (%.1f ms); %d spread meshes -> %d chunks; %d tiny shadow casters off; %d particle ranges; %.1f ms over %d frames" % [
		tris, t_occ / 1000.0, st.x, st.y, st.z, st.w, (Time.get_ticks_usec() - t) / 1000.0, _pass_frames])
	# static props merged into fewer draws, nothing seen changing (core/util/mesh_merge.gd): the frame is bound by
	# the main thread's culling and draw encoding, ~1 us a draw in each pass
	if not ("--no-merge" in OS.get_cmdline_user_args()):
		var tm := Time.get_ticks_usec()
		var roots := merge_roots(root)
		PostCache.begin(root, roots)                        # (the passes' stored results: core/world/post_cache.gd)
		var mg: Vector2i = await MeshMerge.merge_world(root, roots)
		if not is_instance_valid(root):
			return
		print("ATMOS merged %d static meshes into %d (%.1f ms)" % [mg.x, mg.y, (Time.get_ticks_usec() - tm) / 1000.0])
		_mem_line("after the mesh merge")
		tm = Time.get_ticks_usec()
		# the batches of one prop, cell by cell, the same way (not the secrets' sites: they move their pieces from lambdas)
		var mb: Vector2i = await MultiMeshMerge.merge(root, roots.filter(func(r: String) -> bool: return r != "Secrets"))
		if not is_instance_valid(root):
			return
		print("ATMOS merged %d static MultiMeshes into %d (%.1f ms)" % [mb.x, mb.y, (Time.get_ticks_usec() - tm) / 1000.0])
		_mem_line("after the MultiMesh merge")
	# what nothing moves, hides or finds again drawn without its node (core/world/static_draws.gd): the merged meshes too
	if not ("--no-static-draws" in OS.get_cmdline_user_args()):
		var ts := Time.get_ticks_usec()
		var sd: Vector3i = await StaticDraws.convert_world(root)
		if not is_instance_valid(root):
			return
		print("ATMOS static draws: %d meshes drawn without their nodes under %d holders, %d emptied containers freed (%.1f ms)" % [
			sd.x, sd.y, sd.z, (Time.get_ticks_usec() - ts) / 1000.0])
		_mem_line("after the static draws")
	# the scenery's still looping particles stop their per-frame notifications: nothing of them moves (particle_still.gd)
	PostCache.finish()
	print("ATMOS particle still: %d looping systems without per-frame notifications" % ParticleStill.apply(root))
	root.set_meta("post_done", true)                # the loading screen waits for this


## `--load-mem`: one line of the process heap and the renderer's buffer, texture and video memory (MB) at a stage of the post-build.
static func _mem_line(stage: String) -> void:
	if not ("--load-mem" in OS.get_cmdline_user_args()):
		return
	print("ATMOS_OBJ %s: %d objects, %d nodes (%d orphans), %d resources" % [stage, int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))])
	print("ATMOS_MEM %s: heap %d MB (peak %d), render buffers %d MB, textures %d MB, video %d MB at %.1f s" % [stage, OS.get_static_memory_usage() >> 20,
		OS.get_static_memory_peak_usage() >> 20, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)) >> 20,
		int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) >> 20,
		int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) >> 20, Time.get_ticks_msec() * 0.001])


const MeshMerge := preload("res://core/util/mesh_merge.gd")
const PostCache := preload("res://core/world/post_cache.gd")
const ParticleStill := preload("res://core/world/particle_still.gd")
const MultiMeshMerge := preload("res://core/util/multimesh_merge.gd")
const MERGE_ROOTS := ["RealmPois", "RealmRift", "RealmLore", "ThornHenge", "SummitAltar", "Area_ossuary", "Secrets",
	"RealmWayfinding", "SiteDress", "Zone", "Lamps", "Gathering", "Progression", "LavaWorks", "HollowLantern"]
## Top-level parts the merge leaves alone: the flora (its own batches), the living (they walk), the player, the UI.
const MERGE_SKIP := {&"RealmFlora": true, &"Wildlife": true, &"Village": true, &"Wayfarers": true, &"NightLife": true,
	&"Watches": true, &"Encounters": true, &"BoltPool": true, &"Player": true, &"Stables": true, &"Folk": true, &"CampDress": true}


## MERGE_ROOTS and every other scenery part of the night (the wonders' kits, the halls, the towers, the caves and docks
## the later rounds added beside the roots: the CPU pass of 21 Nov found them one draw a piece): a part with no script
## that is exactly a Node3D (a host a builder made; not a creature, a mount or a pickup). The merge's own rules (held,
## animated, grouped, scripted, hidden: left as they are) keep anything that moves.
static func merge_roots(root: Node) -> Array:
	var out: Array = MERGE_ROOTS.duplicate()
	for c in root.get_children():
		if c.get_class() == "Node3D" and c.get_script() == null and not MERGE_SKIP.has(c.name) and not String(c.name) in out:
			out.append(String(c.name))
	return out
static var _pass_frames := 0
const PASS_BUDGET_US := 2000        ## per frame in play
const PASS_COVER_US := 24000        ## ... under the loading screen (it runs beside the warm-up tour there)


## One pass over what the Realm modules built (they run after Atmosphere.apply, so _cull_geometry
## never saw them):
##  - MultiMeshes spread over more than SPREAD_M are split into cells (MeshChunks.split_multimesh):
##    per-cell LOD and frustum culling, and a visibility range measured from each cell
##  - meshes smaller than TINY_SHADOW_M stop casting moon shadows (candles, bones, pebbles: a few
##    pixels of shadow, a full draw in every shadow split each)
##  - particles get a visibility range (GPU particles are simulated only while visible), except
##    flames, lava, embers and the other always-seen kinds
const SPREAD_M := 48.0
const TINY_SHADOW_M := 0.45
const PARTICLE_END := 48.0


## A heavy mesh spanning more than SPREAD_M with no chunking yet (whether it has LODs the renderer answers: _realm_render_pass).
static func _span_heavy(mi: MeshInstance3D) -> bool:
	if mi.mesh == null or not mi.visible or mi.has_meta("chunked") or mi.mesh.get_surface_count() == 0:
		return false
	if String(mi.name).begins_with("Terrain") or mi.is_in_group(Groups.CULL_SPAN) or _skips_range(String(mi.name).to_lower()):
		return false
	var box := mi.global_transform * mi.mesh.get_aabb()
	if maxf(box.size.x, box.size.z) < SPREAD_M:
		return false
	var am := mi.mesh as ArrayMesh
	if am == null:
		return false
	var tris := 0
	for si in am.get_surface_count():
		var n := am.surface_get_array_index_len(si)
		tris += (n if n > 0 else am.surface_get_array_len(si)) / 3
	return tris >= 4000


## What the pass asks the renderer, in one call on the render thread (core/util/render_read.gd): each MultiMesh's box and
## its buffer (whole when it spreads, else its first transform; none when the builder kept a cpu_buffer), and each heavy
## mesh's LODs and, without them, its surfaces' arrays. Asked one by one from the main thread these waited for the
## renderer every time it ran on its own thread (1149 box reads, 243 transforms, 30 buffers, 234 surfaces in one tour).
static func _pass_reads(mm_asks: Array, mesh_asks: Array) -> Array:
	var mm_out: Array = []
	for a: Array in mm_asks:
		var r: RID = a[0]
		var box := RenderingServer.multimesh_get_aabb(r)
		var buf := PackedFloat32Array()
		if not bool(a[2]) and int(a[1]) > 0:
			buf = RenderingServer.multimesh_get_buffer(r)
			if not (maxf(box.size.x, box.size.z) > SPREAD_M and int(a[1]) >= 8):
				buf = buf.slice(0, 12)
		mm_out.append([box, buf])
	var mesh_out: Array = []
	for a: Array in mesh_asks:
		var r: RID = a[0]
		var lods := (RenderingServer.mesh_get_surface(r, 0).get("lods", []) as Array).size() > 0
		var arrays: Array = []
		if not lods:
			for si in int(a[1]):
				arrays.append(RenderingServer.mesh_surface_get_arrays(r, si))
		mesh_out.append([lods, arrays])
	return [mm_out, mesh_out]


static func _pass_budget(tree: SceneTree) -> int:
	return PASS_COVER_US if tree.get_first_node_in_group(&"loading_screen") != null else PASS_BUDGET_US


static func _realm_render_pass(root: Node) -> Vector4i:
	var split := 0
	var cells := 0
	var shadows := 0
	var parts := 0
	var skip_flora := root.get_node_or_null("RealmFlora")
	var tree := root.get_tree()
	var slice := Time.get_ticks_usec()
	_pass_frames = 1
	var mms: Array = []                  # [MultiMeshInstance3D, its cpu_buffer or null]: box and transforms from the renderer
	var heavy: Array = []                # MeshInstance3D spread and heavy: LODs and arrays from the renderer
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		if Time.get_ticks_usec() - slice > _pass_budget(tree):
			await tree.process_frame
			slice = Time.get_ticks_usec()
			_pass_frames += 1
		if not is_instance_valid(n):
			continue
		var gi := n as GeometryInstance3D
		if _under_player(gi) or _under_enemy(gi) or (skip_flora and skip_flora.is_ancestor_of(gi)):
			continue
		if gi is GPUParticles3D:
			var gp := gi as GPUParticles3D
			if gp.visibility_range_end <= 0.0 and not _skips_range(String(gp.name).to_lower()) and not _named_under(gp, "Lava"):
				gp.visibility_range_end = PARTICLE_END
				gp.visibility_range_end_margin = 8.0
				gp.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
				parts += 1
			continue
		var mmi := gi as MultiMeshInstance3D
		if mmi != null:
			if mmi.multimesh != null and mmi.visible and not mmi.has_meta("chunked"):
				mms.append([mmi, mmi.multimesh.get_meta("cpu_buffer") if mmi.multimesh.has_meta("cpu_buffer") else null])
		elif gi is MeshInstance3D:
			var mi := gi as MeshInstance3D
			if _span_heavy(mi):
				heavy.append(mi)
			else:
				shadows += _mesh_pass(mi)
	# the renderer's part, one call (a frame later with the render thread, at once without it)
	mms = mms.filter(func(e: Array) -> bool: return is_instance_valid(e[0]) and (e[0] as MultiMeshInstance3D).multimesh != null)
	heavy = heavy.filter(func(mi: Variant) -> bool: return is_instance_valid(mi) and (mi as MeshInstance3D).mesh != null)
	var mm_asks: Array = []
	for e: Array in mms:
		var mm := (e[0] as MultiMeshInstance3D).multimesh
		mm_asks.append([mm.get_rid(), mm.instance_count, e[1] != null])
	var mesh_asks: Array = []
	for mi: MeshInstance3D in heavy:
		mesh_asks.append([mi.mesh.get_rid(), mi.mesh.get_surface_count()])
	var got: Variant = await RenderRead.run(tree, func() -> Array: return _pass_reads(mm_asks, mesh_asks))
	if not (got is Array) or not is_instance_valid(root):
		return Vector4i(split, cells, shadows, parts)
	var mm_got: Array = (got as Array)[0]
	var mesh_got: Array = (got as Array)[1]
	slice = Time.get_ticks_usec()
	for k in mms.size():
		if Time.get_ticks_usec() - slice > _pass_budget(tree):
			await tree.process_frame
			slice = Time.get_ticks_usec()
			_pass_frames += 1
		var held: Variant = mms[k][0]
		if not is_instance_valid(held):
			continue                                 # (freed while the renderer answered)
		var mmi := held as MultiMeshInstance3D
		if mmi.multimesh == null or mmi.has_meta("chunked"):
			continue
		var mm := mmi.multimesh
		var box: AABB = mm_got[k][0]
		var buf: PackedFloat32Array = mms[k][1] if mms[k][1] != null else mm_got[k][1]
		if maxf(box.size.x, box.size.z) > SPREAD_M and mm.instance_count >= 8:
			var made := MeshChunks.split_multimesh(mmi, MeshChunks.CELL, 0.0, buf)
			if made > 0:
				split += 1
				cells += made
				continue
		if mm.mesh != null and mmi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			var sz := mm.mesh.get_aabb().size
			var sc := mmi.global_basis.get_scale()
			if mm.instance_count > 0 and DisplayServer.get_name() != "headless" and mm.transform_format == MultiMesh.TRANSFORM_3D and buf.size() >= 12:
				sc *= Basis(Vector3(buf[0], buf[4], buf[8]), Vector3(buf[1], buf[5], buf[9]), Vector3(buf[2], buf[6], buf[10])).get_scale()
			if maxf(sz.x * sc.x, maxf(sz.y * sc.y, sz.z * sc.z)) < TINY_SHADOW_M:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				shadows += 1
	for k in heavy.size():
		if Time.get_ticks_usec() - slice > _pass_budget(tree):
			await tree.process_frame
			slice = Time.get_ticks_usec()
			_pass_frames += 1
		var held: Variant = heavy[k]
		if not is_instance_valid(held):
			continue
		var mi := held as MeshInstance3D
		if mi.mesh == null or mi.has_meta("chunked"):
			continue
		if not bool(mesh_got[k][0]) and (mesh_got[k][1] as Array).size() == mi.mesh.get_surface_count():
			# one mesh over a whole village or road: never culled, never LOD'd, in every shadow
			# split. 24 m chunks with LODs (cached on disk by content), like the Crossing's.
			var leafy := String(mi.name).to_lower().contains("leaf") or String(mi.name).to_lower().contains("card")
			var made := MeshChunks.split(mi, not leafy, mesh_got[k][1])
			if made > 0:
				split += 1
				cells += made
				continue
		shadows += _mesh_pass(mi)
	# the chunks split_multimesh added are new nodes: they inherit the original's settings
	return Vector4i(split, cells, shadows, parts)


## A plain mesh's part of the pass: its far-detail range and the tiny-shadow rule. 1 when its shadow went off.
static func _mesh_pass(mi: MeshInstance3D) -> int:
	if mi.mesh == null:
		return 0
	# far detail: what the Realm built ends by its size with a dither fade (landmarks never end);
	# the camera sees FarDetail.VIEW_FAR now. Only meshes whose node origin is near the mesh (the
	# range is measured to the origin, and a baked-in-world-coordinates mesh sits far from it).
	if mi.visible:
		var ab := mi.mesh.get_aabb()
		var gs := mi.global_basis.get_scale()
		var ext := maxf(ab.size.x * gs.x, maxf(ab.size.y * gs.y, ab.size.z * gs.z))
		if ab.get_center().length() <= maxf(ext, 3.0) + 1.0:
			FarDetail.generic_range(mi, ext)
	if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		var sz := mi.mesh.get_aabb().size
		var sc := mi.global_basis.get_scale()
		if maxf(sz.x * sc.x, maxf(sz.y * sc.y, sz.z * sc.z)) < TINY_SHADOW_M:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			return 1
	return 0


static func _terrain_occluder(root: Node) -> int:
	if "--no-occluders" in OS.get_cmdline_user_args():
		return 0
	var terrain := root.get_node_or_null("Zone/Terrain") as MeshInstance3D
	if terrain == null or terrain.mesh == null or terrain.get_node_or_null("TerrainOccluder") != null:
		return 0
	var verts: PackedVector3Array = terrain.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	# the Realm terrain is a regular grid: find its row length from the first row's x
	var nx := 1
	while nx < verts.size() and is_equal_approx(verts[nx].z, verts[0].z):
		nx += 1
	if nx < 3 or verts.size() % nx != 0:
		return 0
	var nz := verts.size() / nx
	const S := 2                                   # 2 m grid -> 4 m occluder grid
	const DROP := 0.35
	var ob := RealmLayout.OSSUARY
	var skip := Rect2(ob.position.x - 10.0, ob.position.z - 8.0, ob.size.x + 20.0, ob.size.z + 16.0)
	var cx := (nx - 1) / S + 1
	var cz := (nz - 1) / S + 1
	var ov := PackedVector3Array()
	ov.resize(cx * cz)
	var keep := PackedByteArray()
	keep.resize(cx * cz)
	for j in cz:
		for i in cx:
			var fi := mini(i * S, nx - 1)
			var fj := mini(j * S, nz - 1)
			var lo := INF
			for dj in range(-S, S + 1):
				for di in range(-S, S + 1):
					var a := clampi(fi + di, 0, nx - 1)
					var b := clampi(fj + dj, 0, nz - 1)
					lo = minf(lo, verts[b * nx + a].y)
			var v := verts[fj * nx + fi]
			ov[j * cx + i] = Vector3(v.x, lo - DROP, v.z)
			keep[j * cx + i] = 0 if skip.has_point(Vector2(v.x, v.z)) or _by_mouth(Vector2(v.x, v.z)) else 1
	var idx := PackedInt32Array()
	for j in cz - 1:
		for i in cx - 1:
			var a := j * cx + i
			var b := a + 1
			var c := a + cx
			var d := c + 1
			if keep[a] == 0 or keep[b] == 0 or keep[c] == 0 or keep[d] == 0:
				continue
			idx.append_array(PackedInt32Array([a, b, c, b, d, c]))
	var occ := OccluderInstance3D.new()
	occ.name = "TerrainOccluder"
	var ao := ArrayOccluder3D.new()
	ao.set_arrays(ov, idx)
	occ.occluder = ao
	terrain.add_child(occ)
	return idx.size() / 3


## Within MOUTH_CLEAR m of a cave's or hall's mouth (TerrainStamp.punched)? (TA7, 2 Dec: an occluder vertex takes the lowest land
## of its 4 m round, so by a mouth it sank to the stair's cut and its quads lay across the doorway and the first room at head height:
## from the stair the next chamber was culled and the sky showed through a "hole" in the back wall.) The occluder leaves them out.
const MOUTH_CLEAR := 8.0
static func _by_mouth(q: Vector2) -> bool:
	for r: Rect2 in TerrainStamp.punched:
		if r.grow(MOUTH_CLEAR).has_point(q):
			return true
	return false


static func _skip_occluder(n: Node) -> bool:
	var p := n
	while p:
		if p is Brazier:
			return true
		var nm := String(p.name)
		if nm in ["Bridge", "Dock", "Braziers", "Flame", "Walk", "Approach", "Stair", "StairBody", "Sanctuary", "SanctuaryBody", "Ruins", "RuinsBody", "Terrain", "TerrainBody", "Boulders", "BouldersBody"]:
			return true
		p = p.get_parent()
	return false


static func _named_under(n: Node, ancestor: String) -> bool:
	var p := n
	while p:
		if String(p.name) == ancestor:
			return true
		p = p.get_parent()
	return false


static func _under_player(n: Node) -> bool:
	var p := n
	while p:
		if p.is_in_group(Groups.PLAYER) or p.has_method("hollow"):
			return true
		p = p.get_parent()
	return false


static func _under_brazier(n: Node) -> bool:
	var p := n
	while p:
		if p is Brazier:
			return true
		p = p.get_parent()
	return false


static func _under_enemy(n: Node) -> bool:
	var p := n
	while p:
		if p.is_in_group(Groups.ENEMY):
			return true
		p = p.get_parent()
	return false


static func _swirl_vortex(env: Environment) -> void:
	if env == null or env.sky == null:
		return
	var mat := env.sky.sky_material as ShaderMaterial
	if mat == null or mat.shader == null:
		return
	if not String(mat.shader.resource_path).ends_with("vortex.gdshader"):
		return
	# Radiance cubemap is TIME-less (vortex.gdshader AT_CUBEMAP_PASS). REALTIME re-rendered
	# six identical faces every frame; QUALITY bakes once and on property change, all in one frame.
	# INCREMENTAL (21 Nov): the same quality, a re-bake spread over several frames. The Living Night's moon_dir still
	# changes every ten seconds or so, and a one-frame bake there was a missed frame.
	env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky.radiance_size = Sky.RADIANCE_SIZE_256


static func _aim_sky_moon(env: Environment, moon: DirectionalLight3D) -> void:
	if env == null or env.sky == null or moon == null:
		return
	var mat := env.sky.sky_material as ShaderMaterial
	if mat == null:
		return
	mat.set_shader_parameter("moon_dir", moon.global_basis.z)
