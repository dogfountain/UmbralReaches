extends RefCounted
## GroundMap: what the ground shader (world/realm/realm_ground.gdshaderinc) needs to know about a place that the terrain's
## vertex splat does not carry (docs/world_aaa/terrain_surfaces.md). Two small textures over the land's grid, 4 m a texel,
## built once after the land has settled (realm.gd, behind the loading cover; worker threads, ~tens of ms):
##   ground_map   r  shore: 1 at the water's edge, 0 by 12 m from it (the river, the lake, the fen's pools, the Well)
##                g  the nearest water's level, (y + 16) / 40 (the shader darkens and wets what lies a metre above it)
##                b  chalk: the southern downs, the Long Arches, the Cairns, the Moonbridge (chalk soil, white cliffs)
##                a  bone: the Ossuary, the Waiting Field, the Barrows (bone grit in the ground)
##   ground_tint  rgb  each region's colour identity (basis.md: "Colour and meaning"), / 2 (0.5 = no change)
##                a    town: a settlement square's paving is cobbles (dress_zones.pave_w), a ruin's stays flagstone
## The shader samples both with warped coordinates (no 4 m steps show). In headless runs nothing is drawn: skipped.
## Load by path (no class_name).

const RL := preload("res://core/world/realm/realm_land.gd")
const Zones := preload("res://core/world/realm/dress_zones.gd")

const STEP := 4.0
const WL_LO := -16.0
const WL_SPAN := 40.0
const NB_I: Array[int] = [1, -1, 0, 0, 1, 1, -1, -1]
const NB_J: Array[int] = [0, 0, 1, -1, 1, -1, 1, -1]
const SHORE_CELLS := 3                     ## the shore runs this many cells (12 m) out from the water
const CHALK := ["downs", "arches", "cairns", "moonbridge"]
const BONE := ["ossuary", "necropolis", "barrows", "kingsbarrows"]
## Region colour identity (multipliers; basis.md). A region not listed takes its biome's.
const TINT := {
	"hearth": Vector3(1.12, 1.0, 0.84), "glade": Vector3(0.84, 1.08, 1.06), "orchard": Vector3(0.9, 1.02, 1.04),
	"thornwood": Vector3(0.82, 0.9, 0.76), "henge": Vector3(0.94, 0.84, 0.76), "fen": Vector3(0.82, 0.96, 1.1),
	"mere": Vector3(0.84, 0.94, 1.14), "stillwater": Vector3(0.84, 0.96, 1.1), "barrows": Vector3(0.94, 0.96, 1.12),
	"ossuary": Vector3(0.98, 0.97, 1.1), "necropolis": Vector3(0.96, 0.96, 1.12), "moor": Vector3(1.14, 1.02, 0.78),
	"crags": Vector3(1.04, 0.97, 1.0), "plinth": Vector3(1.06, 0.98, 0.9), "quarry": Vector3(1.04, 0.98, 0.92),
	"anchorholds": Vector3(1.0, 0.95, 1.04), "summit": Vector3(0.98, 0.95, 1.06), "rift": Vector3(1.04, 0.94, 0.8),
	"foundry": Vector3(1.08, 0.92, 0.76), "downs": Vector3(0.96, 1.0, 1.06), "oak": Vector3(0.86, 1.02, 0.86),
	"well": Vector3(0.92, 0.96, 1.08), "weirford": Vector3(0.9, 1.06, 0.92), "sorrow": Vector3(0.84, 0.98, 0.9),
	"siege": Vector3(1.12, 0.94, 0.84), "chapel": Vector3(1.02, 0.98, 0.96), "holds": Vector3(1.06, 0.94, 1.08),
	"saltmarket": Vector3(1.04, 1.0, 0.94), "saltpans": Vector3(1.0, 1.0, 1.0), "road": Vector3(1.0, 1.0, 1.0),
	"greyfell": Vector3(0.98, 0.96, 1.04), "lanternwood": Vector3(0.84, 0.98, 0.94), "kingsbarrows": Vector3(1.08, 0.98, 0.94),
	"reedmere": Vector3(0.82, 0.98, 1.08), "fallow": Vector3(1.06, 1.04, 0.84), "arches": Vector3(0.96, 1.0, 1.06),
	"southwood": Vector3(0.86, 0.94, 0.8), "bellfall": Vector3(0.94, 0.94, 1.08), "lastlight": Vector3(1.04, 1.04, 0.88),
	"nave": Vector3(0.84, 0.94, 1.12), "cairns": Vector3(0.98, 0.98, 1.06),
}
const BIOME_TINT := {
	"meadow": Vector3(0.92, 1.05, 0.9), "heath": Vector3(1.08, 0.96, 1.04), "oldforest": Vector3(0.85, 0.95, 0.82),
	"fen": Vector3(0.84, 0.98, 1.1), "ash": Vector3(0.98, 0.92, 0.86), "crag": Vector3(1.02, 0.97, 1.02),
	"ruin": Vector3(0.98, 0.98, 1.06), "salt": Vector3(1.0, 1.0, 1.0), "glade": Vector3(0.84, 1.08, 1.06),
}

