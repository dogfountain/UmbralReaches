extends Node
## FAR MOON SHADOWS (30 Nov, the visuals audit VIS-4). The moon's shadow map reaches 22-44 m (LightPolicy.MOON_FAR, cut for cost on
## 14 Nov, not to be widened): past it nothing shaded anything, so ridges and woods at 60 m and 300 m had one value and distance read
## as a flat plane. This bakes, once per moon move, a mask over the whole Realm at 4 m a texel from the terrain's own height grid and
## the tall trees' crowns (FarDetail.crown_tops, the canopy shells' list), with the horizon ring round it, marched toward the moon, and the ground shader takes the
## moon's light off by it past the map's reach (realm_ground.gdshaderinc light(), crossfaded as the map fades out).
##
## The mask is a shadow HEIGHT, not lit/unlit: per texel R = how high over the ground (m) the shadow of everything up-moon reaches
## there (max over the steps k of occluder top - k x the ray's climb), G = the ground's height. A point at height y is in shadow
## while y - G < R, so the same texture would serve a crown's pixel as well as the ground's (the crowns' own shaders do not read it
## yet: they have no light() of their own; fix2_l3_render.md).
##
## Cost: no per-frame work. A bake is ~57 k texels x at most MAX_STEPS nearest reads (most stop early, when the ray has climbed past
## the highest occluder), on the worker pool in the background (rows in parallel), then one RGF texture upload. It is redone when the
## moon has turned more than ~0.8 deg (checked once a second), so a few times an hour of game time. Off with Shadows Off (as the
## near shadows are) and in headless runs (terrain_tiles.gd makes it). Built by terrain_tiles.gd after each cut; no class_name.

