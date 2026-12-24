extends Node
## THE NIGHT'S AIR AND SKY LIGHT (24 Nov AAA night pass; docs/world_aaa/lighting.md "The AAA night", weather_lighting.md). Attached by the
## LightDirector. Three parts, each a LightingQuality row:
##   1 CANOPY HAZE: moon shafts through the trees. The beams are the moon's own shadow map in the froxel fog (Hillaire, Frostbite 2015;
##     Wronski, AC4 2014): the canopy's real gaps, moving as its leaves move in the wind. What this adds is AIR for them to show in, only
##     where trees stand: one box FogVolume (canopy_haze.gdshader) follows the camera, its density eased by how many trees stand within
##     FOREST_R m (a 16 m grid of every TreeBody and FloraBody shape's position, counted twice a second), its noise drifting on the wind. Open land stays
##     clear. Mist and drizzle thicken it; the weather's shaft_mul scales it.
##   2 CLOUD SHADOWS: a shadow-only quad high over the camera, its holes cut by drifting world noise (cloud_shadow.gdshader): moonlight and
##     shadow sweep across the land and through the fog with the weather's cloud cover, speed and direction (RDR2's cloud map, Ghost of
##     Yotei's light-space cloud shadows). Within the moon's shadow reach (LightPolicy.MOON_FAR), which is where the eye is. The noise
##     is fixed to a reference height (CLOUD_REF_Y), not the quad's: the shadows on the ground stay put as the camera climbs.
##   4 THE MOON'S LENS FLARE (world/post/lens_flare.gdshader): halo, starburst, ghosts and a streak, occluded by depth round the moon,
##     scaled by the moon's light now (an eclipse or a storm takes it). LightingQuality.FLARE: off / halo / full.
##   3 THE WEATHER'S LIGHT: WxState.light (core/weather/wx_state.gd, the weather intensity agent's contract) rendered every frame, eased:
##     the moon key's strength and colour (through Reg.light_key / light_tint, which the moon course multiplies in), the ambient's level
##     and tint, the fog medium (density, albedo, emission, anisotropy), a light the sky itself casts (fire sky, aurora: one shadowless
##     directional), the shafts' strength, the eye's exposure bias (Zone._adapt_eye reads `exposure_bias`), the fires' and lamps' response
##     (Reg.fire_mul / lamp_flicker: Brazier and Interiors.Flicker). WxState.light is the contract and is there from the first frame
##     (wx_state.gd); weather_light.gd's table gives the medium it multiplies. Environment terms are applied as offsets (what was added
##     is taken off again), as Weather does.
## Load by path (no class_name).