static var map_tex: ImageTexture
static var tint_tex: ImageTexture
static var rect := Vector4.ZERO              ## x0, z0, 1 / width, 1 / depth (what the shader's map_rect takes)


## Build the maps and hand them to the ground material (every tile and the ring share it: RealmLand.MAT).
static func apply(root: Node) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var t0 := Time.get_ticks_usec()
	var x0 := RL.GX0
	var z0 := RL.GZ0
	var nx := int(ceil((RL.GNX - 1) * RL.STEP / STEP)) + 1
	var nz := int(ceil((RL.GNZ - 1) * RL.STEP / STEP)) + 1
	Zones.squares()                          # its cache is filled once here, before the rows read it from threads
	var boxes: Array[Rect2] = []
	for r: Dictionary in RealmLayout.REGIONS:
		var bx: Rect2 = (r.rect as Rect2).grow(42.0) if r.has("rect") else Rect2(r.c, Vector2.ZERO).grow(float(r.r) * 1.4 + 1.0)
		for b: Dictionary in r.get("blobs", []):
			bx = bx.merge(Rect2(b.c, Vector2.ZERO).grow(float(b.r) * 1.4 + 1.0))
		boxes.append(bx)
	# per cell: water (1) and its level, the regions' channels and tint. Rows in parallel (pure reads), stitched after: a
	# packed array captured by a lambda is a copy, so each row hands its own arrays back through `rows` (an Array, shared)
	var rows: Array = []
	rows.resize(nz)
	var task := WorkerThreadPool.add_group_task(func(j: int) -> void:
		var z := z0 + j * STEP
		var rw := PackedByteArray()
		rw.resize(nx)
		var rwl := PackedFloat32Array()
		rwl.resize(nx)
		var rhh := PackedFloat32Array()
		rhh.resize(nx)
		var rreg := PackedFloat32Array()          # chalk, bone, town, tint r, g, b per cell
		rreg.resize(nx * 6)
		for i in nx:
			var x := x0 + i * STEP
			var k := i                   # (this row's cell)
			var wet := false
			for o: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				if RL.in_water(x + o.x, z + o.y):
					wet = true
					break
			rw[k] = 1 if wet else 0
			rwl[k] = RL.water_y_at(x, z)
			rhh[k] = RL.height_at(x, z)
			var chalk := 0.0
			var bone := 0.0
			var tint := Vector3.ZERO
			var tw := 0.0
			for ri in boxes.size():
				if not boxes[ri].has_point(Vector2(x, z)):
					continue
				var r: Dictionary = RealmLayout.REGIONS[ri]
				var w := RealmLayout.region_weight(r, x, z)
				if w <= 0.0:
					continue
				var id := String(r.id)
				if id in CHALK:
					chalk = maxf(chalk, w)
				if id in BONE:
					bone = maxf(bone, w)
				var tc: Vector3 = TINT.get(id, BIOME_TINT.get(String(r.get("biome", "meadow")), Vector3.ONE))
				tint += tc * w * w
				tw += w * w
			if tw < 0.05:
				tint += Vector3.ONE * (0.05 - tw)
				tw = 0.05
			tint /= tw
			var rb := k * 6
			rreg[rb] = chalk
			rreg[rb + 1] = bone
			rreg[rb + 2] = Zones.pave_w(x, z, 0.0)
			rreg[rb + 3] = tint.x
			rreg[rb + 4] = tint.y
			rreg[rb + 5] = tint.z
		rows[j] = [rw, rwl, rhh, rreg], nz)
	WorkerThreadPool.wait_for_group_task_completion(task)
	var t1 := Time.get_ticks_usec()
	var water := PackedByteArray()
	var wl := PackedFloat32Array()
	var hh := PackedFloat32Array()
	var reg := PackedFloat32Array()
	for row: Array in rows:
		water.append_array(row[0])
		wl.append_array(row[1])
		hh.append_array(row[2])
		reg.append_array(row[3])
	# shore: a breadth-first walk out from every water cell, SHORE_CELLS + 1 rings deep (only the band by the water is visited),
	# each cell keeping its nearest water cell (the distance is measured to it, and its level is the one the shore knows)
	var src := PackedInt32Array()
	src.resize(nx * nz)
	src.fill(-1)
	var queue := PackedInt32Array()
	for k in nx * nz:
		if water[k] == 1:
			src[k] = k
			queue.append(k)
	var reach := float(SHORE_CELLS + 1)
	var head := 0
	while head < queue.size():
		var k := queue[head]
		head += 1
		var s := src[k]
		var si := s % nx
		var sj := s / nx
		var i := k % nx
		var j := k / nx
		for o in 8:
			var ii: int = i + NB_I[o]
			var jj: int = j + NB_J[o]
			if ii < 0 or jj < 0 or ii >= nx or jj >= nz:
				continue
			var kk := jj * nx + ii
			if src[kk] >= 0:
				continue
			if Vector2(ii - si, jj - sj).length() > reach:
				continue
			src[kk] = s
			queue.append(kk)
	var bm := PackedByteArray()
	bm.resize(nx * nz * 4)
	var bt := PackedByteArray()
	bt.resize(nx * nz * 4)
	for k in nx * nz:
		var s := src[k]
		var d := 1e6 if s < 0 else Vector2(k % nx - s % nx, k / nx - s / nx).length()
		var shore := 1.0 - smoothstep(0.0, float(SHORE_CELLS), d)
		# the level a dry cell remembers is its nearest water's; far from any, the ground's own height less 4 m (never wet)
		var lv := wl[s] if s >= 0 else hh[k] - 4.0
		var b := k * 6
		var q := k * 4
		bm[q] = roundi(shore * 255.0)
		bm[q + 1] = roundi(clampf((lv - WL_LO) / WL_SPAN, 0.0, 1.0) * 255.0)
		bm[q + 2] = roundi(clampf(reg[b], 0.0, 1.0) * 255.0)
		bm[q + 3] = roundi(clampf(reg[b + 1], 0.0, 1.0) * 255.0)
		bt[q] = roundi(clampf(reg[b + 3] * 0.5, 0.0, 1.0) * 255.0)
		bt[q + 1] = roundi(clampf(reg[b + 4] * 0.5, 0.0, 1.0) * 255.0)
		bt[q + 2] = roundi(clampf(reg[b + 5] * 0.5, 0.0, 1.0) * 255.0)
		bt[q + 3] = roundi(clampf(reg[b + 2], 0.0, 1.0) * 255.0)
	map_tex = ImageTexture.create_from_image(Image.create_from_data(nx, nz, false, Image.FORMAT_RGBA8, bm))
	tint_tex = ImageTexture.create_from_image(Image.create_from_data(nx, nz, false, Image.FORMAT_RGBA8, bt))
	rect = Vector4(x0 - STEP * 0.5, z0 - STEP * 0.5, 1.0 / (nx * STEP), 1.0 / (nz * STEP))     # texel i's centre is cell i's point
	var m := load(RL.MAT) as ShaderMaterial
	if m != null:
		var sh := load(LightingQuality.terrain_shader()) as Shader     # the tier's variant (LightingQuality TERRAIN rows)
		if sh != null and m.shader != sh:
			m.shader = sh
		bind(m)
	print("GROUND_MAP %dx%d (4 m) in %.1f ms (rows %.1f)" % [nx, nz, (Time.get_ticks_usec() - t0) / 1000.0, (t1 - t0) / 1000.0])


## Set the maps on a ground material (the warm-up's copies take them too).
static func bind(m: ShaderMaterial) -> void:
	if map_tex == null:
		return
	m.set_shader_parameter("ground_map", map_tex)
	m.set_shader_parameter("ground_tint", tint_tex)
	m.set_shader_parameter("map_rect", rect)
	m.set_shader_parameter("map_wl", Vector2(WL_LO, WL_SPAN))
	# the White Pans' crust is analytic in the shader: its rect is the spread layout's (the uniform's default had stayed at the
	# pre-spread pans, so since 24 Nov the crust lay over Corvin's Mere and the pans were bare)
	var pans := RealmLayout.PANS
	m.set_shader_parameter("salt_rect", Vector4(pans.position.x, pans.position.y, pans.end.x, pans.end.y))
