extends SkeletonModifier3D
## The robe as real cloth (Luke, 26 Nov: "No clipping, only the body moving the robe", "the robe doesn't unnaturally stretch during
## any of these movements", "Wind and rain affect the wanderer's clothing ... these weather effects absolutely ignore legs").
## The coat's skirt below the waist (the coat tails with it) is a position-based cloth: a grid of particles laid on the garment's own
## surface at rest (COLS round him, ROWS from the waist to the hem; the front split open below where the panels part), simulated in
## the world with substeps every drawn frame:
##   * stretch held: every edge of the grid and both diagonals of every cell (shear) at its cut length (hard, both ways but a soft
##     give in compression), each particle
##     tethered to its waist point no further than down its own column (long-range attachments: no sag can grow the skirt);
##   * bend: the curvature along each row and down each column held toward the cut's (a linear bending model: a kink of one
##     particle is spread, not kept);
##   * the waistband pinned to the hips (two rows: a ghost row above the waist gives the drape its tangent);
##   * the body solid: capsules on the pelvis, the waist, thighs, shins, boots, toes, both forearms and hands and the staff,
##     fitted to his trousers and boots (core/anim/cloth_body.gd), swept between drawn frames, every particle and every edge's
##     midpoint pushed out of them each substep with friction (the legs carry the cloth, they never pass through it);
##   * forces: gravity, the body's motion as inertia (a share of the hips' frame motion carried, the rest felt: it swings on
##     stops, turns, pivots, landings), air drag on each panel's face (it trails a run), the weather's wind with travelling
##     gusts and a flutter that grows in a gale (the legs block it: they are colliders), rain or snow making it heavier and
##     limper (WandererMotion.soak);
##   * a weak drive back toward the garment as cut (it settles as it was made) and a maximum distance from it (no explosion).
## Stable from 30 to 144 Hz (substeps of at most 1/120 s), reset to the cut on a teleport, a respawn or a long stall.
## The mesh follows the grid on the GPU (core/anim/robe_sim.gdshaderinc, included by the cloth shaders): every coat vertex below
## the waist is embedded once at setup (its place in the grid, its rest position, normal and tangent in CUSTOM0..3 of a rebuilt
## mesh, every level of detail), drawn as the grid's cubic B-spline surface plus its own offset in the surface's frame; the waist
## blends into the skinned torso over a band. The particles go to the shader as a float texture (current layer + rest layer).
## embed() is the shader's CPU twin (the review measures the coat as drawn with it).
## Built by ClothSprings.attach when the skeleton's meta "robe_sim" names the garment (core/player/wanderer_lantern... the
## wanderer's WandererLook sets it); the robe's spring chains are then left out. No allocations per frame but the texture upload.
## No class_name (project rule): const RobeSim := preload("res://core/anim/robe_sim.gd")

const ClothBody := preload("res://core/anim/cloth_body.gd")

const COLS := 24                         ## particles round him
const FREE_ROWS := 10                    ## free rows from below the waist to the hem
const ROWS := FREE_ROWS + 2              ## + the ghost row above the waist and the waist row (both pinned to the hips)
const STEP := 1.0 / 60.0                 ## s: the cloth steps at a fixed 60 Hz (drawn between its last two steps in the hips' frame:
                                         ## the belt exact on the hips at any frame rate; 144 Hz frames mostly only draw)
const MAX_SUB := 4
const ITER := 2                          ## constraint passes a substep
const FINAL_PASSES := 2                  ## then the length alone, this many passes (it has the last word)
const GRAV := 9.8
const THICK := 0.016                     ## m: a particle keeps this clear of the body's skin (the wool and a lining)
const MID_THICK := 0.010                 ## an edge's midpoint this clear
const FRICTION := 0.1                   ## of the slide along a leg it is touching, taken away each substep
const DAMP := 1.2                        ## 1/s: the cloth's own damping, relative to the hips' travel
const DAMP_WET := 2.6
const WIND_GAIN := 2.2                   ## the weather's wind on the panels against the air of his own travel (a gale streams the
                                         ## robe and ripples it; a run only trails it a little)
const AERO := 0.3                       ## 1/s: the air on a panel's face per m/s of wind across it
const DRIVE := 2.6                       ## 1/s: back toward the garment as cut, at the hem (stronger up toward the waist)
const DRIVE_TOP := 14.0
const MAXD_HEM := 0.9                    ## m: the most a hem particle may stray from the cut (the waist row: 0; a sprinting knee
                                         ## carries the front half a metre out)
const INERTIA_LIN := 0.32                ## the share of the hips' frame motion the cloth feels (the rest it is carried by)
const INERTIA_ANG := 0.45
const BEND_COL := 0.12                   ## down the columns: softer (the hem swings and the wind ripples it; 0.45 held a gale's
                                         ## push to a few centimetres)
const BEND := 0.45                       ## of a curvature error (along a row or down a column, against the cut's) taken out a pass
const COMPRESS := 0.9                    ## how much of a compression the edges push back in one pass (the grid cannot fold
                                         ## between its particles: a soft give buckled it into kinks the drawn coat followed)
const THIGH_DROP := 0.35                 ## the thighs' colliders start this far down the thigh (their round top end stood out of
                                         ## the hips into the coat's waist, where the coat hangs from the belt anyway)
const STRETCH_LIM := 0.025               ## the last pass clamps every edge to its cut length + this
const BAND := 0.8                        ## the waist blend, in rows above the waist: skinned above, the grid below
const STAFF_COLLIDES := false
const CLASP := 0.35                      ## of a clasp's excess taken out a pass (soft: the colliders win)
const CLASP_SLACK := 0.02                ## m: the clasp gives this much before it pulls
const CLASP_LOW := 0.4                  ## down the cut's own opening: looser
const CLASP_SLACK_LOW := 0.03
const OPEN_TOP := 0.88                   ## m: the coat's fronts are separate cloth below this (the mesh is open down its front; the
                                         ## round-8 cut only parts the edges below ~0.62, but a sprinting knee rises to 0.75 and a
                                         ## seam sewn above it tore: the fronts part round the knee instead)
const THIGH_ROW := 3                     ## rows above this (the two just under the belt) let a thigh raised to the hip pass under
                                         ## them: hung 6-12 cm from the belt they cannot get over it (they flung off it), and the
                                         ## GPU push (core/anim/cloth_push.gdshaderinc) lays the wool on it there
const RESET_JUMP := 1.5                  ## m: the hips moving further than this in one drawn frame is a teleport

static var _embed_cache := {}            ## mesh resource id -> the embedded ArrayMesh (built once per process)
static var _grid_cache := {}             ## coat mesh resource id -> the grid (rest particles, hem, split ...)

var sk: Skeleton3D
var step_dt := 0.0                       ## the drawn frame's time, set by the owner before each skel.advance() (WandererClips.frame)
var wind := Vector3.ZERO                 ## world m/s: the weather's wind with its gusts (WandererMotion.robe_wind)
var turb := 0.0                          ## 0..1 the wind's turbulence (the flutter)
var soak := 0.0                          ## 0..1 how wet the wool is
var live := false                        ## set up and stepping
var enabled := true                      ## (a review may freeze it: the cut, rigid on the hips)
var substeps_last := 0
var last_us := 0                          ## the last step's cost (the review prints it; not a perf test)
var reset_count := 0
var dbg_stretch := 1.0
var prof := PackedInt32Array([0, 0, 0, 0, 0, 0, 0])     ## (dbg 64: microseconds per part, summed: frame, carry+normals, candidates, predict, iterations, final, draw)
var dbg := 0                             ## (the review's switches: 1 no colliders, 2 no bending, 4 no tethers, 8 no wind/air)

