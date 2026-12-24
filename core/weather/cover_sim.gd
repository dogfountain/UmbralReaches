extends Node
## WEATHER THAT TRANSFORMS THE WORLD: what the weather leaves behind (Luke, 24 Nov: "with a blizzard, snow should be covering everywhere. This
## should carry to all other effects. Like ash burning the ground for example, or rain flooding allowing for footsteps in the puddles. Snow
## footsteps etc."; "add other things for the other effects"). docs/world_aaa/weather_world.md.
##
## The cover is a world-space map over the whole Realm, 3 m a texel, sixteen channels in four tiles of one RGBA16F texture (surface_cover
## .gdshaderinc lists them), kept on the GPU: two SubViewports ping-pong a step (cover_sim.gdshader) TWICE A SECOND. Each step every weather
## body the director holds (its centre, radius and envelope; a roaming front's path is its trail, a home kind covers its region, a global
## kind the whole Realm) builds each channel toward its kind's target (weather_kinds.gd COVER), shaped by the ground under it (a static `land`
## texture built once on worker threads from RealmLand's heights: hollows, slope, river and lake banks, the lee of a rise), and every channel
## melts, dries, washes away or grows back on its own clock. Marks (strikes, grass fires, craters, falling rock, ember burns) are stamped
## where they land. The newest picture is the shader global `cover_tex`; every world material reads it through surface_cover.gdshaderinc.
##
## A 16-texel probe of the cover under the wanderer is read back asynchronously (RenderingDevice.texture_get_data_async, no stall) five times
## a second (PROBE_EVERY): WxState.here, and from it the ground he walks on (WxState.underfoot), his footing (ground_speed, slip) and how loud his steps are
## to the foes (heard). Cost: one ~430k-texel pass twice a second (~0.05 ms GPU), a 16-texel pass and readback five times a second, no per-frame allocation.
## Built by the Weather node (core/life/wildlife/weather.gd _build_intense). Load by path (no class_name).

const Kinds := preload("res://core/weather/weather_kinds.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const RL := preload("res://core/world/realm/realm_land.gd")
const NightFx := preload("res://core/world/night_life/night_fx.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const SimShader := preload("res://core/weather/cover_sim.gdshader")
const ProbeShader := preload("res://core/weather/cover_probe.gdshader")
const CoverMaterials := preload("res://core/weather/cover_materials.gd")
const WxLitter := preload("res://core/weather/weather_litter.gd")
const CopyShader := preload("res://core/weather/cover_copy.gdshader")
const SaveDir := preload("res://core/util/save_dir.gd")
const RdMirror := preload("res://core/util/rd_mirror.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const DressZones := preload("res://core/world/realm/dress_zones.gd")
const SAVE_FILE := "weather_cover.bin"
const SAVE_EVERY := 90.0                      ## s between snapshots of the cover for the save (async readback, 8-bit, zstd: tens of KB)
const SAVE_VERSION := 1

const TEXEL := 3.0                            ## m
const X0 := -568.0                            ## RealmLand's height grid: x -568 .. 568, z -256 .. 596
const Z0 := -256.0
const W := 379                                ## texels a tile (1137 m)
const H := 284                                ## (852 m)
const STEP_EVERY := 0.5                       ## s between steps
const MAX_EV := 12
const MAX_ST := 16
const PROBE_EVERY := 0.2                     ## s between probes (W29, 2 Dec: at 0.5 s a short run through a puddle fell between two
                                              ## reads and never rang; a 16-texel pass and an async read: next to nothing)
const PROBE_N := 4                            ## points probed (the wanderer, his horse, two spare)
## Tiers (the Settings preset, as LightingQuality): 0 Low, 1 Medium, 2 High
## feature                      Low   Medium  High   cost (High)    without it
## cover map + sim              on    on      on     ~0.05 ms / 2 Hz the world keeps no weather (the ground only reads `wetness`/`frost`)
## surface reads (all world)    on    on      on     ~0.15 ms      (the four fetches and the noise per pixel while a cover lies)
## ground / grass snow lift     off   off     on     ~0.04 ms      snow is a surface, not a depth (prints still press in)
## snow and frost sparkle       off   on      on     ~0.02 ms      no glints in the snow and the rime
## rain rings on puddles        off   on      on     ~0.04 ms      puddles still and glossy
## wading rings in puddles      off   on      on     ~0.02 ms      a step into a puddle splashes but the puddle does not ring
const LIFT := [false, false, true]
const SPARKLE := [false, true, true]
const RINGS := [false, true, true]
const WADE := [false, true, true]
## how long (in-game minutes) a tile is still read after anything last built in it (its slowest channel's tail)
const LINGER := [70.0, 240.0, 400.0, 160.0]

static var live: Node = null                  ## the running sim (marks are laid through `mark`)

var director: Node
var weather: Node
var speed := 1.0                              ## x the cover's clock (captures: --cover-speed=)
var steps := 0                                ## (tests)
var land_ready := false
var _land_wait := 0.0
var litter: Node3D                            ## what the weather leaves lying (weather_litter.gd)

var _vp: Array[SubViewport] = []
var _mat: Array[ShaderMaterial] = []
var _flip := 0
var _acc := 0.0
var _land: ImageTexture
var _land_task := -1
var _rows: Array = []
var _probe_vp: SubViewport
var _probe_mat: ShaderMaterial
var _probe_t := 0.0
var _probe_busy := false
var _ev_pos := PackedVector4Array()
var _ev_a := PackedVector4Array()             ## (four typed arrays: a packed array held in an Array is a copy when read back)
var _ev_b := PackedVector4Array()
var _ev_c := PackedVector4Array()
var _ev_d := PackedVector4Array()
var _st_pos := PackedVector4Array()
var _st_a := PackedVector4Array()
var _st_b := PackedVector4Array()
var _st_c := PackedVector4Array()
var _st_d := PackedVector4Array()
var _queue: Array = []                        ## marks waiting for the next step: [pos4, a, b, c, d]
var _since := [1e9, 1e9, 1e9, 1e9]            ## in-game minutes since each tile last had anything built in it
var _on := Vector4.ZERO
var _rng := RandomNumberGenerator.new()
var _spot_acc := {}
var _wipe := true
var _seed_img: Image = null
var _fall := Vector4.ZERO
var _tier := -1
var _room_t := 0.0
var _room_key := ""
var _light_sent := Vector4(-1, -1, -1, -1)
var _ghost_t := 0.0
var _smoke := PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])
var _smoke_i := 0
var _smoke_t := 0.0
var _pts := PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])
var _snap_vp: SubViewport
var _snap_t := SAVE_EVERY
var _snap_busy := false
var saved := 0                                ## snapshots written (tests)
var _seed_age := 0.0
var _fire_k := 0
var _mirror: RefCounted = null                ## the fixed texture `cover_tex` points at (rd_mirror.gd: set once, copied into each step)
var _rw: Node = null
var _ghost_p := Vector3.INF
var _ghost_yaw := 0.0
var _ghost_side := false