const TickPhase := preload("res://core/util/tick_phase.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const CanopyShader := preload("res://core/world/canopy_haze.gdshader")
const CloudShader := preload("res://core/world/cloud_shadow.gdshader")
const FlareShader := preload("res://world/post/lens_flare.gdshader")
const WeatherLight := preload("res://core/world/weather_light.gd")
const NodeHooks := preload("res://core/util/node_hooks.gd")
const RealmLandH := preload("res://core/world/realm/realm_land.gd")

const FOREST_R := 22.0                  ## m: trees counted round the camera
const FOREST_FULL := 60.0               ## tree shapes within FOREST_R that make a full wood (roots and limbs count too)
const CELL := 16.0
const CELL_CAP := 200                   ## tree shapes a cell counts at most
const CELL_FULL := 10.0                 ## tree shapes in one cell that make it a full wood (FOREST_FULL over the ~6 cells FOREST_R covers)
const MASK_N := 8                       ## cells a side of the haze's tree mask (128 m: the box's 76 m from any point of the camera's cell)
const LAND_N := 32                      ## texels a side of the land's height under the haze (4 m each, the same square as the mask)
const BOX := Vector3(76.0, 64.0, 76.0)  ## the canopy haze box (m), centred on the camera: the land within its 38 m reach lies inside it on any slope
                                        ## (14 Dec, V7: 28 m tall, its floor 2 m under the wanderer's feet; the air's height is now the land's, canopy_haze.gdshader)
const CLOUD_UP := 58.0                  ## m over the camera
const CLOUD_REF_Y := 0.0                ## world height the cloud noise is pinned to (see _clouds)
const CLOUD_SIZE := 340.0
const DECK_K := 3.2                     ## noise cells to a unit of the sky's cloud sheet, and how flat the sheet lies (vortex.gdshader DECK_K, DECK_FLAT)
const DECK_FLAT := 0.25
const CLOUD_SCALE := 0.0085             ## noise cells to a metre of land (cloud_shadow.gdshader `scale`, realm_ground.gdshaderinc cloud_far_scale)
const CLOUD_CLEAR := 0.2                ## a clear night's cover: the contract's identity (wx_state.gd LIGHT_CLEAR; this said 0.18, never used)
const CLOUD_SPEED := 1.5                ## m/s a clear night's clouds drift: the contract's identity (this said 2.2, read only by a dead branch)
const FLARE_GAIN := 0.55                ## the flare at the full moon's light (restrained: AAA flares are subtle)
const SHUT_AMBIENT := 0.05              ## the ambient's energy added in a room, a crypt or a cave
const FLASH_GLOW_E := 0.3               ## the sky light's energy just after a lightning flash (the afterglow, decaying)
const FLASH_GLOW_C := Color(0.72, 0.8, 1.0)
const AMB_TINT_E := 0.14                ## the sky light's energy for a full ambient tint (an aurora's green, a fire sky's red)

var _grid := {}                         ## Vector2i cell -> count of tree shapes
var _forest := 0.0                      ## eased 0..1
var _forest_goal := 0.0
var _t := 0.0
var _haze: FogVolume
var _haze_mat: ShaderMaterial
var _mask_img: Image                    ## the trees per cell round the camera, 0..1 (canopy_haze.gdshader `mask`)
var _mask_tex: ImageTexture
var _mask_cell := Vector2i(1 << 30, 0)  ## the corner cell the mask was last filled from
var _mask_any := false                  ## a cell of the mask holds trees
var _land_img: Image                    ## the land's height round the camera (canopy_haze.gdshader `land`)
var _land_tex: ImageTexture
var _land_tmp: Image                    ## the heights before a one-cell step, slid into _land_img (_fill_mask)
var _mask_stale := false                ## the haze was off and the mask not kept: filled before it is drawn again
var _land_age := 0                      ## mask fills since the heights were read (the land streams in after load: reread now and then)
var _drift := Vector3.ZERO
var _cloud: MeshInstance3D
var _cloud_mat: ShaderMaterial
## The ground's own far cloud shadows (realm_ground.gdshaderinc `cloud_far_*`, 30 Nov, the visuals audit VIS-4): past the moon's
## shadow reach the quad's shadow is gone, so the ground evaluates the same noise itself. Shared material (RealmLand loads it).
const GROUND_MAT := "res://art/materials/realm_ground.tres"
var _ground_mat: ShaderMaterial
var _ground_cover := -1.0
var _cloud_off := Vector2.ZERO
var _veil := 0.0                        ## 0..1: how much cloud stands over the moon's face from here, eased (the flare gives way to it)
var _veil_goal := 0.0
var _veil_t := 0.0
var _sky_key: DirectionalLight3D
var _flare: MeshInstance3D
var _flare_mat: ShaderMaterial
var _moon: DirectionalLight3D
var _env: Environment
var _applied := {}                      ## env property -> the offset this node has added
var _base_albedo := Color.BLACK
var _base_aniso := 0.0
var _base_emit := Color.BLACK
var _alb_held := false                  ## the weather's albedo / emission is on the Environment now (_apply_light)
var _emit_held := false
var _player: Node3D
var _light_rev := -1
var _flare_last := Vector3(-1.0, -1.0, -1.0)   ## gain, level, tint's red last written to the flare (written only on change)
var _flare_tint := Color.BLACK
var _light_hot := 3.0
var _afterglow := 0.0                   ## 0..1: what is left of the last lightning flash's light
var _log := "--air-log" in OS.get_cmdline_user_args()   ## look-dev: the forest weight twice a second
var _cards_on := false                  ## realm_vistas.gd builds its shaft cards hidden unless the tier is Low
var _derived := {}                      ## weather_light.gd's fields, reused every frame (every key rewritten, nothing allocated)
var _warm := 4.0                        ## s the haze volume stays drawn (at no density) after load: its fog pipeline compiles behind the cover
## the eased light state (clear-night identity), public for the zone's eye and for debugging
var key_mul := 1.0
var key_tint := Color.WHITE
var ambient_mul := 1.0
var ambient_tint := Color.WHITE
var sky_emission := 0.0
var sky_tint := Color.WHITE
var sky_dir := Vector3.UP
var fog_add := 0.0
var fog_albedo_k := 0.0                 ## 0: the night's own albedo; 1: the weather's
var fog_albedo := Color.WHITE
var fog_emit_k := 0.0
var fog_emit := Color.BLACK
var fog_aniso := -1.0
var shaft_mul := 1.0
var canopy_k := 1.0                     ## look-dev scale on the canopy haze (free_shots --set=view:air.canopy_k=2)
var exposure_bias := 0.0
var cloud_cover := CLOUD_CLEAR
var cloud_speed := CLOUD_SPEED
var cloud_dir := Vector2(0.8, 0.6)


func _ready() -> void:
	name = "NightAir"
	WxState.key_by_air = true                # (this node renders the weather's key, ambient and sky light: weather_fx's stand-in stands down)
	_t = TickPhase.first(self, 0.5)
	_veil_t = TickPhase.first(self, 0.1)
	NodeHooks.watch(self, &"CollisionShape3D", _on_added)      # one node_added hook for the tree (perf audit PERF-8)
	for n in get_tree().root.find_children("*", "CollisionShape3D", true, false):
		_on_added(n)
	_haze = FogVolume.new()
	_haze.name = "CanopyHaze"
	_haze.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	_haze.size = BOX
	_haze_mat = ShaderMaterial.new()
	_haze_mat.shader = CanopyShader
	_haze.material = _haze_mat
	_mask_img = Image.create(MASK_N, MASK_N, false, Image.FORMAT_R8)
	_mask_tex = ImageTexture.create_from_image(_mask_img)
	_haze_mat.set_shader_parameter(&"mask", _mask_tex)
	_land_img = Image.create(LAND_N, LAND_N, false, Image.FORMAT_RF)
	_land_tex = ImageTexture.create_from_image(_land_img)
	_haze_mat.set_shader_parameter(&"land", _land_tex)
	_haze_mat.set_shader_parameter(&"mask_size", MASK_N * CELL)
	add_child(_haze)
	_cloud = MeshInstance3D.new()
	_cloud.name = "CloudShadow"
	var pm := PlaneMesh.new()
	pm.size = Vector2(CLOUD_SIZE, CLOUD_SIZE)
	_cloud.mesh = pm
	_cloud_mat = ShaderMaterial.new()
	_cloud_mat.shader = CloudShader
	_cloud.material_override = _cloud_mat
	_cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_cloud.extra_cull_margin = 200.0
	_cloud.ignore_occlusion_culling = true
	add_child(_cloud)
	_flare = MeshInstance3D.new()
	_flare.name = "LensFlare"
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_flare.mesh = q
	_flare_mat = ShaderMaterial.new()
	_flare_mat.shader = FlareShader
	_flare_mat.render_priority = 100
	_flare.material_override = _flare_mat
	_flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flare.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
	_flare.ignore_occlusion_culling = true
	_flare.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_flare)
	_sky_key = DirectionalLight3D.new()
	_sky_key.name = "SkyLight"
	_sky_key.shadow_enabled = false
	_sky_key.light_energy = 0.0
	_sky_key.light_specular = 0.2
	_sky_key.light_volumetric_fog_energy = 0.0
	_sky_key.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_sky_key.set_meta(&"no_shadow", true)
	_sky_key.visible = false
	add_child(_sky_key)