var _hips := -1
var _hips_rest_inv := Transform3D.IDENTITY
var _n := 0
var _rest := PackedVector3Array()        ## per particle: the garment as cut, skeleton space at rest
var _x := PackedVector3Array()           ## world
var _xp := PackedVector3Array()
var _tg := PackedVector3Array()          ## this substep's target (the cut, on the hips) in the world
var _w := PackedFloat32Array()           ## inverse mass (0: pinned)
var _maxd := PackedFloat32Array()
var _drive := PackedFloat32Array()
var _tether := PackedInt32Array()        ## per particle: its column's waist particle
var _tlen := PackedFloat32Array()        ## and the length down the column to it
var _ea := PackedInt32Array()            ## structural edges (rows and columns): ends, cut length
var _eb := PackedInt32Array()
var _el := PackedFloat32Array()
var _ta := PackedInt32Array()            ## bend: three particles in a row or down a column (b the middle one) and their cut's
var _tb := PackedInt32Array()            ## second difference (a + c - 2b) in the hips' rest frame: the curvature kept
var _tc := PackedInt32Array()
var _tk := PackedVector3Array()
var _tbk := PackedFloat32Array()         ## each bend's strength (round the rows firmer than down the columns)
var _tw := PackedFloat32Array()          ## 1 / (wa + wc + 4 wb)
var _pc_p := PackedInt32Array()          ## this frame's collision candidates: particle, capsule; edge, capsule
var _pc_c := PackedInt32Array()
var _ec_e := PackedInt32Array()
var _mid := PackedInt32Array()
var _own_r := PackedInt32Array()         ## per particle: its structural edge to the right and down (-1 none), for the candidates
var _own_d := PackedInt32Array()
var _own_u := PackedInt32Array()         ## and to the left and up (an edge reaches the candidates from either end)
var _own_l := PackedInt32Array()
var _rlo := PackedVector3Array()         ## each row's and column's box this step
var _rhi := PackedVector3Array()
var _klo := PackedVector3Array()
var _khi := PackedVector3Array()
var _rows_ok := PackedInt32Array()
var _cols_ok := PackedInt32Array()           ## the structural edges (rows, columns) whose midpoints are kept out of the body
var _ec_c := PackedInt32Array()
var _nrm := PackedVector3Array()         ## each particle's normal this frame (the air)
var _rq := Basis.IDENTITY                ## this substep's hips turn (the cut's curvature is carried by it)
var _hc := Vector3.ZERO                  ## this substep's hips in the world (the skirt's inside is toward them)
var _gap_top := 0.0                      ## m: where the cut's own opening starts (the fronts are clasped above it, softly)
var _ca_a := PackedInt32Array()          ## the clasp: the two fronts' edge particles above the cut's opening, held together softly
var _ca_b := PackedInt32Array()
var _ca_l := PackedFloat32Array()          ## (the cut width plus the slack)
var _ca_k := PackedFloat32Array()
var _closed_rows := 0                    ## rows above the split's top: the seam between the last column and the first is sewn
var _cap_bone := PackedInt32Array()      ## the colliders: bone, ends in the bone's rest frame, radius
var _cap_la := PackedVector3Array()
var _cap_lb := PackedVector3Array()
var _cap_r := PackedFloat32Array()
var _cap_side := PackedFloat32Array()
var _cap_thigh := PackedByteArray()      ## 1: a thigh (the rows just under the belt do not meet it: see THIGH_ROW)    ## 1: a leg (the skirt is outside it), -1: an arm or a hand (the skirt is inside it)
var _ca0 := PackedVector3Array()         ## their ends in the world, last drawn frame and this one; this substep's
var _cb0 := PackedVector3Array()
var _ca1 := PackedVector3Array()
var _cb1 := PackedVector3Array()
var _ca := PackedVector3Array()
var _cb := PackedVector3Array()
var _cc := PackedVector3Array()          ## bounding sphere centre and radius (squared) this substep
var _cr2 := PackedFloat32Array()
var _cv := PackedVector3Array()          ## the capsule's travel this substep (friction moves the cloth with it)
var _h0 := Transform3D.IDENTITY          ## the hips in the world, last drawn frame
var _h_ok := false
var _foot_bones := PackedInt32Array()
var _ground := 0.0
var _t := 0.0
var _acc := 0.0                          ## time not yet stepped (s)
var _lp := PackedVector3Array()          ## the particles in the hips' rest frame before the last step and after it (drawn between)
var _lc := PackedVector3Array()
var _vel_h := Vector3.ZERO               ## the hips' world velocity (the damping is relative to it)
var _tex: ImageTexture
var _img: Image
var _buf := PackedFloat32Array()
var _mats: Array = []
var _bound := 0
var model_x := PackedVector3Array()      ## the particles in the skeleton's (= the meshes') space as last uploaded (the review's twin)
var _colliding := PackedByteArray()      ## per particle: touched a capsule this frame (the review)


# --- setup --------------------------------------------------------------------------------------------------------------

## Build the cloth for `skel` from its coat mesh instances (`coats`: the full mesh first, then its levels of detail), drawn by the
## ShaderMaterials `mats` (the robe's particles are written into each, every drawn frame). False when the garment cannot carry it.
func setup(skel: Skeleton3D, coats: Array, mats: Array) -> bool:
	sk = skel
	_hips = sk.find_bone("Hips")
	if _hips < 0 or coats.is_empty():
		return false
	var base := coats[0] as MeshInstance3D
	if base == null or base.mesh == null or base.skin == null:
		return false
	var grid: Dictionary = _grid(sk, base)
	if grid.is_empty():
		return false
	_hips_rest_inv = sk.get_bone_global_rest(_hips).affine_inverse()
	_rest = grid["rest"]
	_closed_rows = grid["closed"]
	_gap_top = grid["gap_top"]
	_n = _rest.size()
	_build_constraints()
	_build_colliders()
	_foot_bones = PackedInt32Array([sk.find_bone("LeftToes"), sk.find_bone("RightToes"), sk.find_bone("LeftFoot"), sk.find_bone("RightFoot")])
	_x.resize(_n)
	_xp.resize(_n)
	_lp = _rest.duplicate()
	_lc = _rest.duplicate()
	_tg.resize(_n)
	model_x.resize(_n)
	_colliding.resize(_n)
	# the meshes: every coat level of detail embedded in the grid (CUSTOM0..3), the same materials over them
	for mi: MeshInstance3D in coats:
		var em := _embedded(mi, grid)
		if em == null:
			continue
		var over: Array = []
		for s in mi.mesh.get_surface_count():
			over.append(mi.get_surface_override_material(s))
		mi.mesh = em
		for s in over.size():
			mi.set_surface_override_material(s, over[s])
		mi.set_instance_shader_parameter(&"robe_on", 1.0)
	_img = Image.create_empty(COLS, ROWS * 2, false, Image.FORMAT_RGBAF)
	_buf.resize(COLS * ROWS * 2 * 4)
	for i in _n:                          # the rest layer (constant), in the skeleton's space at rest
		var o := (ROWS * COLS + i) * 4
		_buf[o] = _rest[i].x
		_buf[o + 1] = _rest[i].y
		_buf[o + 2] = _rest[i].z
		_buf[o + 3] = 1.0
		model_x[i] = _rest[i]
		_buf[i * 4] = _rest[i].x
		_buf[i * 4 + 1] = _rest[i].y
		_buf[i * 4 + 2] = _rest[i].z
		_buf[i * 4 + 3] = 1.0
	_img.set_data(COLS, ROWS * 2, false, Image.FORMAT_RGBAF, _buf.to_byte_array())
	_tex = ImageTexture.create_from_image(_img)
	_mats = mats                          # (the skeleton's "cloth_push_mats": WandererLook appends its snow pass to it later)
	for m: ShaderMaterial in _mats:
		_bind(m)
	_bound = _mats.size()
	live = true
	return true


## A material that draws the coat (the cloth shader, the snow pass) gets the grid's texture and shape.
func _bind(m: ShaderMaterial) -> void:
	m.set_shader_parameter(&"robe_tex", _tex)
	m.set_shader_parameter(&"robe_cols", COLS)
	m.set_shader_parameter(&"robe_rows", ROWS)
	m.set_shader_parameter(&"robe_closed", _closed_rows)


## Another material drawing the coat (WandererLook's snow pass, made on the first snow).
func add_material(m: ShaderMaterial) -> void:
	if m == null or _mats.has(m):
		return
	_mats.append(m)
	if _tex != null:
		_bind(m)