## Made by the Weather node (core/life/wildlife/weather.gd _build_intense), its child.
static func build(w: Node, d: Node, seed_v: int) -> Node:
	var n := (load("res://core/weather/cover_sim.gd") as GDScript).new() as Node
	w.add_child(n)
	n.setup(w, d, seed_v)
	return n


## Open ground, `margin` m clear of every built site, way, lane, square and water: where the sky may set the grass alight or leave a
## stone (a fire burned over Hearthward's cobbles and through a cottage, and a meteor's stone lay glowing in a house).
static func wild(p: Vector2, margin := 1.5) -> bool:
	if not WorldLanes.site_at(p, margin).is_empty() or RL.in_water(p.x, p.y) or RealmLayout.path_dist(p) < margin or DressZones.lane_dist(p) < margin:
		return false
	for s: Dictionary in DressZones.squares():
		if p.distance_to(s.c) < float(s.r) + margin:
			return false
	return true


static func mark(at: Vector2, r: float, ch: Dictionary) -> void:
	if live != null and is_instance_valid(live):
		live.add_mark(at, r, ch)


## AN IMPACT ON THE GROUND (the weather intensity agent's weather_bolts.gd ground_impact() calls this for every ground strike; its
## Weather.impact signal is NOT connected here, so an impact lands once): what it leaves, through the night. kind:
##   "meteor"     a scorched crater: a black, cracked bowl with a pale raised lip of thrown earth, embers cooling over minutes, the grass
##                burnt in a ring round it, star rime glowing, and the fallen stone glowing at the centre (weather_litter.gd)
##   "explosion"  the same crater without the stone
##   "lightning"  a scorch scar with embers and cracks, a ring of burnt grass
##   "rock"       a tremor's rockfall: cracks and dust, grit, and the stone left lying (weather_litter.gd)
##   "ember"      a small burn hole, smouldering
## Leave an object lying (weather_litter.gd): "rock" a fallen stone with grit, "crater" a fallen star's glowing stone.
static func leave(what: String, pos: Vector3) -> void:
	if live == null or not is_instance_valid(live) or live.litter == null:
		return
	if what == "rock":
		live.litter.rock(pos)
	elif what == "crater":
		live.litter.crater(pos)


static func impact(pos: Vector3, radius: float, kind: String) -> void:
	if live == null or not is_instance_valid(live):
		return
	live.on_impact(pos, radius, kind)


func on_impact(pos: Vector3, radius: float, kind: String) -> void:
	var at := Vector2(pos.x, pos.z)
	var r := maxf(radius, 1.0)
	match kind:
		"meteor", "explosion":
			add_mark(at, r * 2.4, {"char": 0.4})                                   # the grass browned and burnt in a ring round it
			add_mark(at, r * 1.6, {"dust": 0.7, "litter": 0.5})                    # the lip: thrown earth and grit
			add_mark(at, r * 1.15, {"char": 1.0, "heat": 1.0, "cracks": 1.0, "ash": 0.4})
			if kind == "meteor":
				add_mark(at, r * 1.4, {"glow": 1.0, "hue": 0.7})
				leave("crater", pos)
		"lightning":
			add_mark(at, r * 1.8, {"char": 0.45})
			add_mark(at, r, {"char": 1.0, "heat": 1.0, "cracks": 0.6, "ash": 0.25})
		"rock":
			add_mark(at, r * 1.6, {"dust": 0.8, "litter": 0.6})
			add_mark(at, r, {"cracks": 1.0})
			leave("rock", pos)
		_:
			add_mark(at, r, {"char": 0.95, "heat": 1.0, "ash": 0.3})


func setup(w: Node, d: Node, seed_v: int) -> void:
	name = "CoverSim"
	weather = w
	director = d
	_rng.seed = seed_v * 13 + 5
	live = self
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cover-speed="):
			speed = float(a.trim_prefix("--cover-speed="))
	# every periodic clock at its own phase (TickPhase): never on the frame other systems tick
	_probe_t = TickPhase.first(self, PROBE_EVERY)
	_room_t = TickPhase.first(_rng, 0.5)
	_smoke_t = TickPhase.first(weather if weather != null else self, 0.35)
	_acc = TickPhase.first(director if director != null else self, STEP_EVERY)
	_ev_pos.resize(MAX_EV)
	_st_pos.resize(MAX_ST)
	_ev_a.resize(MAX_EV)
	_ev_b.resize(MAX_EV)
	_ev_c.resize(MAX_EV)
	_ev_d.resize(MAX_EV)
	_st_a.resize(MAX_ST)
	_st_b.resize(MAX_ST)
	_st_c.resize(MAX_ST)
	_st_d.resize(MAX_ST)
	_publish_static()
	var host := w.get_parent() if w != null else null
	if host != null:
		CoverMaterials.attach.call_deferred(host)
	_build_vps()
	litter = WxLitter.new()
	add_child(litter)
	_restore()