func _on_added(n: Node) -> void:
	if not (n is CollisionShape3D):
		return
	var par := n.get_parent()
	if par == null or not (par is StaticBody3D) or not (String(par.name).begins_with("TreeBody") or String(par.name).begins_with("FloraBody")):
		return
	_count.call_deferred(weakref(n))


func _count(w: WeakRef) -> void:
	var cs := w.get_ref() as CollisionShape3D
	if cs == null or not cs.is_inside_tree():
		return
	var p := cs.global_position
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	_grid[c] = mini(int(_grid.get(c, 0)) + 1, CELL_CAP)   # saturates: a streamed wood re-adding its trees never grows it


## Tree shapes within about FOREST_R of `at` (the cells the circle touches, weighted by how much of each it covers, roughly).
func _trees_near(at: Vector3) -> float:
	var c0 := Vector2i(floori(at.x / CELL), floori(at.z / CELL))
	var reach := ceili(FOREST_R / CELL)
	var sum := 0.0
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var c := c0 + Vector2i(dx, dz)
			if not _grid.has(c):
				continue
			var cc := Vector3((float(c.x) + 0.5) * CELL, at.y, (float(c.y) + 0.5) * CELL)
			var d := Vector2(cc.x - at.x, cc.z - at.z).length()
			sum += float(_grid[c]) * clampf(1.0 - (d - FOREST_R + CELL * 0.5) / CELL, 0.0, 1.0)
	return sum


func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _env == null:
		var we := get_tree().root.find_child("WorldEnvironment", true, false) as WorldEnvironment
		if we == null:
			return
		_env = we.environment
		_base_albedo = _env.volumetric_fog_albedo
		_base_aniso = _env.volumetric_fog_anisotropy
		_base_emit = _env.volumetric_fog_emission
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	var at := cam.global_position
	_t -= dt
	var ticked := _t <= 0.0
	if ticked:
		_t = TickPhase.next(_t, 0.5)
		var tn := _trees_near(at)
		_forest_goal = clampf(tn / FOREST_FULL, 0.0, 1.0) * (1.0 - Reg.indoor)
		if _log:
			print("NIGHTAIR trees %.0f forest %.2f haze %.4f cells %d" % [tn, _forest, _haze_mat.get_shader_parameter("density"), _grid.size()])
	_forest = move_toward(_forest, _forest_goal, dt * 0.35)
	WxState.forest = _forest
	if ticked:
		var cards := LightingQuality.tier() == 0 or not Settings.fog_enabled
		if cards != _cards_on:
			_cards_on = cards                    # (a preset change: the group is looked up only then)
			for n in get_tree().get_nodes_in_group(&"moon_shaft_cards"):
				(n as Node3D).visible = cards
	# the second ease of the published light (0.25 s) rests once the light has held for three seconds (WxState.light_rev counts the frames it moved)
	if WxState.light_rev != _light_rev:
		_light_rev = WxState.light_rev
		_light_hot = 3.0
	if _light_hot > 0.0:
		_light_hot -= dt
		_read_light(dt)
	_afterglow = maxf(_afterglow * exp(-1.8 * dt), clampf(WxState.flash, 0.0, 1.0) * 0.8)
	_canopy(at, dt, ticked)
	_clouds(at, dt)
	_apply_light()
	_lens()