## The garment's grid, measured on the coat at rest (cached per mesh): rest particles (skeleton space), the hem height round him,
## the split's top and the panels' edges, the waist height. Empty when the coat has no skirt below the hips.
static func _grid(skel: Skeleton3D, mi: MeshInstance3D) -> Dictionary:
	var key := mi.mesh.get_instance_id()
	if _grid_cache.has(key):
		return _grid_cache[key]
	var pts := _rest_points(skel, mi)
	var v: PackedVector3Array = pts[0]
	var hr: Vector3 = skel.get_bone_global_rest(skel.find_bone("Hips")).origin
	var top := hr.y - 0.02
	var r0 := skel.find_bone("Cloth_robe_0_0")
	if r0 >= 0:
		top = minf(top, skel.get_bone_global_rest(r0).origin.y - 0.005)
	var cx := hr.x
	var cz := hr.z
	var n := v.size()
	var ang := PackedFloat32Array()
	var rad := PackedFloat32Array()
	ang.resize(n)
	rad.resize(n)
	for i in n:
		ang[i] = atan2(v[i].x - cx, v[i].z - cz)
		rad[i] = Vector2(v[i].x - cx, v[i].z - cz).length()
	# the hem round him (72 bins of 5 degrees: the lowest cloth), the split's gap bridged, smoothed
	const HB := 72
	var hem := PackedFloat32Array()
	hem.resize(HB)
	hem.fill(INF)
	for i in n:
		if v[i].y < top:
			var b := int(floor((ang[i] + PI) / TAU * HB)) % HB
			hem[b] = minf(hem[b], v[i].y)
	for pass_i in HB:
		var done := true
		for b in HB:
			if hem[b] == INF:
				var a := hem[(b + HB - 1) % HB]
				var c := hem[(b + 1) % HB]
				if a != INF or c != INF:
					hem[b] = a if c == INF else (c if a == INF else (a + c) * 0.5)
				else:
					done = false
		if done:
			break
	var hs := PackedFloat32Array()
	hs.resize(HB)
	for b in HB:
		hs[b] = (hem[(b + HB - 1) % HB] + 2.0 * hem[b] + hem[(b + 1) % HB]) * 0.25
	# the front split: per 2 cm of height, the empty run of angle round the front centre (5 degree bins over a 6 cm window: the
	# cloth's own vertex spacing is ~4 degrees); open where it is 10 degrees or more. Its ends are the panels' edges; the split's
	# top is the highest open band (above it the coat is closed round him).
	const EB := 64
	const AB := 24                        # 5-degree bins from -60 to +60
	var e_l := PackedFloat32Array()
	var e_r := PackedFloat32Array()
	e_l.resize(EB)
	e_r.resize(EB)
	var split := -1.0
	var occ := PackedByteArray()
	for b in EB:
		var y0 := b * 0.02 - 0.02
		var y1 := b * 0.02 + 0.04
		occ.resize(AB)
		occ.fill(0)
		var any := false
		for i in n:
			if v[i].y < y0 or v[i].y >= y1 or absf(ang[i]) >= PI / 3.0:
				continue
			occ[clampi(int(floor((ang[i] + PI / 3.0) / (TAU / 3.0) * AB)), 0, AB - 1)] = 1
			any = true
		e_l[b] = INF
		e_r[b] = -INF
		if not any or b * 0.02 > top:
			continue
		var c := AB / 2                   # the empty run nearest the centre (within 6 degrees of it)
		var s0 := -1
		for d in [0, -1, 1]:
			if occ[c + d] == 0:
				s0 = c + d
				break
		if s0 < 0:
			continue
		var lo := s0
		var hi := s0
		while lo > 0 and occ[lo - 1] == 0:
			lo -= 1
		while hi < AB - 1 and occ[hi + 1] == 0:
			hi += 1
		if hi - lo + 1 < 2:
			continue
		e_r[b] = -PI / 3.0 + lo * (TAU / 3.0) / AB
		e_l[b] = -PI / 3.0 + (hi + 1) * (TAU / 3.0) / AB
		split = maxf(split, (b + 1) * 0.02)
	var gap_top := split
	var half := PI / COLS
	var gl := PackedFloat32Array()        # per 2 cm: the first column's angle (left edge) and the last's (right edge)
	var gr := PackedFloat32Array()
	gl.resize(EB)
	gr.resize(EB)
	for b in EB:
		if e_l[b] == INF:
			gl[b] = half
			gr[b] = -half
		else:
			gl[b] = maxf(e_l[b], half)
			gr[b] = minf(e_r[b], -half)
	for b in range(EB - 2, -1, -1):        # (a band below the open gap with none found keeps the one above: the hem's curve)
		if b * 0.02 < gap_top and e_l[b] == INF:
			gl[b] = gl[b + 1]
			gr[b] = gr[b + 1]
	# the panels below the opening's top: each vertex by the side of the gap it lies on (a real gap of 10 degrees or more there)
	var gmid := PackedFloat32Array()
	gmid.resize(EB)
	for b in EB:
		gmid[b] = (gl[b] + gr[b]) * 0.5
	split = minf(OPEN_TOP, top - 0.03)       # the fronts free of each other below this (see OPEN_TOP)
	var label := _side_labels(v, mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX], ang, split)
	var gl2 := gl.duplicate()
	var gr2 := gr.duplicate()
	for b in range(1, EB - 1):
		gl2[b] = (gl[b - 1] + gl[b] * 2.0 + gl[b + 1]) * 0.25
		gr2[b] = (gr[b - 1] + gr[b] * 2.0 + gr[b + 1]) * 0.25
	var g := {"top": top, "cx": cx, "cz": cz, "hem": hs, "split": split, "gl": gl2, "gr": gr2, "gmid": gmid}
	# the vertices binned by angle (5 degrees) and height (2.5 cm) for the radius queries below
	var bins := {}
	for i in n:
		var bk := (int(floor((ang[i] + PI) / TAU * 72.0)) % 72) * 1000 + clampi(int(floor(v[i].y / 0.025)), 0, 999)
		if not bins.has(bk):
			bins[bk] = []                  # (plain Arrays: a packed array held in a Dictionary is appended as a copy)
		(bins[bk] as Array).append(i)
	# the particles: column k at the left edge + k steps round the back to the right edge, row r at its share down to the hem
	var rest := PackedVector3Array()
	rest.resize(COLS * ROWS)
	var closed := ROWS
	for r in ROWS:
		for k in COLS:
			var y := top
			var th := 0.0
			for it in 4:
				var lr := _edges(g, y)
				th = lr.x + k * (TAU + lr.y - lr.x) / (COLS - 1)
				y = top - (float(r - 1) / FREE_ROWS) * (top - _hem_at(g, th))
			var lr2 := _edges(g, y)
			var dth := (TAU + lr2.y - lr2.x) / (COLS - 1)
			var dy := (top - _hem_at(g, th)) / FREE_ROWS
			var want: int = 1 if k == 0 else (2 if k == COLS - 1 else 0)
			var rr := _radius_at(v, ang, rad, label, bins, th, y, dth * 0.5, dy * 0.5, want)
			rest[r * COLS + k] = Vector3(cx + sin(th) * rr, y, cz + cos(th) * rr)
		var yr := rest[r * COLS].y
		if r >= 2 and yr < split and closed == ROWS:
			closed = r
	g["rest"] = rest
	g["closed"] = closed
	g["gap_top"] = gap_top
	g["label"] = label
	_grid_cache[key] = g
	return g


## The coat's vertices at the skeleton's rest (skinned on the CPU: the bind space may differ from the rest).
static func _rest_points(skel: Skeleton3D, mi: MeshInstance3D) -> Array:
	var arr := mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var tt: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT] if arr[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var per := bo.size() / maxi(v.size(), 1)
	var mt: Array[Transform3D] = []
	for b in mi.skin.get_bind_count():
		var bn := mi.skin.get_bind_name(b)
		var bi := skel.find_bone(bn) if bn != &"" else mi.skin.get_bind_bone(b)
		mt.append(skel.get_bone_global_rest(bi) * mi.skin.get_bind_pose(b) if bi >= 0 else Transform3D.IDENTITY)
	var out := PackedVector3Array()
	var on := PackedVector3Array()
	var ot := PackedFloat32Array()
	out.resize(v.size())
	on.resize(v.size())
	ot.resize(v.size() * 4)
	for i in v.size():
		var p := Vector3.ZERO
		var q := Vector3.ZERO
		var t := Vector3.ZERO
		var ws := 0.0
		var t0 := Vector3(tt[i * 4], tt[i * 4 + 1], tt[i * 4 + 2]) if tt.size() > 0 else Vector3.RIGHT
		for k in per:
			var w := we[i * per + k]
			if w > 0.0:
				var m := mt[bo[i * per + k]]
				p += (m * v[i]) * w
				q += (m.basis * nn[i]) * w
				t += (m.basis * t0) * w
				ws += w
		out[i] = p / ws if ws > 0.0001 else v[i]
		on[i] = q.normalized() if q.length_squared() > 1e-10 else nn[i]
		t = t.normalized() if t.length_squared() > 1e-10 else t0
		ot[i * 4] = t.x
		ot[i * 4 + 1] = t.y
		ot[i * 4 + 2] = t.z
		ot[i * 4 + 3] = tt[i * 4 + 3] if tt.size() > 0 else 1.0
	return [out, on, ot]


static func _hem_at(g: Dictionary, th: float) -> float:
	var hs: PackedFloat32Array = g["hem"]
	var f := fposmod(th + PI, TAU) / TAU * hs.size() - 0.5
	var b := int(floor(f))
	var t := f - b
	return lerpf(hs[posmod(b, hs.size())], hs[posmod(b + 1, hs.size())], t)


## The first and last column's angles at height y (x: the left panel's edge, y: the right's; ±PI/COLS where the coat is closed).
static func _edges(g: Dictionary, y: float) -> Vector2:
	var gl: PackedFloat32Array = g["gl"]
	var gr: PackedFloat32Array = g["gr"]
	var f := clampf(y / 0.02 - 0.5, 0.0, gl.size() - 1.001)
	var b := int(f)
	var t := f - b
	return Vector2(lerpf(gl[b], gl[b + 1], t), lerpf(gr[b], gr[b + 1], t))


static func _radius_at(v: PackedVector3Array, ang: PackedFloat32Array, rad: PackedFloat32Array, label: PackedByteArray,
		bins: Dictionary, th: float, y: float, wa: float, wy: float, want: int) -> float:
	for grow_i in 4:
		var rs: Array = []
		var k := float(1 << grow_i)
		var a0 := int(floor((th - wa * k + PI) / TAU * 72.0))
		var a1 := int(floor((th + wa * k + PI) / TAU * 72.0))
		var y0 := maxi(int(floor((y - wy * k) / 0.025)), 0)
		var y1 := int(floor((y + wy * k) / 0.025))
		for ab in range(a0, a1 + 1):
			for yb in range(y0, y1 + 1):
				var bk := posmod(ab, 72) * 1000 + mini(yb, 999)
				if not bins.has(bk):
					continue
				for i: int in (bins[bk] as Array):
					if absf(v[i].y - y) > wy * k:
						continue
					if absf(wrapf(ang[i] - th, -PI, PI)) > wa * k:
						continue
					if want != 0 and label.size() > 0 and label[i] != 0 and label[i] != want:
						continue
					rs.append(rad[i])
		if rs.size() >= 6:
			rs.sort()
			return rs[rs.size() / 2]
	return 0.25


## The grid's map of one vertex at rest: [u (columns), row coordinate, blend (0 skinned .. 1 the grid)].
static func _map(g: Dictionary, p: Vector3, label: int) -> Vector3:
	var top: float = g["top"]
	var cx: float = g["cx"]
	var cz: float = g["cz"]
	var th := atan2(p.x - cx, p.z - cz)
	var hem := _hem_at(g, th)
	var vv := (top - p.y) / maxf(top - hem, 0.05)
	var rowc := 1.0 + vv * FREE_ROWS
	var w := smoothstep(-BAND, 0.0, rowc - 1.0)
	var lr := _edges(g, p.y)
	var dth := (TAU + lr.y - lr.x) / (COLS - 1)
	var gap := lr.x - lr.y
	var phi := fposmod(th - lr.x + gap * 0.5, TAU) - gap * 0.5
	var u := phi / dth
	var split: float = g["split"]
	if p.y < split:                     # below the belt a vertex belongs to its own front (they overlap at the opening)
		if label == 1 and u > COLS * 0.5:
			u = (phi - TAU) / dth
		elif label == 2 and u < COLS * 0.5:
			u = (phi + TAU) / dth
	return Vector3(u, rowc, w)


## The coat's mesh with its grid map in CUSTOM0 (u, row, blend), its rest position (CUSTOM1), normal (CUSTOM2), tangent
## (CUSTOM3): what the shader needs to draw it on the grid. Built once per mesh resource.
static func _embedded(mi: MeshInstance3D, g: Dictionary) -> ArrayMesh:
	var key := mi.mesh.get_instance_id()
	if _embed_cache.has(key):
		return _embed_cache[key]
	if mi.mesh.get_surface_count() != 1:
		return null
	var skel := mi.get_parent() as Skeleton3D
	if skel == null:
		return null
	var pts := _rest_points(skel, mi)
	var v: PackedVector3Array = pts[0]
	var nn: PackedVector3Array = pts[1]
	var tt: PackedFloat32Array = pts[2]
	var cut := _cut_front(mi.mesh.surface_get_arrays(0), v, g)
	var arr: Array = cut[0]
	var labels: PackedByteArray = cut[1]
	for vi: int in (cut[2] as PackedInt32Array):     # the copies made at the cut: the same rest point, normal, tangent
		v.append(v[vi])
		nn.append(nn[vi])
		for k in 4:
			tt.append(tt[vi * 4 + k])
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	var c2 := PackedFloat32Array()
	var c3 := PackedFloat32Array()
	c0.resize(v.size() * 4)
	c1.resize(v.size() * 4)
	c2.resize(v.size() * 4)
	c3.resize(v.size() * 4)
	for i in v.size():
		var m := _map(g, v[i], labels[i])
		c0[i * 4] = m.x
		c0[i * 4 + 1] = m.y
		c0[i * 4 + 2] = m.z
		c1[i * 4] = v[i].x
		c1[i * 4 + 1] = v[i].y
		c1[i * 4 + 2] = v[i].z
		c2[i * 4] = nn[i].x
		c2[i * 4 + 1] = nn[i].y
		c2[i * 4 + 2] = nn[i].z
		for k in 4:
			c3[i * 4 + k] = tt[i * 4 + k]
	arr[Mesh.ARRAY_CUSTOM0] = c0
	arr[Mesh.ARRAY_CUSTOM1] = c1
	arr[Mesh.ARRAY_CUSTOM2] = c2
	arr[Mesh.ARRAY_CUSTOM3] = c3
	var fmt := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) \
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT)
	if mi.mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS:
		fmt |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, fmt)
	am.surface_set_material(0, mi.mesh.surface_get_material(0))
	am.resource_name = mi.mesh.resource_name
	# the drawn coat reaches out where the cloth flies (a gale, a roll): culled by a box that holds it
	var bb := mi.mesh.get_aabb()
	am.custom_aabb = bb.grow(0.6)
	_embed_cache[key] = am
	am.set_meta(&"robe_map", [c0, labels])
	return am