const FarDetail := preload("res://core/world/far_detail.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const EVERY := 2                         ## every second grid vertex: the 2 m grid read at 4 m
const MAX_STEPS := 64                    ## 256 m of march at 4 m a step
const RING := 32                         ## texels of the horizon ring kept round the grid as occluders only (RealmLand's ring is 128 m wide)
const TURN_DOT := 0.9999                 ## re-bake when the moon has turned more than ~0.8 deg
const LOOK := 1.0                        ## s between looks at the moon
const R_LO := -64.0                      ## the stored shadow height is clamped to this range (m over the ground)
const R_HI := 256.0
## (9 Dec, 4K pass: a high-priority group on every thread held the pool ~20 ms, so the frame's own high-priority groups
## (FrameJobs, the render thread's culling) queued behind it: the 19-25 ms frame every ~32 s. Low priority on two threads:
## the bake takes longer in the background, the frame's groups keep the rest of the pool.)
const BAKE_THREADS := 2

var _w := 0
var _h := 0
var _x0 := 0.0
var _z0 := 0.0
var _cell := 4.0
var _occ := PackedFloat32Array()         ## occluder tops, the grid with RING more texels on every side: the ground, raised to the crowns' tops under them
var _gnd := PackedFloat32Array()         ## the bare ground
var _occ_max := 0.0
var _tex: ImageTexture
var _baked := Vector3.ZERO               ## the moon direction of the texture now up
var _job := -1                           ## the worker group task, or -1
var _job_dir := Vector3.ZERO
var _rows: Array = []                    ## each row's PackedFloat32Array (R, G pairs) from the job
var _stop := [false]                     ## set at exit: the job's rows not yet begun skip (shared with the job, not a node)
var _t := 0.0
var _on := false
var moon: DirectionalLight3D             ## the zone's Moon (terrain_tiles.gd sets it): toward the moon is its +z, as light_director reads it


## The terrain's grid (terrain space = world: the Realm's terrain is not moved) and its vertices, row-major nx x nz. `ring`: the horizon
## ring's meshes round it (4 m lattice): its range stands 30-90 m over the land's edge and shades it.
func setup(verts: PackedVector3Array, nx: int, nz: int, x0: float, z0: float, step: float, ring: Array) -> void:
	name = "FarShadow"
	_w = (nx - 1) / EVERY + 1
	_h = (nz - 1) / EVERY + 1
	_x0 = x0
	_z0 = z0
	_cell = step * EVERY
	_gnd.resize(_w * _h)
	var ow := _w + RING * 2
	var oh := _h + RING * 2
	_occ.resize(ow * oh)
	_occ.fill(-1.0e6)
	for mi: MeshInstance3D in ring:
		for v: Vector3 in (mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			var ri := roundi((v.x - _x0) / _cell) + RING
			var rj := roundi((v.z - _z0) / _cell) + RING
			if ri >= 0 and rj >= 0 and ri < ow and rj < oh:
				_occ[rj * ow + ri] = v.y
	for j in _h:
		for i in _w:
			var y := verts[(j * EVERY) * nx + i * EVERY].y
			_gnd[j * _w + i] = y
			_occ[(j + RING) * ow + i + RING] = y
	# the crowns: [base, height, radius, conifer] (FarDetail.note_crowns); a tree is a column up to its top over its crown's spread
	for e: Array in FarDetail.crown_tops:
		var base: Vector3 = e[0]
		var top := base.y + float(e[1])
		var r := float(e[2])
		var ci := (base.x - _x0) / _cell
		var cj := (base.z - _z0) / _cell
		var rc := r / _cell
		for j in range(maxi(int(floor(cj - rc)), 0), mini(int(ceil(cj + rc)), _h - 1) + 1):
			for i in range(maxi(int(floor(ci - rc)), 0), mini(int(ceil(ci + rc)), _w - 1) + 1):
				if Vector2(float(i) - ci, float(j) - cj).length() <= rc:
					var k := (j + RING) * ow + i + RING
					_occ[k] = maxf(_occ[k], top)
	_occ_max = -INF
	for v in _occ:
		_occ_max = maxf(_occ_max, v)
	# texel centres on the grid's vertices: uv = (xz - (x0, z0) + cell / 2) / (size x cell)
	RenderingServer.global_shader_parameter_set(&"far_shadow_rect", Vector4(_x0 - _cell * 0.5, _z0 - _cell * 0.5, 1.0 / (_w * _cell), 1.0 / (_h * _cell)))
	_t = TickPhase.first(self, LOOK)


func _exit_tree() -> void:
	if _job >= 0:
		_stop[0] = true                                            # the rows not begun return at once: the wait is short
		WorkerThreadPool.wait_for_group_task_completion(_job)      # its rows write into _rows: never leave it running past us
		_job = -1
	RenderingServer.global_shader_parameter_set(&"far_shadow_on", 0.0)


func _process(delta: float) -> void:
	if _job >= 0 and WorkerThreadPool.is_group_task_completed(_job):
		WorkerThreadPool.wait_for_group_task_completion(_job)
		_job = -1
		_upload()
	_t -= delta
	if _t > 0.0:
		return
	_t = TickPhase.next(_t, LOOK)
	var on := Settings.shadow_quality > 0
	if moon == null or not is_instance_valid(moon):
		_on = false
		RenderingServer.global_shader_parameter_set(&"far_shadow_on", 0.0)
		return
	var d := moon.global_basis.z          # (not global_shader_parameter_get: that stalls on the render thread)
	on = on and d.y > 0.06                 # (a moon on the horizon: its light is gone; nothing to shade)
	if on != _on:
		_on = on
		RenderingServer.global_shader_parameter_set(&"far_shadow_on", 1.0 if on and _tex != null else 0.0)
	if not on or _job >= 0 or _w == 0:
		return
	d = d.normalized()
	if _tex != null and d.dot(_baked) > TURN_DOT:
		return
	_bake(d)


## Start a bake toward `d` (toward the moon, unit) on the worker pool; _process uploads it when it is done.
func _bake(d: Vector3) -> void:
	_job_dir = d
	var hz := Vector2(d.x, d.z)
	var hl := hz.length()
	if hl < 0.001:
		hz = Vector2(1.0, 0.0)            # the moon overhead: no shadow leans anywhere; any direction, the climb is huge
		hl = 0.001
	var dir := hz / hl                     # one cell a step, toward the moon
	var rise := _cell * d.y / hl           # metres the ray climbs per step
	_rows = []
	_rows.resize(_h)
	var w := _w
	var ow := _w + RING * 2
	var oh := _h + RING * 2
	var occ := _occ
	var gnd := _gnd
	var top := _occ_max
	var rows := _rows
	_stop = [false]
	var stop := _stop
	_job = WorkerThreadPool.add_group_task(func(j: int) -> void:
		if stop[0]:
			return
		var row := PackedFloat32Array()
		row.resize(w * 2)
		for i in w:
			var h0: float = gnd[j * w + i]
			var s := R_LO + h0
			var fx := float(i + RING)
			var fz := float(j + RING)
			for k in range(1, MAX_STEPS + 1):
				var climb := rise * float(k)
				if top - climb < h0 - 4.0:
					break                          # past the highest occluder: nothing further up-moon can shade this texel (under
				                                   # -1.9 m the ground reads fully lit)
				fx += dir.x
				fz += dir.y
				var ii := roundi(fx)
				var jj := roundi(fz)
				if ii < 0 or jj < 0 or ii >= ow or jj >= oh:
					break
				s = maxf(s, occ[jj * ow + ii] - climb)
			row[i * 2] = clampf(s - h0, R_LO, R_HI)
			row[i * 2 + 1] = h0
		rows[j] = row, _h, BAKE_THREADS, false, "far moon shadow")


func _upload() -> void:
	# (F0, 2 Dec: the rows were copied a float at a time, ~115,000 GDScript steps on the main thread whenever the moon had turned
	# 0.8 deg: the 17-19 ms frame of scripts about every 32 s in every window. A row is appended whole now.)
	var data := PackedFloat32Array()
	for j in _h:
		var row: PackedFloat32Array = _rows[j]
		data.append_array(row)
	_rows = []
	var img := Image.create_from_data(_w, _h, false, Image.FORMAT_RGF, data.to_byte_array())
	if _tex == null:
		_tex = ImageTexture.create_from_image(img)
		RenderingServer.global_shader_parameter_set(&"far_shadow_tex", _tex)
	else:
		_tex.update(img)
	_baked = _job_dir
	RenderingServer.global_shader_parameter_set(&"far_shadow_on", 1.0 if _on else 0.0)