# --- 4 the moon's lens flare ---------------------------------------------------------------------------------------

func _lens() -> void:
	var lv := LightingQuality.flare()
	if _moon == null or not is_instance_valid(_moon):
		_find_moon()
	var g := 0.0
	if lv > 0 and _moon != null and _moon.visible and _moon.global_basis.z.y > -0.05:
		g = clampf(_moon.light_energy / Atmosphere.MOON_ENERGY, 0.0, 1.6) * FLARE_GAIN * (1.0 - Reg.indoor) * (1.0 - _veil)
	var on := g > 0.01
	if _flare.visible != on:
		_flare.visible = on
	if on:
		# (written when they change: three material writes every frame before, LL-24)
		if absf(g - _flare_last.x) > 0.002 or float(lv) != _flare_last.y:
			_flare_last = Vector3(g, float(lv), 0.0)
			_flare_mat.set_shader_parameter(&"gain", g)
			_flare_mat.set_shader_parameter(&"level", lv)
		if not _moon.light_color.is_equal_approx(_flare_tint):
			_flare_tint = _moon.light_color
			_flare_mat.set_shader_parameter(&"tint", _flare_tint)


## The zone's own Moon: this node's parent is the LightDirector, a child of the zone (by path; it was a find_child over the whole
## tree every frame while missing). Headless probes without a zone keep the old search.
func _find_moon() -> void:
	var zone: Node = get_parent().get_parent() if get_parent() != null else null
	_moon = zone.get_node_or_null(^"Moon") as DirectionalLight3D if zone != null else null
	if _moon == null and Engine.get_process_frames() % 60 == 0:
		_moon = get_tree().root.find_child("Moon", true, false) as DirectionalLight3D


# --- 1 canopy haze ------------------------------------------------------------------------------------------

## (10 Dec, PROBLEMS "the light outside a wood") The box follows the camera but the air is only where trees stand: the mask is the
## trees per cell round the camera, refilled twice a second and when the camera crosses a cell. The density used to be scaled by
## the camera's own tree count, which hung a wood's full haze over the open land beyond the tree line too.
func _canopy(at: Vector3, dt: float, ticked: bool) -> void:
	var corner := Vector2i(floori(at.x / CELL), floori(at.z / CELL)) - Vector2i(MASK_N, MASK_N) / 2
	# (the camera's eased tree count scales the air as it always did: a full wood full, a village's or a copse's thin; 10 Dec it was
	# made full a quarter of the way in, which thickened every village and thin wood to a full wood's air: V7)
	var d := LightingQuality.canopy_haze() * _forest * shaft_mul * (1.0 + 0.8 * Reg.haze) * canopy_k
	# (14 Dec: code audit) the haze off (a preset without it, no fog, no wood round the camera): no mask to fill. It was filled
	# twice a second and at every cell crossed regardless (64 cell reads, and 1024 land heights at a crossing). Marked stale, it is
	# filled first thing when the haze can be on again, so what the haze draws is the same as before.
	if not Settings.fog_enabled or (d <= 0.0005 and _warm <= 0.0):
		_mask_stale = true
		if _haze.visible:
			_haze.visible = false
		return
	if ticked or corner != _mask_cell or _mask_stale:
		_mask_stale = false
		_fill_mask(corner)
	var on := d > 0.0005 and _mask_any and Settings.fog_enabled
	if _warm > 0.0:
		_warm -= dt
		on = Settings.fog_enabled
		d = maxf(d, 0.00001)
	if _haze.visible != on:
		_haze.visible = on
	if not on:
		return
	_haze.global_position = at
	var wind := WxState.dir * (0.6 + 2.4 * WxState.strength)
	_drift += Vector3(wind.x, 0.06, wind.y) * dt
	_haze_mat.set_shader_parameter(&"density", d)
	_haze_mat.set_shader_parameter(&"drift", _drift)