func _exit_tree() -> void:
	if live == self:
		live = null
	if _mirror != null:
		_mirror.release()
	RenderingServer.global_shader_parameter_set("cover_on", Vector4.ZERO)
	RenderingServer.global_shader_parameter_set("cover_fall", Vector4.ZERO)
	WxState.reset_ground()
	if _land_task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_land_task)
		_land_task = -1


func _publish_static() -> void:
	RenderingServer.global_shader_parameter_set("cover_rect", Vector4(X0, Z0, 1.0 / (W * TEXEL), 1.0 / (H * TEXEL)))
	RenderingServer.global_shader_parameter_set("cover_on", Vector4.ZERO)
	RenderingServer.global_shader_parameter_set("cover_light", Vector4(1.0, 1.0, 0.0, 1.0))
	_set_tier()


func _set_tier() -> void:
	var t := LightingQuality.tier()
	if t == _tier:
		return
	_tier = t
	RenderingServer.global_shader_parameter_set("cover_q", Vector4(1.0 if LIFT[t] else 0.0, 1.0 if SPARKLE[t] else 0.0, 1.0 if RINGS[t] else 0.0, 1.0 if WADE[t] else 0.0))


# --- the ground the cover lies on (built once, on worker threads) ------------------------------------------------------------------

## The ground is read once the Realm is up: until then RealmLand has the land as designed, not as built (TerrainStamp.release()
## hands the cuts and fills over at the end, up to 18 m of them), and a floor cut into a hill counted as underground: no snow, wet or
## frost on it, a hard edge all round. Without a Realm (a test's bare scene) after a minute.
func _land_start(delta: float) -> void:
	_land_wait += delta
	if not (WorldLanes.sites.is_empty() and _land_wait > 60.0):
		var n: Node = self
		while n != null and not n.has_meta("realm_done"):
			n = n.get_parent()
		if n == null:
			return
	_rows.resize(H)
	WorldLanes.site_at(Vector2.ZERO)                  # (its index is made here: the rows only read it)
	_land_task = WorkerThreadPool.add_group_task(_land_row, H, -1, false, "cover land")


## One row of the land texture: r how cupped the ground is (water and drift settle), g 0 on a built site (the ground does not rise with
## the snow there: cover_lift), else 0.5 level .. 1 steep, b bank (low ground at a river or lake edge), a height (-10 .. 70 m as 0..1).
## From RealmLand's 2 m height grid directly (no per-texel height_at: an index read).
func _land_row(j: int) -> void:
	var row := PackedByteArray()
	row.resize(W * 4)
	var h: PackedFloat32Array = RL._h
	var wat: PackedByteArray = RL._water
	var nx := RL.GNX
	var nz := RL.GNZ
	for i in W:
		var x := X0 + (float(i) + 0.5) * TEXEL
		var z := Z0 + (float(j) + 0.5) * TEXEL
		var gi := clampi(roundi((x - RL.GX0) / RL.STEP), 0, nx - 1)
		var gj := clampi(roundi((z - RL.GZ0) / RL.STEP), 0, nz - 1)
		var hc := 0.0
		var cup := 0.0
		var slope := 0.0
		var bank := 0.0
		if not h.is_empty():
			hc = h[gj * nx + gi]
			var s3 := 0.0
			var s8 := 0.0
			for o: Vector2i in [Vector2i(3, 0), Vector2i(-3, 0), Vector2i(0, 3), Vector2i(0, -3), Vector2i(2, 2), Vector2i(-2, 2), Vector2i(2, -2), Vector2i(-2, -2)]:
				s3 += h[clampi(gj + o.y, 0, nz - 1) * nx + clampi(gi + o.x, 0, nx - 1)]
				s8 += h[clampi(gj + o.y * 3, 0, nz - 1) * nx + clampi(gi + o.x * 3, 0, nx - 1)]
			cup = maxf(smoothstep(0.05, 0.5, s3 * 0.125 - hc), smoothstep(0.2, 1.6, s8 * 0.125 - hc) * 0.85)
			var gx := (h[gj * nx + clampi(gi + 1, 0, nx - 1)] - h[gj * nx + clampi(gi - 1, 0, nx - 1)]) / (2.0 * RL.STEP)
			var gz := (h[clampi(gj + 1, 0, nz - 1) * nx + gi] - h[clampi(gj - 1, 0, nz - 1) * nx + gi]) / (2.0 * RL.STEP)
			slope = smoothstep(0.22, 0.85, sqrt(gx * gx + gz * gz))
			if not wat.is_empty():
				var near := false
				for o2: Vector2i in [Vector2i(0, 0), Vector2i(4, 0), Vector2i(-4, 0), Vector2i(0, 4), Vector2i(0, -4), Vector2i(8, 0), Vector2i(-8, 0), Vector2i(0, 8), Vector2i(0, -8)]:
					if wat[clampi(gj + o2.y, 0, nz - 1) * nx + clampi(gi + o2.x, 0, nx - 1)] == 1:
						near = true
						break
				if near:
					var wy := RL.water_y_at(x, z)
					bank = 1.0 - smoothstep(0.15, 1.6, hc - wy)
		row[i * 4] = int(clampf(cup, 0.0, 1.0) * 255.0)
		row[i * 4 + 1] = 128 + int(clampf(slope, 0.0, 1.0) * 127.0) if WorldLanes.site_at(Vector2(x, z), TEXEL).is_empty() else 0
		row[i * 4 + 2] = int(clampf(bank, 0.0, 1.0) * 255.0)
		row[i * 4 + 3] = int(clampf((hc + 10.0) / 80.0, 0.0, 1.0) * 255.0)
	_rows[j] = row


func _land_done() -> void:
	WorkerThreadPool.wait_for_group_task_completion(_land_task)
	_land_task = -1
	var data := PackedByteArray()
	for j in H:
		var r: Variant = _rows[j]
		if r is PackedByteArray:
			data.append_array(r)
		else:
			var z := PackedByteArray()
			z.resize(W * 4)
			data.append_array(z)
	_rows.clear()
	_drain(data)
	_land = ImageTexture.create_from_image(Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, data))
	for m in _mat:
		m.set_shader_parameter("land", _land)
	RenderingServer.global_shader_parameter_set("cover_land", _land)
	land_ready = true