## Which front each vertex belongs to below `top` (1 the left, +x; 2 the right; 0 elsewhere). Away from the opening (more than
## 0.3 rad round) by its side; near it by a breadth-first race over the garment welded by position (its seams split vertices),
## from both flanks at once, confined to the front below `top`: each edge vertex is reached first from its own side (crossing to
## the other front costs a face more), where the fronts overlap too. Round 6 had closed the split and round 8 opened it again
## by moving the edges apart, which left long faces stretched across it: _cut_front drops those and splits the rest.
static func _side_labels(v: PackedVector3Array, ix: PackedInt32Array, ang: PackedFloat32Array, top: float) -> PackedByteArray:
	var n := v.size()
	var out := PackedByteArray()
	out.resize(n)
	var weld := PackedInt32Array()
	weld.resize(n)
	var at := {}
	for i in n:
		var k := Vector3i(roundi(v[i].x * 2000.0), roundi(v[i].y * 2000.0), roundi(v[i].z * 2000.0))
		if at.has(k):
			weld[i] = at[k]
		else:
			at[k] = i
			weld[i] = i
	var near := func(i: int) -> bool: return v[i].y < top and absf(ang[i]) < 0.7
	var nb := {}
	var lim := _web_edge(v, ix, ang, top)
	for t in range(0, ix.size(), 3):
		if _is_web(v, ix, ang, top, t, lim):
			continue                         # (a face stretched over the opening joins nothing)
		for e in 3:
			var a := weld[ix[t + e]]
			var b := weld[ix[t + (e + 1) % 3]]
			if a == b or not near.call(a) or not near.call(b):
				continue
			if not nb.has(a):
				nb[a] = []
			if not nb.has(b):
				nb[b] = []
			(nb[a] as Array).append(b)
			(nb[b] as Array).append(a)
	var lab := PackedByteArray()
	lab.resize(n)
	var q := PackedInt32Array()
	for i in n:
		if weld[i] == i and near.call(i) and absf(ang[i]) > 0.3:
			lab[i] = 1 if ang[i] > 0.0 else 2
			q.append(i)
	var qi := 0
	while qi < q.size():
		var a := q[qi]
		qi += 1
		if not nb.has(a):
			continue
		for b: int in (nb[a] as Array):
			if lab[b] == 0:
				lab[b] = lab[a]
				q.append(b)
	for i in n:
		if v[i].y >= top or absf(ang[i]) >= 1.2:
			continue
		var l := lab[weld[i]]
		out[i] = l if l != 0 else (1 if ang[i] > 0.0 else 2)
	return out


## The edge length past which a face across the front's centre is a web over the opening: 2.5 times the garment's median edge
## there (a level of detail's faces are larger), at least 3.5 cm.
static func _web_edge(v: PackedVector3Array, ix: PackedInt32Array, ang: PackedFloat32Array, top: float) -> float:
	var ls: Array = []
	for t in range(0, ix.size(), 3):
		var a := ix[t]
		if v[a].y < top and absf(ang[a]) < 0.8:
			ls.append(v[a].distance_to(v[ix[t + 1]]))
	if ls.is_empty():
		return 0.035
	ls.sort()
	return maxf(0.035, 2.5 * float(ls[ls.size() / 2]))


static func _is_web(v: PackedVector3Array, ix: PackedInt32Array, ang: PackedFloat32Array, top: float, t: int, lim: float) -> bool:
	var lo := 9.0
	var hi := -9.0
	var mx := 0.0
	for e in 3:
		var a := ix[t + e]
		if v[a].y >= top or absf(ang[a]) > 0.9:
			return false
		lo = minf(lo, ang[a])
		hi = maxf(hi, ang[a])
		mx = maxf(mx, v[a].distance_to(v[ix[t + (e + 1) % 3]]))
	return lo < 0.0 and hi > 0.0 and mx > lim


## The coat's two fronts made free of each other below the belt: the web faces over the opening dropped, and a face whose
## corners the race gave to both sides kept whole on the side most of it belongs to (its other corners copied onto that side).
## Returns the arrays (extra vertices appended) and each vertex's panel.
static func _cut_front(arr: Array, v: PackedVector3Array, g: Dictionary) -> Array:
	var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var n := v.size()
	var ang := PackedFloat32Array()
	ang.resize(n)
	for i in n:
		ang[i] = atan2(v[i].x - float(g["cx"]), v[i].z - float(g["cz"]))
	var top: float = g["split"]                # (the opening's top: above it the fronts are sewn in the simulation)
	var lab := _side_labels(v, ix, ang, top)
	var lim := _web_edge(v, ix, ang, top)
	var out := PackedInt32Array()
	var extra := PackedInt32Array()          # source vertex of each copy
	var extra_lab := PackedByteArray()
	var copy := {}                           # (source * 4 + side) -> new index
	for t in range(0, ix.size(), 3):
		if _is_web(v, ix, ang, top, t, lim):
			continue
		var l0 := lab[ix[t]]
		var l1 := lab[ix[t + 1]]
		var l2 := lab[ix[t + 2]]
		var mixed := (l0 == 1 or l1 == 1 or l2 == 1) and (l0 == 2 or l1 == 2 or l2 == 2)
		if not mixed:
			out.append(ix[t])
			out.append(ix[t + 1])
			out.append(ix[t + 2])
			continue
		var c1 := int(l0 == 1) + int(l1 == 1) + int(l2 == 1)
		var c2 := int(l0 == 2) + int(l1 == 2) + int(l2 == 2)
		var side := 1 if c1 >= c2 else 2
		for e in 3:
			var vi := ix[t + e]
			if lab[vi] == side or lab[vi] == 0:
				out.append(vi)
				continue
			var key := vi * 4 + side
			if not copy.has(key):
				copy[key] = n + extra.size()
				extra.append(vi)
				extra_lab.append(side)
			out.append(copy[key])
	for k in Mesh.ARRAY_MAX:
		if k == Mesh.ARRAY_INDEX or arr[k] == null:
			continue
		var src = arr[k]
		var per := 0
		if src is PackedVector3Array or src is PackedVector2Array or src is PackedColorArray:
			per = 1
		elif src is PackedFloat32Array or src is PackedInt32Array or src is PackedByteArray:
			per = src.size() / n
		if per == 0:
			continue
		var dst = src.duplicate()
		for vi in extra:
			if per == 1:
				dst.append(src[vi])
			else:
				for j in per:
					dst.append(src[vi * per + j])
		arr[k] = dst
	arr[Mesh.ARRAY_INDEX] = out
	var labels := lab.duplicate()
	labels.append_array(extra_lab)
	return [arr, labels, extra]