func _fill_mask(corner: Vector2i) -> void:
	var moved := corner != _mask_cell
	var any := false
	var changed := moved
	for z in MASK_N:
		for x in MASK_N:
			var w := clampf(float(_grid.get(corner + Vector2i(x, z), 0)) / CELL_FULL, 0.0, 1.0)
			any = any or w > 0.0
			if not changed and absf(_mask_img.get_pixel(x, z).r - w) > 0.004:
				changed = true
			_mask_img.set_pixel(x, z, Color(w, 0.0, 0.0))
	_mask_any = any
	if changed:
		_mask_tex.update(_mask_img)
	_land_age += 1
	var scene := get_tree().current_scene
	if scene != null and scene.has_meta(&"realm_streamed"):
		_land_age = mini(_land_age, 19)      # the land is all in: no more timed rereads (1024 heights in one frame)
	if moved or _land_age >= 20:            # (each new square, and every ten seconds: the land's heights are read once it has settled)
		var o := Vector2(corner) * CELL
		var step := MASK_N * CELL / LAND_N
		var sh := corner - _mask_cell
		if _land_age < 20 and absi(sh.x) <= 1 and absi(sh.y) <= 1:
			# (14 Dec: code audit) a step to the next cell: the heights already read slide over (LAND_N / MASK_N texels a cell) and
			# only the newly exposed row and column are read: 256 or 448 samples where it read all 1024 at every crossing
			var per := LAND_N / MASK_N
			var dx := sh.x * per
			var dz := sh.y * per
			if _land_tmp == null:
				_land_tmp = Image.create(LAND_N, LAND_N, false, Image.FORMAT_RF)
			_land_tmp.copy_from(_land_img)
			_land_img.blit_rect(_land_tmp, Rect2i(maxi(0, dx), maxi(0, dz), LAND_N - absi(dx), LAND_N - absi(dz)), Vector2i(maxi(0, -dx), maxi(0, -dz)))
			for z in LAND_N:
				var z_new := z + dz < 0 or z + dz >= LAND_N
				for x in LAND_N:
					if z_new or x + dx < 0 or x + dx >= LAND_N:
						_land_img.set_pixel(x, z, Color(RealmLandH.height_at(o.x + (x + 0.5) * step, o.y + (z + 0.5) * step), 0.0, 0.0))
		else:
			_land_age = 0
			for z in LAND_N:
				for x in LAND_N:
					_land_img.set_pixel(x, z, Color(RealmLandH.height_at(o.x + (x + 0.5) * step, o.y + (z + 0.5) * step), 0.0, 0.0))
		_land_tex.update(_land_img)
	if moved:
		_mask_cell = corner
		_haze_mat.set_shader_parameter(&"mask_origin", Vector2(corner) * CELL)


# --- 2 cloud shadows -------------------------------------------------------------------------------------------

func _clouds(at: Vector3, dt: float) -> void:
	# (24 Dec) one field for the cloud and its shadow: it drifts whatever the tier draws, and the sky's deck reads it too
	_cloud_off += cloud_dir.normalized() * cloud_speed * (1.0 + 4.0 * float(Reg.fx.windstorm)) * dt
	_sky_deck(at)
	_veil_t -= dt
	if _veil_t <= 0.0:
		_veil_t = TickPhase.next(_veil_t, 0.1)
		_veil_goal = _over_moon(at) if Reg.enabled else 0.0
	_veil = move_toward(_veil, _veil_goal, dt * 1.5)
	var cover := Reg.cloud_land if Reg.cloud_land >= 0.0 else cloud_cover
	var on := LightingQuality.cloud_shadows() and Settings.shadow_quality > 0 and cover > 0.01 and key_mul > 0.05
	RenderingServer.global_shader_parameter_set(&"cloud_land", Vector4(_cloud_off.x, _cloud_off.y, clampf(cover, 0.0, 0.97) if on else 0.0, 0.0))     # (the far woods: cloud_land.gdshaderinc)
	if _cloud.visible != on:
		_cloud.visible = on
	if _ground_mat == null:
		_ground_mat = load(GROUND_MAT) as ShaderMaterial
	if not on:
		if _ground_cover != 0.0 and _ground_mat != null:
			_ground_cover = 0.0
			_ground_mat.set_shader_parameter(&"cloud_far_cover", 0.0)
		return
	if _ground_mat != null:
		# the far land reads the same field pinned at CLOUD_REF_Y (the ground shader projects along moon_dir_w itself)
		var gc := clampf(cover, 0.0, 0.97)
		if absf(gc - _ground_cover) > 0.002:
			_ground_cover = gc
			_ground_mat.set_shader_parameter(&"cloud_far_cover", gc)
		_ground_mat.set_shader_parameter(&"cloud_far_drift", _cloud_off)
	# the quad moves with the camera in whole metres; the pattern is in world space, so it never swims as he walks
	var qy := at.y + CLOUD_UP
	_cloud.global_position = Vector3(roundf(at.x), qy, roundf(at.z))
	_cloud_mat.set_shader_parameter(&"cover", clampf(cover, 0.0, 0.97))
	# ... nor as he climbs (30 Nov, the visuals audit LL-22): the quad rides at the camera's height, and its shadow lands on the
	# ground along the moon, so a pattern fixed in x, z slid over the land a metre for every metre climbed (the moon at 46 deg). The
	# noise is read as if the quad stood at CLOUD_REF_Y: a ground point then takes noise(its x, z + (CLOUD_REF_Y - its height) x the
	# moon's slope - drift), whatever the camera's height. (cloud_shadow.gdshader reads noise(wpos.xz - offset) on the quad.)
	_cloud_mat.set_shader_parameter(&"offset", _cloud_off + cloud_slide(qy))