## Built ground drains (TC6/TC9, 2 Dec: fires, plinths and a ruined house stood in rain pools on the tour). A site's levelled floor
## is cut into a slope or raised over it, so against the land round it the floor itself, or the ground at its foot, reads as a hollow
## and the rain's water settled there (a site by a pond also took the bank's flood). No water stands on a site of building size (DRAIN_MAX across), on DRAIN_RING m round it, or
## within FIRE_DRY m of a fire: the land's hollow and bank are cleared there. Larger sites (towns, raid floors) keep their puddles.
const DRAIN_MAX := 40.0
const DRAIN_RING := 3.0
const FIRE_DRY := 5.0
func _drain(data: PackedByteArray) -> void:
	var rects: Array[Rect2] = []
	for s: Dictionary in WorldLanes.sites:
		var r: Rect2 = s.rect
		if r.size.x <= DRAIN_MAX and r.size.y <= DRAIN_MAX:
			rects.append(r.grow(DRAIN_RING))
	for fp: Vector2 in DressZones.fire_points():
		rects.append(Rect2(fp - Vector2.ONE * FIRE_DRY, Vector2.ONE * FIRE_DRY * 2.0))
	for r in rects:
		for j in range(maxi(0, floori((r.position.y - Z0) / TEXEL)), mini(H, ceili((r.end.y - Z0) / TEXEL))):
			for i in range(maxi(0, floori((r.position.x - X0) / TEXEL)), mini(W, ceili((r.end.x - X0) / TEXEL))):
				data[(j * W + i) * 4] = 0               # the hollow
				data[(j * W + i) * 4 + 2] = 0           # the bank (a site by a pond does not flood)


# --- the two pictures ---------------------------------------------------------------------------------------------------------------

func _build_vps() -> void:
	for i in 2:
		var v := SubViewport.new()
		v.name = "Cover%d" % i
		v.size = Vector2i(W * 4, H)
		v.disable_3d = true
		v.transparent_bg = true
		v.use_hdr_2d = true
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED
		v.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
		var m := ShaderMaterial.new()
		m.shader = SimShader
		m.set_shader_parameter("grid", Vector2(W, H))
		m.set_shader_parameter("rect", Vector4(X0, Z0, W * TEXEL, H * TEXEL))
		var r := ColorRect.new()
		r.size = Vector2(W * 4, H)
		r.material = m
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(r)
		add_child(v)
		_vp.append(v)
		_mat.append(m)
	_mat[0].set_shader_parameter("prev", _vp[1].get_texture())
	_mat[1].set_shader_parameter("prev", _vp[0].get_texture())
	# the probe: 4 points x 4 tiles, read back asynchronously
	_probe_vp = SubViewport.new()
	_probe_vp.name = "CoverProbe"
	_probe_vp.size = Vector2i(PROBE_N * 4, 1)
	_probe_vp.disable_3d = true
	_probe_vp.transparent_bg = true
	_probe_vp.use_hdr_2d = true
	_probe_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_probe_mat = ShaderMaterial.new()
	_probe_mat.shader = ProbeShader
	var pr := ColorRect.new()
	pr.size = Vector2(PROBE_N * 4, 1)
	pr.material = _probe_mat
	pr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_probe_vp.add_child(pr)
	add_child(_probe_vp)
	# the save's snapshot: the cover drawn into an 8-bit picture (read back a few times an hour of play)
	_snap_vp = SubViewport.new()
	_snap_vp.name = "CoverSnap"
	_snap_vp.size = Vector2i(W * 4, H)
	_snap_vp.disable_3d = true
	_snap_vp.transparent_bg = true
	_snap_vp.use_hdr_2d = false
	_snap_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var sm := ShaderMaterial.new()
	sm.shader = CopyShader
	var sr := ColorRect.new()
	sr.size = Vector2(W * 4, H)
	sr.material = sm
	sr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_snap_vp.add_child(sr)
	add_child(_snap_vp)


## The picture every material reads now.
func texture() -> Texture2D:
	return _vp[1 - _flip].get_texture() if not _vp.is_empty() else null


# --- marks --------------------------------------------------------------------------------------------------------------------------

## A mark on the ground at `at` (xz) of radius r: channel name -> amount (the surface_cover names: snow, water, ash, ice, char, heat, dust,
## litter, blood, void, glow, strip, hue, cracks, drain, flat). Laid at the next step (16 a step; the rest wait their turn).
func add_mark(at: Vector2, r: float, ch: Dictionary) -> void:
	if _queue.size() > 64:
		_queue.pop_front()
	var v := _vecs(ch, 1.0)
	# a strike's scar or a fire's ring smoulders a while: smoke rises from it (a ring of 8, the oldest goes)
	if float(ch.get("heat", 0.0)) >= 0.9 and r >= 2.5:
		_smoke[_smoke_i] = Vector4(at.x, at.y, r, 75.0)
		_smoke_i = (_smoke_i + 1) % _smoke.size()
	_queue.append([Vector4(at.x, at.y, maxf(r, TEXEL * 0.75), 0.0), v[0], v[1], v[2], v[3]])
	for k in 4:
		if (v[k] as Vector4).length_squared() > 0.0:
			_since[k] = 0.0
	if (v[2] as Vector4).z > 0.0:
		_since[3] = 0.0


## A fire's warmth: the snow and frost within r of it melt (a clearing, not a mark: mode 1 in the pass).
func add_clear(at: Vector2, r: float) -> void:
	if _queue.size() > 64:
		return
	_queue.append([Vector4(at.x, at.y, r, 1.0), Vector4(0.6, 0.0, 0.0, 0.6), Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])