func _build_constraints() -> void:
	_w.resize(_n)
	_maxd.resize(_n)
	_drive.resize(_n)
	_tether.resize(_n)
	_tlen.resize(_n)
	for r in ROWS:
		var f := clampf(float(r - 1) / FREE_ROWS, 0.0, 1.0)
		for k in COLS:
			var i := r * COLS + k
			_w[i] = 0.0 if r <= 1 else 1.0
			_maxd[i] = MAXD_HEM * pow(f, 0.6)
			_drive[i] = lerpf(DRIVE_TOP, DRIVE, pow(f, 0.35))
			_tether[i] = COLS + k
			var l := 0.0
			for rr in range(2, r + 1):
				l += _rest[rr * COLS + k].distance_to(_rest[(rr - 1) * COLS + k])
			_tlen[i] = l
	var add := func(a: int, b: int, bend: bool) -> void:
		if _w[a] == 0.0 and _w[b] == 0.0 or bend:
			return
		_ea.append(a)
		_eb.append(b)
		_el.append(_rest[a].distance_to(_rest[b]))
		if absi(a - b) == 1 or absi(a - b) == COLS or absi(a - b) == COLS - 1 and a / COLS == b / COLS:
			_mid.append(_el.size() - 1)          # (rows and columns: their midpoints meet the body; not the diagonals)
	var tri := func(a: int, b: int, c: int) -> void:
		var ws := _w[a] + _w[c] + 4.0 * _w[b]
		if ws <= 0.0:
			return
		_ta.append(a)
		_tb.append(b)
		_tc.append(c)
		_tk.append(_rest[a] + _rest[c] - _rest[b] * 2.0)
		_tbk.append(BEND if absi(c - a) == 2 or absi(c - a) == COLS - 2 else BEND_COL)       # (skeleton space at rest: the substep's cut turns it to the world)
		_tw.append(1.0 / ws)
	for r in ROWS:
		var seam := r < _closed_rows
		for k in COLS:
			var i := r * COLS + k
			if k + 1 < COLS:
				add.call(i, i + 1, false)
			elif seam:
				add.call(i, r * COLS, false)
			if k + 2 < COLS:
				add.call(i, i + 2, true)
			elif seam:
				add.call(i, r * COLS + (k + 2) % COLS, true)
			if r + 1 < ROWS:
				add.call(i, i + COLS, false)
				# shear: both diagonals of the cell (without them a cell sheared freely into a diamond and the drawn cloth
				# stretched along it)
				var seam2 := r + 1 < _closed_rows
				if k + 1 < COLS:
					add.call(i, i + COLS + 1, false)
					add.call(i + 1, i + COLS, false)
				elif seam2:
					add.call(i, (r + 1) * COLS, false)
					add.call(r * COLS, i + COLS, false)
			if r + 2 < ROWS:
				add.call(i, i + 2 * COLS, true)
	_own_r.resize(_n)
	_own_d.resize(_n)
	_own_u.resize(_n)
	_own_l.resize(_n)
	_own_r.fill(-1)
	_own_d.fill(-1)
	_own_u.fill(-1)
	_own_l.fill(-1)
	for e in _mid:
		var a := _ea[e]
		var b := _eb[e]
		var lo := mini(a, b)
		var hi := maxi(a, b)
		if hi - lo == COLS:
			_own_d[lo] = e
			_own_u[hi] = e
		else:
			_own_r[lo] = e
			_own_l[hi] = e
	_rlo.resize(ROWS)
	_rhi.resize(ROWS)
	_klo.resize(COLS)
	_khi.resize(COLS)
	for r in ROWS:
		var seam := r < _closed_rows
		for k in COLS:
			var i := r * COLS + k
			if k > 0 and k < COLS - 1:
				tri.call(i - 1, i, i + 1)
			elif seam:
				tri.call(r * COLS + (k + COLS - 1) % COLS, i, r * COLS + (k + 1) % COLS)
			if r > 0 and r < ROWS - 1:
				tri.call(i - COLS, i, i + COLS)
	_nrm.resize(_n)
	for r in range(_closed_rows, ROWS):
		var a := r * COLS
		var b := r * COLS + COLS - 1
		if _w[a] + _w[b] > 0.0:
			# above the cut's opening firmly; down the opening (the cut parts there) loosely: the fronts hang together over a
			# walk's knee and only a stride wide enough parts them far
			var low := _rest[a].y <= _gap_top
			_ca_a.append(a)
			_ca_b.append(b)
			_ca_l.append(_rest[a].distance_to(_rest[b]) + (CLASP_SLACK_LOW if low else CLASP_SLACK))
			_ca_k.append(CLASP_LOW if low else CLASP)


## The colliders: ClothBody's capsules (fitted to his trousers, boots and gloves) on the bones a skirt can meet, and the staff.
func _build_colliders() -> void:
	# (not the pelvis or the waist: the skirt hangs from the belt there, its top rows pinned; their capsules round the belt
	# pushed the first free row off the pin by the capsule's whole width)
	var want := ["LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot",
		"LeftToes", "RightToes", "LeftHand", "RightHand", "LeftLowerArm", "RightLowerArm"]
	for c: Array in ClothBody.capsules(sk):
		if not want.has(String(c[0])):
			continue
		var bi := sk.find_bone(c[0])
		if bi < 0:
			continue
		var inv := sk.get_bone_global_rest(bi).affine_inverse()
		var ca: Vector3 = c[1]
		if String(c[0]).ends_with("UpperLeg"):
			ca = ca.lerp(c[2] as Vector3, THIGH_DROP)
		_cap_bone.append(bi)
		_cap_side.append(-1.0 if String(c[0]).ends_with("Hand") or String(c[0]).ends_with("Arm") else 1.0)
		_cap_thigh.append(1 if String(c[0]).ends_with("UpperLeg") else 0)
		_cap_la.append(inv * ca)
		_cap_lb.append(inv * (c[2] as Vector3))
		_cap_r.append(float(c[3]))
	# (not the staff's shaft: it swings through where the coat hangs in a sprint and a strike, and the cloth caught between it
	# and a thigh tore; the staff hand and forearm are colliders)
	var staff := _staff_line(sk) if STAFF_COLLIDES else []
	if not staff.is_empty():
		var bi: int = staff[0]
		var inv := sk.get_bone_global_rest(bi).affine_inverse()
		_cap_bone.append(bi)
		_cap_la.append(inv * (staff[1] as Vector3))
		_cap_lb.append(inv * (staff[2] as Vector3))
		_cap_r.append(float(staff[3]))
		_cap_side.append(-1.0)
		_cap_thigh.append(0)
	var nc := _cap_bone.size()
	_ca0.resize(nc)                       # (each by name: a packed array put in an Array is a copy)
	_cb0.resize(nc)
	_ca1.resize(nc)
	_cb1.resize(nc)
	_ca.resize(nc)
	_cb.resize(nc)
	_cc.resize(nc)
	_cv.resize(nc)
	_cr2.resize(nc)


## The staff's shaft below the grip (the G_Staff mesh, skinned to Prop_Staff): [bone, low end, grip, radius] at rest; empty without.
static func _staff_line(skel: Skeleton3D) -> Array:
	var bi := skel.find_bone("Prop_Staff")
	if bi < 0:
		return []
	var mi: MeshInstance3D = null
	for c in skel.get_children():
		if c is MeshInstance3D and String(c.name) == "G_Staff":
			mi = c
	if mi == null:
		return []
	var v: PackedVector3Array = _rest_points(skel, mi)[0]
	var lo := Vector3(0, INF, 0)
	for p in v:
		if p.y < lo.y:
			lo = p
	var grip := skel.get_bone_global_rest(bi).origin
	# the shaft: the vertices within 3 cm of the line from its foot to the grip, their centre line
	var dir := (grip - lo).normalized()
	var acc := Vector3.ZERO
	var cnt := 0
	for p in v:
		var t := (p - lo).dot(dir)
		if t < 0.1 or t > (grip - lo).length():
			continue
		var d := (p - lo) - dir * t
		if d.length() < 0.04:
			acc += d
			cnt += 1
	var off := acc / cnt if cnt > 0 else Vector3.ZERO
	return [bi, lo + off + dir * 0.02, grip + off - dir * 0.05, 0.022]


# --- the step -----------------------------------------------------------------------------------------------------------

## Back to the garment as cut, at rest on the hips as they are now (a teleport, a respawn).
func reset() -> void:
	_h_ok = false


func _process_modification() -> void:
	if not live or sk == null:
		return
	var t_us := Time.get_ticks_usec()
	_step()
	last_us = Time.get_ticks_usec() - t_us