## Where the sky's cloud deck reads the field (24 Dec; vortex.gdshader cloud_layer: noise(f(d) x DECK_K + sky_cloud_off), f(d) the view
## ray's place on the flattened sheet). The shadow on the eye is noise(eye.xz - cloud_slide(eye.y) - drift): set so that the ray to the
## moon reads that very point, the cloud over the moon's face is the one the eye stands in the shadow of, on any slope and as he walks.
func _sky_deck(at: Vector3) -> void:
	var here := Vector2(at.x, at.z) - cloud_slide(at.y) - _cloud_off
	var fm := Vector2.ZERO
	if _moon != null and is_instance_valid(_moon):
		var d := _moon.global_basis.z
		fm = Vector2(d.x, d.z) / (maxf(d.y, 0.0) + DECK_FLAT)
	RenderingServer.global_shader_parameter_set(&"sky_cloud_off", here * CLOUD_SCALE - fm * DECK_K)


## The cloud on the ray from `at` to the moon, 0..1: the deck's own noise (cloud_shadow.gdshader), read where the sky reads it. (The lens flare
## shone on, halo and streak, round a moon that had gone behind the clouds: it only knew the land's depth. A dozen hashes, ten times a second.)
func _over_moon(at: Vector3) -> float:
	var p := (Vector2(at.x, at.z) - cloud_slide(at.y) - _cloud_off) * CLOUD_SCALE
	var n := _noise2(p) * 0.55 + _noise2(p * 2.3 + Vector2(3.7, 3.7)) * 0.3 + _noise2(p * 5.1 + Vector2(1.3, 1.3)) * 0.15
	var edge := 1.0 - minf(Reg.cloud_sky, 0.97)
	return smoothstep(edge - 0.16, edge + 0.16, n)


static func _hash2(x: float, y: float) -> float:
	var a := fposmod(x * 0.1031, 1.0)
	var b := fposmod(y * 0.1031, 1.0)
	var d := a * (b + 33.33) + b * (a + 33.33) + a * (a + 33.33)
	return fposmod((a + b + 2.0 * d) * (a + d), 1.0)


static func _noise2(p: Vector2) -> float:
	var i := p.floor()
	var f := p - i
	var u := f.x * f.x * (3.0 - 2.0 * f.x)
	var v := f.y * f.y * (3.0 - 2.0 * f.y)
	return lerpf(lerpf(_hash2(i.x, i.y), _hash2(i.x + 1.0, i.y), u), lerpf(_hash2(i.x, i.y + 1.0), _hash2(i.x + 1.0, i.y + 1.0), u), v)


## How far (x, z) to shift the cloud noise read at height `y` so that it lands on the ground as if read at CLOUD_REF_Y: the moon's
## horizontal run per metre of height (toward the moon) times the height above the reference. Zero with no moon or one near the horizon.
func cloud_slide(y: float) -> Vector2:
	if _moon == null or not is_instance_valid(_moon):
		_find_moon()
		if _moon == null:
			return Vector2.ZERO
	var d := _moon.global_basis.z
	if d.y < 0.08:
		return Vector2.ZERO
	return Vector2(d.x, d.z) / d.y * (y - CLOUD_REF_Y)


# --- 3 the weather's light ---------------------------------------------------------------------------------------