## A COVER dictionary as the four tile vectors, scaled by k (hue is not scaled).
static func _vecs(ch: Dictionary, k: float) -> Array:
	return [Vector4(float(ch.get("snow", 0.0)), float(ch.get("water", 0.0)), float(ch.get("ash", 0.0)), float(ch.get("ice", 0.0))) * k,
		Vector4(float(ch.get("char", 0.0)), float(ch.get("heat", 0.0)), float(ch.get("dust", 0.0)), float(ch.get("litter", 0.0))) * k,
		Vector4(float(ch.get("blood", 0.0)), float(ch.get("void", 0.0)), float(ch.get("glow", 0.0)), float(ch.get("strip", 0.0))) * k,
		Vector4(float(ch.get("hue", 0.0)), float(ch.get("cracks", 0.0)) * k, float(ch.get("drain", 0.0)) * k, float(ch.get("flat", 0.0)) * k)]


# --- every frame / every step -------------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		RenderingServer.global_shader_parameter_set("cover_eye", cam.global_position)
	_falling(delta)
	_light()
	_ghosts(delta)
	_smoulder(delta, cam)
	_room_t -= delta
	if _room_t <= 0.0 and cam != null:
		_room_t = TickPhase.next(_room_t, 0.5)
		_rooms(cam.global_position)
	if not land_ready:
		if _land_task < 0:
			_land_start(delta)
		elif WorkerThreadPool.is_group_task_completed(_land_task):
			_land_done()
		return
	_acc += delta
	_snap_t -= delta
	if _snap_t <= 0.0 and not _snap_busy:
		_snap_t = TickPhase.next(_snap_t, SAVE_EVERY)
		_snapshot()
	_probe_t -= delta
	if _probe_t <= 0.0 and not _probe_busy:
		_probe_t = TickPhase.next(_probe_t, PROBE_EVERY)
		_probe(cam)
	if _acc < STEP_EVERY / maxf(speed, 1.0) and not _wipe:
		return
	var dsp := float(director.get("speed")) if director != null else 1.0
	var dt_min := _acc * speed * dsp / 60.0
	_acc = 0.0
	_step(dt_min, cam)


## The light's ask of the surfaces (WxState.light: docs/world_aaa/weather_lighting.md): wet_spec, sparkle and ember glow, multipliers
## (1 on a clear night, wx_light.gd blends them), and the flash. Never written here.
func _light() -> void:
	var d: Dictionary = WxState.light
	var v := Vector4(float(d.wet_spec), float(d.sparkle), maxf(float(d.flash), WxState.flash), float(d.ember))
	if (v - _light_sent).length_squared() > 0.000001:
		_light_sent = v
		RenderingServer.global_shader_parameter_set("cover_light", v)


## Smoke from fresh scars and burnt rings (strikes, impacts, grass fires) for a minute or so, near the camera only.
func _smoulder(delta: float, cam: Camera3D) -> void:
	_smoke_t -= delta
	if _smoke_t > 0.0 or cam == null:
		return
	_smoke_t = TickPhase.next(_smoke_t, 0.35)
	var cp := cam.global_position
	for i in _smoke.size():
		var s := _smoke[i]
		if s.w <= 0.0:
			continue
		s.w -= 0.35
		_smoke[i] = s
		if Vector2(s.x - cp.x, s.y - cp.z).length() > 90.0 or _rng.randf() > s.w / 75.0:
			continue
		var a := _rng.randf() * TAU
		var q := Vector3(s.x + cos(a) * s.z * 0.5 * _rng.randf(), 0.0, s.y + sin(a) * s.z * 0.5 * _rng.randf())
		q.y = RL.height_at(q.x, q.z) + 0.3
		NightFx.burst(q, Color(0.8, 0.82, 0.88, 0.45), "steam", Vector3.UP)


## A ghost mist walks: prints in pale light appear one after another near the wanderer, as if someone unseen were crossing, and fade.
func _ghosts(delta: float) -> void:
	var gw := WxState.get_w("ghost_mist")
	if gw < 0.35:
		_ghost_p = Vector3.INF
		return
	_ghost_t -= delta
	if _ghost_t > 0.0:
		return
	_ghost_t = TickPhase.next(_ghost_t, 0.62)
	if _rw == null or not is_instance_valid(_rw):
		_rw = get_tree().root.find_child("ReactiveWorld", true, false)
	var rw := _rw
	if rw == null or rw.get("prints") == null:
		return
	var player := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if player == null:
		return
	var pp := player.global_position
	if _ghost_p == Vector3.INF or _ghost_p.distance_to(pp) > 22.0:
		var a := _rng.randf() * TAU
		_ghost_p = pp + Vector3(cos(a), 0.0, sin(a)) * _rng.randf_range(5.0, 10.0)
		_ghost_yaw = a + PI * 0.5 + _rng.randf_range(-0.6, 0.6)
	_ghost_yaw += _rng.randf_range(-0.25, 0.25)
	var fwd := Vector3(-sin(_ghost_yaw), 0.0, -cos(_ghost_yaw))
	_ghost_p += fwd * 0.75
	_ghost_side = not _ghost_side
	var side := Vector3.UP.cross(fwd).normalized() * (0.13 if _ghost_side else -0.13)
	rw.prints.lay_ghost(_ghost_p + side, _ghost_yaw, _ghost_side)


## The six rooms nearest the camera (Interiors): under their roofs no weather lies (cover_sheltered in the include).
func _rooms(cp: Vector3) -> void:
	var rooms := Interiors.rooms()
	var near: Array = []
	for id: String in rooms:
		var r: Dictionary = rooms[id]
		var inv: Transform3D = r.inv
		var t := inv.affine_inverse()
		var d := t.origin.distance_squared_to(cp)
		if d < 90.0 * 90.0:
			near.append([d, t, r.half])
	near.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var key := ""
	var cols: Array[Vector4] = []
	for i in 6:
		if i < near.size():
			var t2: Transform3D = near[i][1]
			var h: Vector3 = near[i][2]
			var yaw := atan2(t2.basis.x.z, t2.basis.x.x) * -1.0
			cols.append(Vector4(t2.origin.x, t2.origin.y, t2.origin.z, yaw))
			cols.append(Vector4(h.x, h.y, h.z, 1.0))
			key += "%d,%d;" % [int(t2.origin.x * 10.0), int(t2.origin.z * 10.0)]
		else:
			cols.append(Vector4.ZERO)
			cols.append(Vector4.ZERO)
	if key == _room_key:
		return
	_room_key = key
	for m in 3:
		var pr := Projection(cols[m * 4], cols[m * 4 + 1], cols[m * 4 + 2], cols[m * 4 + 3])
		RenderingServer.global_shader_parameter_set("cover_rooms%d" % m, pr)