func _step() -> void:
	var dt := step_dt
	step_dt = 0.0
	var sx := sk.get_global_transform_interpolated()
	var h1 := sx * sk.get_bone_global_pose(_hips) * _hips_rest_inv       # the cut, carried by the hips (world)
	# the colliders this drawn frame (world)
	for c in _cap_bone.size():
		var g := sx * sk.get_bone_global_pose(_cap_bone[c])          # (the ends are kept in the bone's own rest frame)
		_ca1[c] = g * _cap_la[c]
		_cb1[c] = g * _cap_lb[c]
	var gy := INF
	for b in _foot_bones:
		if b >= 0:
			gy = minf(gy, (sx * sk.get_bone_global_pose(b)).origin.y)
	_ground = (gy - 0.035) if gy != INF else sx.origin.y
	if not _h_ok or dt > 0.25 or h1.origin.distance_to(_h0.origin) > RESET_JUMP or not enabled:
		_reset_to(h1)
		_draw(h1, sx)
		return
	_acc += maxf(dt, 0.0)
	var ns := mini(int(_acc / STEP), MAX_SUB)
	substeps_last = ns
	if ns <= 0:
		_draw(h1, sx)
		return
	_acc = minf(_acc - ns * STEP, STEP * 0.999)
	for i in _n:                                # drawn from: the last step's end state (in its hips' frame: before any carry)
		_lp[i] = _lc[i]
	var h := STEP
	dt = ns * STEP                              # (the simulated time: the hips' motion since the last step is spread over it)
	_vel_h = (h1.origin - _h0.origin) / dt
	# the body's frame motion over this frame, a share carried (inertia scales): the rest the cloth must answer by itself
	var dh := h1 * _h0.affine_inverse()
	var spin := dh.basis.get_rotation_quaternion().get_angle() / dt
	var ang_k := lerpf(1.0 - INERTIA_ANG, 0.9, smoothstep(4.0, 9.0, spin))     # tumbling (a roll, a pivot): carried round with him
	var carry_q := Quaternion.IDENTITY.slerp(dh.basis.get_rotation_quaternion(), ang_k)
	var pivot := _h0.origin
	var lin := (h1.origin - _h0.origin) * (1.0 - INERTIA_LIN)
	for i in _n:
		if _w[i] == 0.0:
			continue
		_x[i] = pivot + carry_q * (_x[i] - pivot) + lin
		_xp[i] = pivot + carry_q * (_xp[i] - pivot) + lin
	var damp := exp(-lerpf(DAMP, DAMP_WET, soak) * h)
	var heavy := 1.0 / (1.0 + 0.9 * soak)
	var t0 := Time.get_ticks_usec()
	for i in _n:
		_nrm[i] = _normal(i)
	var t1 := Time.get_ticks_usec()
	_candidates(dt)
	if dbg & 64:
		prof[1] += t1 - t0
		prof[2] += Time.get_ticks_usec() - t1
	for s in ns:
		var f := float(s + 1) / ns
		var hf := _h0.interpolate_with(h1, f)
		_rq = hf.basis.orthonormalized()
		_hc = hf * sk.get_bone_global_rest(_hips).origin
		for c in _cap_bone.size():
			var a := _ca0[c].lerp(_ca1[c], f)
			var b := _cb0[c].lerp(_cb1[c], f)
			var pa := _ca0[c].lerp(_ca1[c], float(s) / ns)
			_cv[c] = a - pa
			_ca[c] = a
			_cb[c] = b
			_cc[c] = (a + b) * 0.5
			var rr := (b - a).length() * 0.5 + _cap_r[c] + THICK + 0.02
			_cr2[c] = rr * rr
		for i in _n:
			_tg[i] = hf * _rest[i]
		_t += h
		_substep(h, damp, heavy)
	_h0 = h1
	var hi := h1.affine_inverse()
	for i in _n:
		_lc[i] = hi * _x[i]
	for c in _cap_bone.size():
		_ca0[c] = _ca1[c]
		_cb0[c] = _cb1[c]
	_draw(h1, sx)


func _reset_to(h1: Transform3D) -> void:
	_acc = 0.0
	for i in _n:
		var p := h1 * _rest[i]
		_x[i] = p
		_xp[i] = p
		_tg[i] = p
		_lp[i] = _rest[i]
		_lc[i] = _rest[i]
	for c in _cap_bone.size():
		_ca0[c] = _ca1[c]
		_cb0[c] = _cb1[c]
	_h0 = h1
	_h_ok = true
	reset_count += 1


func _substep(h: float, damp: float, heavy: float) -> void:
	var gacc := Vector3(0.0, -GRAV, 0.0)
	var wn := wind.length()
	var wdir := wind / wn if wn > 0.001 else Vector3.ZERO
	var side := Vector3(-wdir.z, 0.0, wdir.x)
	# predict: gravity, the air on each panel's face (the wind's travelling gusts and flutter), the cloth's own damping
	for i in _n:
		if _w[i] == 0.0:
			_xp[i] = _x[i]
			_x[i] = _tg[i]
			continue
		var x := _x[i]
		var v := (x - _xp[i]) / h
		v = _vel_h + (v - _vel_h) * damp
		var nrm := _nrm[i]
		var wv := Vector3.ZERO
		if wn > 0.01:
			var ph := x.dot(wdir) * 4.2 - _t * (2.0 + wn * 0.55)
			var gust := 1.0 + 0.3 * sin(ph) + 0.18 * sin(ph * 2.3 + x.y * 5.0 + 1.3)
			wv = wind * gust + side * (wn * turb * 0.9 * sin(ph * 1.7 + x.y * 9.0 + _t * 11.0)) \
				+ Vector3.UP * (wn * turb * 0.45 * sin(ph * 2.9 - x.y * 7.0 + _t * 15.0)) + wdir * (wn * turb * 0.35 * sin(_t * 13.0 + x.y * 11.0))
		var rel := wv * WIND_GAIN - v
		var a := gacc + nrm * (rel.dot(nrm) * AERO * heavy)
		v += a * h
		_xp[i] = x
		_x[i] = x + v * h
	# the anim drive (toward the cut) and the leash (never further from it than its row allows); the drive eases off in a wind
	# (at full strength it held a gale's push to a few centimetres: the robe hung as a bell)
	var calm := 1.0 / (1.0 + wn * WIND_GAIN / 8.0)
	for i in _n:
		if _w[i] == 0.0:
			continue
		var t := _tg[i]
		var x := _x[i]
		x = x.lerp(t, 1.0 - exp(-_drive[i] * calm * h))
		var d := x - t
		var md := _maxd[i]
		if d.length_squared() > md * md:
			x = t + d.normalized() * md
		_x[i] = x
	var tq := Time.get_ticks_usec()
	for it in ITER:
		_solve_edges(1.0)
		_clasp()
		if dbg & 2 == 0 and it == 0:
			_solve_bend()
		if dbg & 4 == 0:
			_solve_tethers()
		if dbg & 1 == 0:
			_collide()
	var tr := Time.get_ticks_usec()
	# last, the length: the colliders had their passes; where a leg asks more cloth than the cut has (a sprinting knee under the
	# rows near the belt), the cloth keeps its length and the leg presses into it (the GPU push wraps the wool round it as drawn)
	# rather than the cloth stretching to ride on it
	if dbg & 1 == 0:
		_collide()
	if dbg & 16 == 0:
		_leash()
	for k in FINAL_PASSES:
		_limit_stretch()
		if dbg & 4 == 0:
			_solve_tethers()
	if dbg & 64:
		prof[4] += tr - tq
		prof[5] += Time.get_ticks_usec() - tr
	if dbg & 32:
		var worst := 1.0
		for e in _el.size():
			worst = maxf(worst, _x[_ea[e]].distance_to(_x[_eb[e]]) / _el[e])
		dbg_stretch = maxf(dbg_stretch, worst)


## The leash once more at the end of the substep: whatever pushed it (an arm pressing the cloth through his middle, where no
## collider is), no particle ends a substep further from the cut than its row allows.
func _leash() -> void:
	for i in _n:
		if _w[i] == 0.0:
			continue
		var d := _x[i] - _tg[i]
		var md := _maxd[i] * 1.3
		if d.length_squared() > md * md:
			_x[i] = _tg[i] + d.normalized() * md


## Each particle's surface normal from its neighbours along the row and down the column (its sign does not matter for the air).
func _normal(i: int) -> Vector3:
	var r := i / COLS
	var k := i % COLS
	var kl := k - 1 if k > 0 else (COLS - 1 if r < _closed_rows else k)
	var kr := k + 1 if k < COLS - 1 else (0 if r < _closed_rows else k)
	var ru := r - 1 if r > 0 else r
	var rd := r + 1 if r < ROWS - 1 else r
	var tu := _x[r * COLS + kr] - _x[r * COLS + kl]
	var tv := _x[rd * COLS + k] - _x[ru * COLS + k]
	var n := tu.cross(tv)
	var l := n.length()
	return n / l if l > 1e-6 else Vector3.ZERO


func _solve_edges(_k: float) -> void:
	for e in _el.size():
		var a := _ea[e]
		var b := _eb[e]
		var wa := _w[a]
		var wb := _w[b]
		var d := _x[b] - _x[a]
		var l := d.length()
		if l < 1e-7:
			continue
		var c := l - _el[e]
		if c < 0.0:
			c *= COMPRESS
		var s := c / (l * (wa + wb))
		if wa > 0.0:
			_x[a] += d * (s * wa)
		if wb > 0.0:
			_x[b] -= d * (s * wb)