## The weather's published light, if it publishes one (a static `light` Dictionary on WxState): every field eased toward its
## value (WxState eases already; this second ease only guards against a step), each one's clear-night identity when absent.
##
## 27 Nov: THE PUBLISHED LIGHT IS READ AS ITS CONTRACT SAYS (wx_state.gd LIGHT_CLEAR: key_color and fog_albedo are MULTIPLIERS on
## the night's own, white = unchanged; fog_emission is light ADDED; fog_aniso is ADDED to the night's; cloud_speed is m/s). It was
## read as this file's own table reads (weather_light.gd: the moon's colour itself, the fog's albedo itself, the anisotropy itself, a
## factor on the drift), and WxState.light is there from the first frame, so that table never ran. On every CLEAR night the
## identity therefore set the fog's albedo to white (the night's is 0.07, 0.075, 0.12: a dozen times the moonlight scattered into
## the air), its emission to none, its anisotropy to 0 and the moon's colour to white: a pale grey veil over the land, the far
## mountains and, since the 26 Nov sky_affect, the sky (Luke, 25 to 27 Nov: "the trees are grey", "everything in the distance
## grey", "should the mountains be so grey in the distance?"; a still of the Realm with these values read off the Environment:
## docs/PROBLEMS.md).
func _read_light(dt: float) -> void:
	# (30 Nov, the visuals audit LL-23: WxState.light is a Dictionary from the first frame (wx_state.gd), so the "not yet published"
	# path that read weather_light.gd's table in its place, and its CLOUD_SPEED / CLOUD_CLEAR, never ran: removed)
	var d: Dictionary = WxState.light
	var k := 1.0 - exp(-4.0 * dt)
	key_mul = lerpf(key_mul, float(d.get("key_mul", 1.0)), k)
	key_tint = key_tint.lerp(_col(d.get("key_color", null), Color.WHITE, false), k)
	ambient_mul = lerpf(ambient_mul, float(d.get("ambient_mul", 1.0)), k)
	ambient_tint = ambient_tint.lerp(_col(d.get("ambient_tint", null), Color.WHITE, false), k)
	sky_emission = lerpf(sky_emission, float(d.get("sky_emission", 0.0)), k)
	sky_tint = sky_tint.lerp(_col(d.get("sky_tint", null), Color.WHITE, false), k)
	var sd: Variant = d.get("sky_dir", null)
	if sd is Vector3 and (sd as Vector3).length() > 0.01:
		sky_dir = sky_dir.lerp((sd as Vector3).normalized(), k).normalized()
	fog_add = lerpf(fog_add, float(d.get("fog_density_add", 0.0)), k)
	var fa: Variant = d.get("fog_albedo", null)
	var fe: Variant = d.get("fog_emission", null)
	var an: Variant = d.get("fog_aniso", null)
	# the contract: the albedo a multiplier on the lighting's own, the emission added to it (the kinds give it as the light it
	# adds: the Environment's emission is colour x its energy, so the colour takes it over that energy), the anisotropy added.
	# "The lighting's own" medium is the night's on a clear night and, under a weather, what this side's table gives that kind
	# (weather_light.gd: a fog bank's air pale 0.3, a blizzard's 0.5, a dust storm's amber; blended by the kinds' weights at the
	# camera): the published multipliers are tints near 1, and on the night's near-black air alone a fog bank was only a darker
	# night (a still of it, 28 Nov).
	WeatherLight.medium(WxState.w, _derived, _base_aniso)
	var med := _base_albedo.lerp(_derived["fog_albedo"], float(_derived["fog_albedo_w"]))
	if fa is Color:
		fog_albedo = Color(med.r * (fa as Color).r, med.g * (fa as Color).g, med.b * (fa as Color).b)
	if fe is Color:
		var ee := maxf(_env.volumetric_fog_emission_energy, 0.001) if _env != null else 1.0
		fog_emit = Color(_base_emit.r + (fe as Color).r / ee, _base_emit.g + (fe as Color).g / ee, _base_emit.b + (fe as Color).b / ee)
	fog_albedo_k = lerpf(fog_albedo_k, 1.0 if fa is Color else 0.0, k)
	fog_emit_k = lerpf(fog_emit_k, 1.0 if fe is Color else 0.0, k)
	fog_aniso = lerpf(fog_aniso if fog_aniso >= 0.0 else _base_aniso, clampf(float(_derived["fog_aniso"]) + (float(an) if an != null else 0.0), -0.9, 0.9), k)
	shaft_mul = lerpf(shaft_mul, float(d.get("shaft_mul", 1.0)), k)
	exposure_bias = lerpf(exposure_bias, float(d.get("exposure_bias", 0.0)), k)
	cloud_cover = lerpf(cloud_cover, float(d.get("cloud_cover", CLOUD_CLEAR)), k)
	cloud_speed = lerpf(cloud_speed, float(d.get("cloud_speed", CLOUD_SPEED)), k)   # (m/s)
	var cd: Variant = d.get("cloud_dir", null)
	var want_dir: Vector2 = cd if cd is Vector2 and (cd as Vector2).length() > 0.01 else WxState.dir
	cloud_dir = cloud_dir.lerp(want_dir.normalized(), k)
	Reg.fire_mul = lerpf(Reg.fire_mul, float(d.get("fire_mul", 1.0)), k)
	Reg.lamp_flicker = lerpf(Reg.lamp_flicker, float(d.get("lamp_flicker", 1.0)), k)