## What is falling round the camera now (the eased weights): snow sparkles fresh and fills prints, rain rings the puddles, ash and dust dust
## the people. The shaders get what falls over the open land (cover_character takes out what stands under a roof: with the camera in a
## room everybody in the street was dry, and the trader under his awning was as white as they); WxState what falls where he is.
func _falling(delta: float) -> void:
	var w := WxState.w
	var snow := float(w.get("blizzard", 0.0)) + 0.35 * float(w.get("freezing_sleet", 0.0)) + 0.3 * float(w.get("hailstorm", 0.0))
	var rain := WxState.wet
	if weather != null:
		var st: Variant = weather.get("state")
		if st is Dictionary:
			rain = maxf(rain, float((st as Dictionary).get("rain", 0.0)))
	var ash := float(w.get("ash_storm", 0.0)) + 0.5 * float(w.get("ember_hail", 0.0))
	var dust := float(w.get("dust_storm", 0.0)) + 0.4 * float(w.get("tornado", 0.0))
	var tgt := Vector4(clampf(snow, 0.0, 1.0), clampf(rain, 0.0, 1.0), clampf(ash, 0.0, 1.0), clampf(dust, 0.0, 1.0))
	var k := 1.0 - exp(-delta / 0.8)
	var nf := _fall.lerp(tgt, k)
	if (nf - _fall).length_squared() > 0.00001 or (tgt.length_squared() == 0.0 and _fall.length_squared() > 0.0):
		_fall = nf if nf.length_squared() > 0.00001 else Vector4.ZERO
		RenderingServer.global_shader_parameter_set("cover_fall", _fall)
	WxState.snowfall = _fall.x * (1.0 - Reg.indoor)
	WxState.ashfall = _fall.z * (1.0 - Reg.indoor)


func _step(dt_min: float, cam: Camera3D) -> void:
	_set_tier()
	var cp := cam.global_position if cam != null else Vector3.ZERO
	var n := 0
	# the director's bodies
	if director != null:
		for e: Dictionary in director.events:
			if n >= MAX_EV - 1:
				break
			var id := String(e.id)
			var env := float(e.get("env", 0.0))
			if env <= 0.01 or not Kinds.COVER.has(id):
				continue
			var cov: Dictionary = Kinds.COVER[id]
			var c: Vector2 = e.c
			var r := float(e.r)
			n = _add_event(n, c, r, float(cov.get("spread", 0.0)), cov, env)
			if cov.has("core") and n < MAX_EV:
				var core: Dictionary = cov.core
				n = _add_event(n, c, float(core.get("r", 20.0)), 0.0, core, env)
			_spots(id, cov, c, r, env, dt_min, cp)
	# the old slow front underneath (core/life/wildlife/weather.gd): its rain wets the land, its frost rimes it
	if weather != null and n < MAX_EV:
		var st: Variant = weather.get("state")
		var rain := float((st as Dictionary).get("rain", 0.0)) if st is Dictionary else 0.0
		var frost := clampf(float(WxState.ground_frost), 0.0, 1.0)
		# the sleet front lies as slush (24 Dec: the cover took the ground's own rime over, and its rain put the rime out: a cold rain that
		# "slushes the ground white" left it as black as any other)
		var slush := 0.2 * float(Reg.fx.get("sleet", 0.0)) * smoothstep(0.2, 0.6, rain)
		if rain > 0.05 or frost > 0.05:
			# (rain is no rime: ground frost held the water's ice up through a downpour, white crazed sheets on every pool in the rain:
			# the tour, 1 Dec, 096/183/225/307; a cold rain that freezes is the sleet's and the hail's, above)
			n = _add_event(n, Vector2.ZERO, 0.0, 0.2, {"water": rain * 0.8, "ice": frost * 0.6 * (1.0 - smoothstep(0.08, 0.4, rain)), "snow": slush}, 1.0)
	for k in 4:
		_since[k] = float(_since[k]) + dt_min
	# the lit fires near the camera keep the snow and frost off round them (a brazier's bowl, a hearth's yard), every fourth step
	_fire_k += 1
	if _fire_k % 4 == 0 and float(_since[0]) < LINGER[0]:
		var nf := 0
		for i in Reg.size():
			if nf >= 6:
				break
			if Reg.on[i] == 0 or int(Reg.kind[i]) != Reg.Kind.FIRE:
				continue
			var fp: Vector3 = Reg.pos[i]
			if Vector2(fp.x - cp.x, fp.z - cp.z).length() < 90.0:
				add_clear(Vector2(fp.x, fp.z), 4.0)
				nf += 1
	# marks
	var m := mini(_queue.size(), MAX_ST)
	for i in m:
		var q: Array = _queue[i]
		_st_pos[i] = q[0]
		_st_a[i] = q[1]
		_st_b[i] = q[2]
		_st_c[i] = q[3]
		_st_d[i] = q[4]
	_queue = _queue.slice(m)
	# which tiles hold anything (a clear night reads nothing in any material)
	var on := Vector4(1.0 if float(_since[0]) < LINGER[0] else 0.0, 1.0 if float(_since[1]) < LINGER[1] else 0.0,
		1.0 if float(_since[2]) < LINGER[2] else 0.0, 1.0 if float(_since[3]) < LINGER[3] else 0.0)
	if _seed_img != null:
		on = Vector4.ONE
	var mat := _mat[_flip]
	mat.set_shader_parameter("dt_min", clampf(dt_min + _seed_age, 0.0, 150.0))
	_seed_age = 0.0
	mat.set_shader_parameter("wind", WxState.dir)
	mat.set_shader_parameter("ev_n", n)
	mat.set_shader_parameter("ev_pos", _ev_pos)
	mat.set_shader_parameter("ev_a", _ev_a)
	mat.set_shader_parameter("ev_b", _ev_b)
	mat.set_shader_parameter("ev_c", _ev_c)
	mat.set_shader_parameter("ev_d", _ev_d)
	mat.set_shader_parameter("st_n", m)
	mat.set_shader_parameter("st_pos", _st_pos)
	mat.set_shader_parameter("st_a", _st_a)
	mat.set_shader_parameter("st_b", _st_b)
	mat.set_shader_parameter("st_c", _st_c)
	mat.set_shader_parameter("st_d", _st_d)
	mat.set_shader_parameter("wipe", 1.0 if _wipe else 0.0)
	if _seed_img != null:
		mat.set_shader_parameter("seed_tex", ImageTexture.create_from_image(_seed_img))
		mat.set_shader_parameter("seeded", 1.0)
		_seed_img = null
	else:
		mat.set_shader_parameter("seeded", 0.0)
	_wipe = false
	_vp[_flip].render_target_update_mode = SubViewport.UPDATE_ONCE
	# the global is set ONCE (a texture global re-queues every material reading it): the last step's picture is copied into the mirror
	if _mirror == null:
		_mirror = RdMirror.new("cover_tex")
	if steps > 0:
		_mirror.sync(_vp[1 - _flip].get_texture())
	if on != _on:
		_on = on
		RenderingServer.global_shader_parameter_set("cover_on", on)
	_flip = 1 - _flip
	steps += 1