## The fronts above the cut's opening held together (a clasp, soft: only past CLASP_SLACK of its cut width, CLASP of the rest a
## pass, and never in the length's last word): a walk keeps the coat closed over the thighs, a knee raised to the waist parts it
## (a seam sewn there was the cloth tearing on the knee).
func _clasp() -> void:
	for k in _ca_l.size():
		var a := _ca_a[k]
		var b := _ca_b[k]
		var d := _x[b] - _x[a]
		var l := d.length()
		var lim := _ca_l[k]
		if l <= lim:
			continue
		var wa := _w[a]
		var wb := _w[b]
		var s := (l - lim) / (l * (wa + wb)) * _ca_k[k]
		_x[a] += d * (s * wa)
		_x[b] -= d * (s * wb)


## The curvature down each column and along each row held toward the cut's (carried by the hips' turn): a linear bending model.
## A kink of one particle (a leg's push, the gravity on a fold) is spread over its neighbours instead of standing in the cloth.
func _solve_bend() -> void:
	var rq := _rq
	for e in _tk.size():
		var a := _ta[e]
		var b := _tb[e]
		var c := _tc[e]
		var err := (_x[a] + _x[c] - _x[b] * 2.0 - rq * _tk[e]) * (_tbk[e] * _tw[e])
		_x[a] -= err * _w[a]
		_x[c] -= err * _w[c]
		_x[b] += err * (2.0 * _w[b])


func _solve_tethers() -> void:
	for i in range(2 * COLS, _n):
		var a := _x[_tether[i]]
		var d := _x[i] - a
		var l := d.length()
		if l > _tlen[i]:
			_x[i] = a + d * (_tlen[i] / l)


## The last pass: no edge longer than its cut by more than STRETCH_LIM (a hard projection, both ends by their weight).
func _limit_stretch() -> void:
	for e in _el.size():
		var a := _ea[e]
		var b := _eb[e]
		var d := _x[b] - _x[a]
		var l := d.length()
		var lim := _el[e] * (1.0 + STRETCH_LIM)
		if l <= lim:
			continue
		var wa := _w[a]
		var wb := _w[b]
		var s := (l - lim) / (l * (wa + wb))
		if wa > 0.0:
			_x[a] += d * (s * wa)
		if wb > 0.0:
			_x[b] -= d * (s * wb)


## This frame's collision candidates: each capsule's sweep over the frame, grown by the cloth's own reach in a frame, against every
## particle and every edge's midpoint (most of the skirt is nowhere near most of the body: the passes then test only these).
func _candidates(dt: float) -> void:
	_pc_p.clear()
	_pc_c.clear()
	_ec_e.clear()
	_ec_c.clear()
	var reach := 0.06 + 6.0 * dt
	# each row's and each column's box this step: a capsule meets only the particles in the rows and columns its box overlaps
	for r in ROWS:
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for k in COLS:
			var x := _x[r * COLS + k]
			lo = lo.min(x)
			hi = hi.max(x)
		_rlo[r] = lo
		_rhi[r] = hi
	for k in COLS:
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for r in range(2, ROWS):
			var x := _x[r * COLS + k]
			lo = lo.min(x)
			hi = hi.max(x)
		_klo[k] = lo
		_khi[k] = hi
	for c in _cap_bone.size():
		var m := _cap_r[c] + THICK + reach
		var lo := _ca0[c].min(_cb0[c]).min(_ca1[c]).min(_cb1[c]) - Vector3(m, m, m)
		var hi := _ca0[c].max(_cb0[c]).max(_ca1[c]).max(_cb1[c]) + Vector3(m, m, m)
		var r0 := THIGH_ROW                  # (nothing meets the rows just under the belt: an arm swung past it tore them too)
		_rows_ok.clear()
		_cols_ok.clear()
		for r in range(r0, ROWS):
			if _rlo[r].x <= hi.x and _rhi[r].x >= lo.x and _rlo[r].y <= hi.y and _rhi[r].y >= lo.y and _rlo[r].z <= hi.z and _rhi[r].z >= lo.z:
				_rows_ok.append(r)
		if _rows_ok.is_empty():
			continue
		for k in COLS:
			if _klo[k].x <= hi.x and _khi[k].x >= lo.x and _klo[k].y <= hi.y and _khi[k].y >= lo.y and _klo[k].z <= hi.z and _khi[k].z >= lo.z:
				_cols_ok.append(k)
		for r in _rows_ok:
			for k in _cols_ok:
				var i := r * COLS + k
				var x := _x[i]
				if x.x < lo.x or x.x > hi.x or x.y < lo.y or x.y > hi.y or x.z < lo.z or x.z > hi.z:
					continue
				_pc_p.append(i)
				_pc_c.append(c)
				for e in [_own_r[i], _own_d[i], _own_u[i], _own_l[i]]:
					if e >= 0 and (_ea[e] >= r0 * COLS and _eb[e] >= r0 * COLS):
						_ec_e.append(e)
						_ec_c.append(c)


## Which way out of a capsule a point inside it goes: straight out from the axis, unless that is toward his middle (the legs are
## always inside the skirt; `side` -1 for an arm or a hand, which are always outside it: then the rule turns round): then out
## round the limb on the side away from (an arm: toward) the hips' vertical axis. A knee passing between
## two particles, a leg striding through the split: the cloth goes over it, never to its far side (it tore the panel).
func _out(x: Vector3, d: Vector3, l: float, r: float, ab: Vector3, side: float, front := false) -> Vector3:
	var rad := Vector3(x.x - _hc.x, 0.0, x.z - _hc.z) * side
	var rl := rad.length()
	if rl < 1e-5:
		return d / l if l > 1e-6 else Vector3.UP
	rad /= rl
	var n := d / l if l > 1e-6 else rad
	# the fronts' edges (three columns either side of the opening) go over a leg, not round its side: a stride carries the coat's
	# front on the thigh instead of slipping the thigh out through the opening (the whole leading leg showed in a sprint)
	var need := 0.55 if front and side > 0.0 else -0.15
	if l > 0.3 * r and (n.dot(rad) > need or side < 0.0):
		return n
	var ax := ab.normalized() if ab.length_squared() > 1e-10 else Vector3.UP
	var o := rad - ax * rad.dot(ax)
	if o.length_squared() < 1e-6:
		return n
	return o.normalized()