## A colour field: a Color, or a Vector3; `rel` colours are relative to the moon's own (key_color is the moon's colour itself).
static func _col(v: Variant, dflt: Color, rel: bool) -> Color:
	var c := dflt
	if v is Color:
		c = v
	elif v is Vector3:
		c = Color((v as Vector3).x, (v as Vector3).y, (v as Vector3).z)
	else:
		return dflt
	if rel:
		var m := Atmosphere.MOON_COLOR
		return Color(c.r / maxf(m.r, 0.01), c.g / maxf(m.g, 0.01), c.b / maxf(m.b, 0.01))
	return c


func _apply_light() -> void:
	Reg.light_key = key_mul
	Reg.light_tint = key_tint
	Reg.shaft_mul = shaft_mul
	if _env == null:
		return
	# the ambient: a level (an offset on the energy the night set). Its tint goes into the sky light below (Interiors owns the
	# ambient colour, easing it to a room's fire indoors), as a faint shadowless wash from above in that colour
	# (24 Dec: and under a roof a little more of it, for the shadowless fill the moon course takes out there: moon_course.gd FILL_SHUT)
	_offset("ambient_light_energy", Atmosphere.AMBIENT_ENERGY * (ambient_mul - 1.0) + SHUT_AMBIENT * WxState.shelter)
	# the medium
	_offset("volumetric_fog_density", fog_add)
	# (written only while the weather has a say in them, and once more to hand them back: on a clear night these are the
	# night's own and another system's to move. It restored the base every frame the Environment differed from it, which
	# undid the boss arenas' own colour in the air, arena_light.gd, the frame after it was set)
	var alb := WxState.moon_white(_base_albedo.lerp(fog_albedo, fog_albedo_k), maxf(float(_derived.get("fog_albedo_w", 0.0)), WxState.air_k) * fog_albedo_k)     # (W81: by the weather in the air, not the contract's white multiplier a clear night also carries)
	var alb_on := not alb.is_equal_approx(_base_albedo)
	if alb_on or _alb_held:
		_alb_held = alb_on
		if not _env.volumetric_fog_albedo.is_equal_approx(alb):
			_env.volumetric_fog_albedo = alb
	var emi := _base_emit.lerp(fog_emit, fog_emit_k)
	var emi_on := not emi.is_equal_approx(_base_emit)
	if emi_on or _emit_held:
		_emit_held = emi_on
		if not _env.volumetric_fog_emission.is_equal_approx(emi):
			_env.volumetric_fog_emission = emi
	if absf(_env.volumetric_fog_anisotropy - fog_aniso) > 0.002:
		_env.volumetric_fog_anisotropy = fog_aniso
	# the sky's own light (a fire sky's underlight from the horizon, an aurora overhead): one shadowless directional
	# (24 Dec: none of it under a roof or under the land. It casts no shadow, so an aurora or a fire sky lit every room and crypt through
	# the stone; the tint and the afterglow gave way in a room, the sky's own light, the strongest, did not)
	var out := 1.0 - maxf(Reg.indoor, WxState.shelter)
	var tw := clampf(Vector3(ambient_tint.r - 1.0, ambient_tint.g - 1.0, ambient_tint.b - 1.0).length(), 0.0, 1.0) * out
	# lightning's afterglow: the flash itself is the weather's (weather_bolts.gd: a directional with shadows on High); after it
	# the sky keeps a cold glow that dies over about a second and a half, the way a storm's clouds stay lit a moment
	var ag := FLASH_GLOW_E * _afterglow * out
	var se := sky_emission * out + AMB_TINT_E * tw + ag
	if se > 0.002:
		if not _sky_key.visible:
			_sky_key.visible = true
		_sky_key.light_energy = se
		var c := sky_tint.lerp(ambient_tint, AMB_TINT_E * tw / se)
		_sky_key.light_color = c.lerp(FLASH_GLOW_C, ag / se)
		var dirv := sky_dir.lerp(Vector3.UP, (AMB_TINT_E * tw + ag) / se).normalized()
		_sky_key.global_basis = Basis.looking_at(-dirv, Vector3.UP if absf(dirv.y) < 0.98 else Vector3.FORWARD)
	elif _sky_key.visible:
		_sky_key.visible = false
		_sky_key.light_energy = 0.0


func _offset(prop: String, want: float) -> void:
	var cur := float(_applied.get(prop, 0.0))
	var d := want - cur
	if absf(d) < 0.00001 and not (want == 0.0 and cur != 0.0):
		return
	_env.set(prop, float(_env.get(prop)) + d)
	_applied[prop] = want


func _exit_tree() -> void:
	WxState.key_by_air = false
	WxState.forest = 0.0
	NodeHooks.unwatch(self)
	Reg.light_key = 1.0
	Reg.light_tint = Color.WHITE
	Reg.shaft_mul = 1.0
	Reg.fire_mul = 1.0
	Reg.lamp_flicker = 1.0
	if _env != null:
		for prop: String in ["ambient_light_energy", "volumetric_fog_density"]:
			_env.set(prop, float(_env.get(prop)) - float(_applied.get(prop, 0.0)))