func _add_event(n: int, c: Vector2, r: float, spread: float, cov: Dictionary, k: float) -> int:
	var v := _vecs(cov, k)
	var any := false
	for t in 4:
		var vt: Vector4 = v[t]
		if t == 3:
			vt.x = 0.0
		if vt.length_squared() > 0.0:
			_since[t] = 0.0
			any = true
	if (v[2] as Vector4).z > 0.0:
		_since[3] = 0.0                       # the glow's colour lives in tile 3: read it wherever anything glows
	if not any:
		return n
	_ev_pos[n] = Vector4(c.x, c.y, r, spread)
	_ev_a[n] = v[0]
	_ev_b[n] = v[1]
	_ev_c[n] = v[2]
	_ev_d[n] = v[3]
	return n + 1


## Marks a kind lays at random inside its body near the wanderer: ember holes, cinders smouldering, grass fires that spread.
func _spots(id: String, cov: Dictionary, c: Vector2, r: float, env: float, dt_min: float, cp: Vector3) -> void:
	var sp: Dictionary = cov.get("spots", {})
	if sp.is_empty():
		return
	for kind: String in sp:
		var key := id + ":" + kind
		var acc := float(_spot_acc.get(key, 0.0)) + float(sp[kind]) * env * dt_min
		while acc >= 1.0:
			acc -= 1.0
			var ang := _rng.randf() * TAU
			var d := sqrt(_rng.randf()) * 45.0
			var p := Vector2(cp.x, cp.z) + Vector2(cos(ang), sin(ang)) * d
			if (r > 0.0 and p.distance_to(c) > r) or not wild(p):
				continue
			match kind:
				"burn":
					add_mark(p, _rng.randf_range(1.4, 2.6), {"char": 0.95, "heat": 1.0, "ash": 0.3})
				"cinder":
					add_mark(p, _rng.randf_range(1.2, 2.2), {"char": 0.5, "heat": 0.9})
				"fire":
					var bolts: Variant = weather.get("wx_bolts") if weather != null else null
					if bolts != null:
						bolts.grass_fire(Vector3(p.x, RL.height_at(p.x, p.y), p.y))
		_spot_acc[key] = acc


# --- the probe under the wanderer ---------------------------------------------------------------------------------------------------

func _probe(cam: Camera3D) -> void:
	var player := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	var pp := player.global_position if player != null else (cam.global_position if cam != null else Vector3.ZERO)
	_pts[0] = Vector4(pp.x, pp.z, 0.0, 0.0)
	_probe_mat.set_shader_parameter("pts", _pts)
	_probe_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var rd := RenderingServer.get_rendering_device()
	if rd == null:
		_ground_from(PackedFloat32Array())
		return
	_probe_busy = true
	# read it once the picture is drawn (next frame), on the render thread, asynchronously (no stall)
	get_tree().process_frame.connect(_probe_read, CONNECT_ONE_SHOT)


func _probe_read() -> void:
	var rid := _probe_vp.get_texture().get_rid()
	RenderingServer.call_on_render_thread(_probe_rt.bind(rid))


func _probe_rt(rid: RID) -> void:
	var rd := RenderingServer.get_rendering_device()
	var t := RenderingServer.texture_get_rd_texture(rid)
	if rd == null or not t.is_valid():
		_probe_done.call_deferred(PackedByteArray())
		return
	var err := rd.texture_get_data_async(t, 0, func(data: PackedByteArray) -> void: _probe_done.call_deferred(data))
	if err != OK:
		_probe_done.call_deferred(PackedByteArray())


func _probe_done(data: PackedByteArray) -> void:
	_probe_busy = false
	var out := PackedFloat32Array()
	var px := PROBE_N * 4
	if data.size() >= px * 8:
		out.resize(16)
		for i in 16:
			out[i] = data.decode_half(i * 2)
	elif data.size() >= px * 4:
		out.resize(16)
		for i in 16:
			out[i] = float(data[i]) / 255.0
	_ground_from(out)