## Every free particle and every structural edge's midpoint out of the body's capsules (and above the ground), with friction:
## a particle touching a moving leg is carried along by part of the leg's own slide.
func _collide() -> void:
	for k in _pc_p.size():
		var i := _pc_p[k]
		var c := _pc_c[k]
		var x := _x[i]
		var a := _ca[c]
		var ab := _cb[c] - a
		var t := clampf((x - a).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
		var p := a + ab * t
		var d := x - p
		var l := d.length()
		var r := _cap_r[c] + THICK
		if l >= r:
			continue
		var kk := i % COLS
		var nrm := _out(x, d, l, r, ab, _cap_side[c], kk < 3 or kk > COLS - 4)
		x = p + nrm * r
		# friction: the cloth's slide against this capsule this substep, part of it taken back
		var rel := (x - _xp[i]) - _cv[c]
		x -= (rel - nrm * rel.dot(nrm)) * FRICTION
		_x[i] = x
		_colliding[i] = 1
	for k in _ec_e.size():
		var e := _ec_e[k]
		var c := _ec_c[k]
		var a := _ea[e]
		var b := _eb[e]
		var m := (_x[a] + _x[b]) * 0.5
		var ca := _ca[c]
		var ab := _cb[c] - ca
		var t := clampf((m - ca).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
		var d := m - (ca + ab * t)
		var l := d.length()
		var r := _cap_r[c] + MID_THICK
		if l >= r:
			continue
		var ka := a % COLS
		var nrm := _out(m, d, l, r, ab, _cap_side[c], ka < 3 or ka > COLS - 4)
		var push := (ca + ab * t) + nrm * r - m
		if push.length_squared() > 0.0016:             # (at most 4 cm a pass: the next pass and substep finish it)
			push = push.normalized() * 0.04
		var wa := _w[a]
		var wb := _w[b]
		var ws := wa + wb
		if ws <= 0.0:
			continue
		# both ends moved so the midpoint lands on the surface (a pinned end leaves it to the other)
		_x[a] += push * (2.0 * wa / ws)
		_x[b] += push * (2.0 * wb / ws)
	for i in _n:
		if _x[i].y < _ground and _w[i] > 0.0:
			var x := _x[i]
			x.y = _ground
			_x[i] = x


## The particles as drawn this frame: between the last two steps (in the hips' frame, carried by the hips as they are now), into
## the skeleton's space, written into the texture the cloth shaders read.
func _draw(h_now: Transform3D, sx: Transform3D) -> void:
	var m := sx.affine_inverse() * h_now
	var al := clampf(_acc / STEP, 0.0, 1.0)
	for i in _n:
		var p := m * _lp[i].lerp(_lc[i], al)
		model_x[i] = p
		_buf[i * 4] = p.x
		_buf[i * 4 + 1] = p.y
		_buf[i * 4 + 2] = p.z
		_colliding[i] = 0
	if _tex == null:
		return
	if _mats.size() != _bound:            # a material added since (the snow pass)
		for k in range(_bound, _mats.size()):
			_bind(_mats[k])
		_bound = _mats.size()
	_img.set_data(COLS, ROWS * 2, false, Image.FORMAT_RGBAF, _buf.to_byte_array())
	_tex.update(_img)


# --- the shader's twin (the review) -------------------------------------------------------------------------------------

## The grid point (c, r) of layer `cur` (true: as last uploaded; false: the cut), by the shader's rules: rows beyond the grid and
## columns beyond an open row's edges extended along their last step; a closed row wraps round.
func _gp(c: int, r: int, cur: bool) -> Vector3:
	if r < 0:
		return _gp(c, 0, cur) * 2.0 - _gp(c, 1, cur)
	if r > ROWS - 1:
		var e := _gp(c, ROWS - 1, cur)
		return e + (e - _gp(c, ROWS - 2, cur)) * float(r - ROWS + 1)
	if c < 0 or c > COLS - 1:
		if r < _closed_rows:
			c = posmod(c, COLS)
		elif c < 0:
			var e0 := _gp(0, r, cur)
			return e0 + (e0 - _gp(1, r, cur)) * float(-c)
		else:
			var e1 := _gp(COLS - 1, r, cur)
			return e1 + (e1 - _gp(COLS - 2, r, cur)) * float(c - COLS + 1)
	var i := r * COLS + c
	return model_x[i] if cur else _rest[i]


## The uniform cubic B-spline's weights at t and their derivatives (the surface is the grid's B-spline: C2, it smooths a kink of
## one particle instead of turning the coat's frame through it, which flung the vertices far off the grid).
static func _cr(t: float) -> Array:
	var t2 := t * t
	var t3 := t2 * t
	var u := 1.0 - t
	return [Vector4(u * u * u / 6.0, (3.0 * t3 - 6.0 * t2 + 4.0) / 6.0, (-3.0 * t3 + 3.0 * t2 + 3.0 * t + 1.0) / 6.0, t3 / 6.0),
		Vector4(-u * u * 0.5, (3.0 * t2 - 4.0 * t) * 0.5, (-3.0 * t2 + 2.0 * t + 1.0) * 0.5, t2 * 0.5),
		Vector4(u, 3.0 * t - 2.0, 1.0 - 3.0 * t, t)]


static func _frame(su: Vector3, sv: Vector3) -> Basis:
	var t := su.normalized()
	var n := su.cross(sv).normalized()
	return Basis(t, n.cross(t), n)


## The grid point (c, r) as a sum of particles (the shader's rules: rows past the grid and columns past an open row's edge
## extended along their last step, closed rows wrapped): {particle index: coefficient}.
func _gp_w(c: int, r: int) -> Dictionary:
	if r < 0:
		return _wsum(_gp_w(c, 0), 2.0, _gp_w(c, 1), -1.0)
	if r > ROWS - 1:
		var k := float(r - ROWS + 1)
		return _wsum(_gp_w(c, ROWS - 1), 1.0 + k, _gp_w(c, ROWS - 2), -k)
	if c < 0 or c > COLS - 1:
		if r < _closed_rows:
			c = posmod(c, COLS)
		elif c < 0:
			return {r * COLS: 1.0 + float(-c), r * COLS + 1: -float(-c)}
		else:
			var k2 := float(c - COLS + 1)
			return {r * COLS + COLS - 1: 1.0 + k2, r * COLS + COLS - 2: -k2}
	return {r * COLS + c: 1.0}


static func _wsum(a: Dictionary, ka: float, b: Dictionary, kb: float) -> Dictionary:
	var o := {}
	for i: int in a:
		o[i] = float(o.get(i, 0.0)) + float(a[i]) * ka
	for i: int in b:
		o[i] = float(o.get(i, 0.0)) + float(b[i]) * kb
	return o


## One vertex's surface as fixed weights over the particles (its (u, row) never changes): [indices, point weights, d/du weights,
## d/drow weights, its offset in the cut surface's frame]. The review draws thousands of vertices a frame with it.
func embed_weights(m: Vector3, rest: Vector3) -> Array:
	var i := int(floor(m.x))
	var j := int(floor(m.y))
	var wu: Array = _cr(m.x - i)
	var wv: Array = _cr(m.y - j)
	var acc := {}
	var acc2 := {}
	for a in 4:
		for b in 4:
			var fu: float = (wu[0] as Vector4)[a]
			var du: float = (wu[1] as Vector4)[a]
			var uu: float = (wu[2] as Vector4)[a]
			var fv: float = (wv[0] as Vector4)[b]
			var dv: float = (wv[1] as Vector4)[b]
			var vv: float = (wv[2] as Vector4)[b]
			var pw := _gp_w(i - 1 + a, j - 1 + b)
			for k: int in pw:
				var c: float = pw[k]
				acc[k] = (acc.get(k, Vector3.ZERO) as Vector3) + Vector3(fu * fv, du * fv, fu * dv) * c
				acc2[k] = (acc2.get(k, Vector2.ZERO) as Vector2) + Vector2(uu * fv, fu * vv) * c
	var idx := PackedInt32Array()
	var ws := PackedVector3Array()
	var ws2 := PackedVector2Array()
	var sd: Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	for k: int in acc:
		idx.append(k)
		var e: Vector3 = acc[k]
		var e2: Vector2 = acc2[k]
		ws.append(e)
		ws2.append(e2)
		sd[0] += _rest[k] * e.x
		sd[1] += _rest[k] * e.y
		sd[2] += _rest[k] * e.z
		sd[3] += _rest[k] * e2.x
		sd[4] += _rest[k] * e2.y
	var f0 := _frame(sd[1], sd[2])
	var k0 := _curv(sd, f0.z)
	return [idx, ws, f0.transposed() * (rest - (sd[0] as Vector3)), ws2, k0]


## The surface's curvature along the row and down the column at a point ([point, d/du, d/drow, d2/du2, d2/drow2], its normal).
static func _curv(sd: Array, n: Vector3) -> Vector2:
	var su: Vector3 = sd[1]
	var sv: Vector3 = sd[2]
	return Vector2((sd[3] as Vector3).dot(n) / maxf(su.length_squared(), 1e-8), (sd[4] as Vector3).dot(n) / maxf(sv.length_squared(), 1e-8))


## How much of a vertex's offset off the surface `o_n` it keeps where the surface bends tighter than it did as cut (k0 -> k1, per
## direction): a fold's crest on the outside of a bend would grow by s = (1 + k1 o_n) / (1 + k0 o_n); real wool flattens the fold
## there instead: the offset is divided by the larger s (smooth in the bend: neighbours keep together; the shader's robe_flatten).
static func flatten(o_n: float, k0: Vector2, k1: Vector2) -> float:
	var g := 1.0
	for d in 2:
		var s := maxf(1.0 + k1[d] * o_n, 0.2) / maxf(1.0 + k0[d] * o_n, 0.2)
		g = minf(g, 1.0 / s)
	return g


## A vertex as drawn from its embed_weights() record and the particles as last uploaded (blend applied by the caller).
func embed_fast(rec: Array) -> Vector3:
	var idx: PackedInt32Array = rec[0]
	var ws: PackedVector3Array = rec[1]
	var ws2: PackedVector2Array = rec[3]
	var sd: Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	for k in idx.size():
		var p := model_x[idx[k]]
		var e := ws[k]
		var e2 := ws2[k]
		sd[0] += p * e.x
		sd[1] += p * e.y
		sd[2] += p * e.z
		sd[3] += p * e2.x
		sd[4] += p * e2.y
	var f := _frame(sd[1], sd[2])
	var o: Vector3 = rec[2]
	o.z *= flatten(o.z, rec[4], _curv(sd, f.z))
	return (sd[0] as Vector3) + f * o


## The embedded coat mesh's map (CUSTOM0 as Vector3s) for the review: [u, row, blend] per vertex of `mi`'s mesh, and its rest points.
static func mesh_map(mi: MeshInstance3D) -> Array:
	if mi.mesh == null or not mi.mesh.has_meta(&"robe_map"):
		return []
	var c0: PackedFloat32Array = (mi.mesh.get_meta(&"robe_map") as Array)[0]
	var m := PackedVector3Array()
	m.resize(c0.size() / 4)
	for i in m.size():
		m[i] = Vector3(c0[i * 4], c0[i * 4 + 1], c0[i * 4 + 2])
	var arr := mi.mesh.surface_get_arrays(0)
	var c1: PackedFloat32Array = arr[Mesh.ARRAY_CUSTOM1]
	var rest := PackedVector3Array()
	rest.resize(m.size())
	for i in m.size():
		rest[i] = Vector3(c1[i * 4], c1[i * 4 + 1], c1[i * 4 + 2])
	return [m, rest]


## How much of the body's push a coat vertex takes (the shader's robe_push_weight): `m` its map (u, row, blend).
static func push_weight(m: Vector3) -> float:
	return smoothstep(0.9, 1.9, m.y) if m.z > 0.0 else 1.0


## The grid's particles as last drawn in the skeleton's space and their cut (the review's strips and numbers).
func grid_points(cur := true) -> PackedVector3Array:
	return model_x if cur else _rest


func cols() -> int:
	return COLS


func rows() -> int:
	return ROWS


func closed_rows() -> int:
	return _closed_rows


## The structural edges of the grid and their cut lengths (the review's stretch of the simulation itself).
func edges() -> Array:
	return [_ea, _eb, _el]


## The colliders as of the last step (world): ends, radius and bone (the review).
func colliders() -> Array:
	return [_ca1, _cb1, _cap_r, _cap_bone]