## The wanderer's footing from the cover under him: what he walks on, how fast, how slick, how loud. Under a roof or walled in
## (WxState.shelter), or more than 4 m below the land's surface (a cave, a deep hall, the crypt), the cover above is not his ground:
## bare footing (30 Nov, WX-12: the probe samples x and z only, so after a blizzard he was slowed, muffled and slid on the snow and ice
## lying on the slope over the tavern, a cave or a hall). A glazed puddle is ice, not a splash.
func _ground_from(v: PackedFloat32Array) -> void:
	if v.size() < 16:
		v = PackedFloat32Array([0.0, WxState.ground_wet * 0.5, 0.0, WxState.ground_frost * 0.5, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	var pl := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D if is_inside_tree() else null
	if WxState.shelter > 0.5 or WxState.cover > 0.5 or (pl != null and pl.global_position.y < RL.height_at(pl.global_position.x, pl.global_position.z) - 4.0):
		v = PackedFloat32Array()
		v.resize(16)
	WxState.here = v
	var snow := v[0]
	var water := v[1]
	var ash := v[2]
	var ice := v[3]
	var surf := ""
	if snow > 0.3:
		surf = "snow"
	elif ice > 0.55:
		surf = "ice"
	elif water > 0.62:
		surf = "puddle"
	elif ash > 0.35:
		surf = "ash"
	elif water > 0.3:
		surf = "mud"
	elif v[6] > 0.4:
		surf = "dust"
	WxState.underfoot = surf
	# deep snow drags a little, mud and flood a little less; readable, small (at most 15 %)
	WxState.ground_speed = clampf(1.0 - 0.15 * smoothstep(0.25, 1.0, snow) - 0.06 * smoothstep(0.45, 0.9, water), 0.85, 1.0)
	# puddles and mud splash (louder: the foes hear him further), fresh snow and deep ash muffle
	var loud := 1.0 + 0.25 * smoothstep(0.45, 0.8, water) + 0.1 * smoothstep(0.5, 0.9, ice) - 0.15 * smoothstep(0.35, 0.9, snow) - 0.15 * smoothstep(0.3, 0.8, ash)
	WxState.heard = clampf(loud, 0.8, 1.25)
	# ice is slick on a slope: a small push down it
	var player := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D if is_inside_tree() else null
	var slip := Vector3.ZERO
	if player != null and ice > 0.4:
		var p := player.global_position
		var gx := RL.height_at(p.x + 1.0, p.z) - RL.height_at(p.x - 1.0, p.z)
		var gz := RL.height_at(p.x, p.z + 1.0) - RL.height_at(p.x, p.z - 1.0)
		var g := Vector2(gx, gz) * 0.5
		if g.length() > 0.12:
			var down := -g.normalized() * smoothstep(0.12, 0.6, g.length()) * smoothstep(0.4, 0.9, ice) * 1.6
			slip = Vector3(down.x, 0.0, down.y)
	WxState.slip = slip + WxState.drag


# --- the save (small and bounded: one file a slot, the last snapshot, 8 bits a channel, zstd) ----------------------------------------

func _night_no() -> int:
	return int(Travel.story.get("night_no", 0)) if Travel.get("story") is Dictionary else 0


## A saved cover for this slot lies again where it lay (a Continue keeps the snow); from an earlier night it is aged by the nights
## between (the scorch and the eaten fields outlast a night, the snow does not). No save game: the file is stale (a new game or an
## erased slot) and goes.
func _restore() -> void:
	var path := SaveDir.slot_path(SaveDir.slot, SAVE_FILE)
	if not FileAccess.file_exists(path):
		return
	if not FileAccess.file_exists(SaveDir.slot_path(SaveDir.slot, "savegame.cfg")) or "--no-cover-save" in OS.get_cmdline_user_args():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var head: Variant = f.get_var()
	if not (head is Dictionary) or int(head.get("v", 0)) != SAVE_VERSION or int(head.get("w", 0)) != W or int(head.get("h", 0)) != H or int(head.get("night", -1)) > _night_no():
		return
	# a night (or more) has passed since: the cover ages that long at the first step (snow is gone, the scorch and the eaten land linger)
	_seed_age = clampf(float(_night_no() - int(head.get("night", 0))) * 25.0, 0.0, 120.0)
	var n := int(head.get("n", 0))
	var comp := f.get_buffer(int(head.get("len", 0)))
	f.close()
	var raw := comp.decompress(n, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != W * 4 * H * 4:
		return
	_seed_img = Image.create_from_data(W * 4, H, false, Image.FORMAT_RGBA8, raw)
	_wipe = false
	for k in 4:
		_since[k] = 0.0


func _snapshot() -> void:
	if RenderingServer.get_rendering_device() == null or "--no-cover-save" in OS.get_cmdline_user_args():
		return
	if _on == Vector4.ZERO:
		return
	_snap_busy = true
	_snap_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	get_tree().process_frame.connect(_snap_read, CONNECT_ONE_SHOT)


func _snap_read() -> void:
	RenderingServer.call_on_render_thread(_snap_rt.bind(_snap_vp.get_texture().get_rid()))


func _snap_rt(rid: RID) -> void:
	var rd := RenderingServer.get_rendering_device()
	var t := RenderingServer.texture_get_rd_texture(rid)
	if rd == null or not t.is_valid() or rd.texture_get_data_async(t, 0, func(data: PackedByteArray) -> void: _snap_done.call_deferred(data)) != OK:
		_snap_done.call_deferred(PackedByteArray())


func _snap_done(data: PackedByteArray) -> void:
	_snap_busy = false
	if data.size() != W * 4 * H * 4 or not is_inside_tree():
		return
	var comp := data.compress(FileAccess.COMPRESSION_ZSTD)
	var path := SaveDir.slot_path(SaveDir.slot, SAVE_FILE)
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_var({"v": SAVE_VERSION, "w": W, "h": H, "night": _night_no(), "n": data.size(), "len": comp.size()})
	f.store_buffer(comp)
	f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".tmp"), ProjectSettings.globalize_path(path))
	saved += 1


# --- debugging and captures ---------------------------------------------------------------------------------------------------------

## Bare ground at the next step.
func wipe() -> void:
	_wipe = true
	for k in 4:
		_since[k] = 1e9
