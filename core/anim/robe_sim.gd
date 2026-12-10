extends SkeletonModifier3D
## The robe as real cloth (Luke, 26 Nov: "No clipping, only the body moving the robe", "the robe doesn't unnaturally stretch during
## any of these movements", "Wind and rain affect the wanderer's clothing ... these weather effects absolutely ignore legs").
## The coat's skirt below the waist (the coat tails with it) is a position-based cloth: a grid of particles laid on the garment's own
## surface at rest (COLS round him, ROWS from the waist to the hem; the front split open below where the panels part), simulated in
## the world at a fixed 60 Hz:
##   * stretch held: every edge of the grid and both diagonals of every cell (shear) at its cut length (hard, both ways but a soft
##     give in compression), each particle tethered to its waist point no further than down its own column (long-range
##     attachments: no sag can grow the skirt); a last pass clamps every edge to its cut length + STRETCH_LIM;
##   * bend: the curvature along each row and down each column held toward the cut's (a linear bending model);
##   * the waistband pinned to the hips (two rows: a ghost row above the waist gives the drape its tangent);
##   * the body solid: capsules on the thighs, shins, boots, toes, both forearms and hands, fitted to his trousers and boots
##     (core/anim/cloth_body.gd), swept between drawn frames, every particle and every row's and column's edge midpoint pushed
##     out of them each substep with friction (the legs carry the cloth, they never pass through it); not the staff (Luke, round
##     10: the narrower robe clears its carry);
##   * the fronts (round 14): the outer left front wrapped over the inner right one (the inner kept OVERLAP_SEP under the outer
##     wherever they overlap), each front's edge buttoned to the cloth of the other front it lies on at rest; a button holds while
##     the two lie within BUTTON_HOLD (.. BUTTON_HOLD_HEM) of each other and lets go beyond it (legs spread in the saddle): the fronts
##     part, they do not stretch to a sheet;
##   * forces: gravity, the body's motion as inertia (a share of the hips' frame motion carried, the rest felt: it swings on
##     stops, turns, pivots, landings), air drag on each panel's face (it trails a run), the weather's wind with travelling
##     gusts and a flutter that grows in a gale (the legs block it: they are colliders), the back hem heavier against the air,
##     rain or snow making it heavier and limper (WandererMotion.soak);
##   * a weak drive back toward the garment as cut and a maximum distance from it (no explosion);
##   * in the saddle (W96, 2 Dec): the horse is five more colliders (its barrel, back, neck, the saddle's cantle and pommel:
##     core/anim/robe_ride.gd) and the cut the cloth is driven to is the riding cut, carried by the saddle (his skeleton's
##     frame), its rows free to bunch (no push back from a compression): level along each leg under the knee, across the croup.
## Stable from 30 to 144 Hz (fixed 60 Hz steps, drawn between the last two in the hips' frame), reset to the cut on a teleport, a
## respawn or a long stall.
## Round 10 (Luke: the solver under 0.3 ms of CPU a frame): the step runs on the GPU, a compute shader on the main
## RenderingDevice (core/anim/robe_sim.glsl: one workgroup, a particle an invocation, the constraints in colour batches), which
## writes the particles as drawn straight into the texture the cloth shaders read (robe_tex, a Texture2DRD): no readback. The CPU
## only gathers the hips and the colliders, packs them (one small buffer a frame) and queues the dispatch on the render thread.
## Without a RenderingDevice (headless, the Compatibility renderer) setup() declines and the robe keeps its chains at rest.
## The mesh follows the grid on the GPU (core/anim/robe_sim.gdshaderinc, included by the cloth shaders): every coat vertex below
## the waist is embedded once at setup (its place in the grid, its rest position, normal and tangent in CUSTOM0..3 of a rebuilt
## mesh, every level of detail), drawn as the grid's cubic B-spline surface plus its own offset in the surface's frame; the waist
## blends into the skinned torso over a band. embed_weights() / embed_fast() are the shader's CPU twin (the review reads the
## particles back with sync() and measures the coat as drawn with them). The garment is measured, and the coat meshes embedded,
## in core/anim/robe_grid.gd.
## Built by ClothSprings.attach when the skeleton's meta "robe_sim" names the garment (the wanderer's WandererClips sets it); the
## robe's spring chains are then left out.
## No class_name (project rule): const RobeSim := preload("res://core/anim/robe_sim.gd")

const ClothBody := preload("res://core/anim/cloth_body.gd")
const RobeGrid := preload("res://core/anim/robe_grid.gd")
const RobeRide := preload("res://core/anim/robe_ride.gd")
const GLSL := "res://core/anim/robe_sim.glsl"

const COLS := RobeGrid.COLS              ## particles round him (the garment is measured in core/anim/robe_grid.gd)
const FREE_ROWS := RobeGrid.FREE_ROWS
const ROWS := RobeGrid.ROWS
const N := COLS * ROWS                   ## (the compute shader's workgroup: its COLS, ROWS and N must match)
const STEP := 1.0 / 60.0                 ## s: the cloth steps at a fixed 60 Hz (drawn between its last two steps in the hips' frame:
                                         ## the belt exact on the hips at any frame rate; 144 Hz frames mostly only draw)
const MAX_SUB := 4
const ITER := 2                          ## constraint passes a substep
const FINAL_PASSES := 3                  ## then the length alone, this many passes (it has the last word)
const GRAV := 9.8
const THICK := 0.016                     ## m: a particle keeps this clear of the body's skin (the wool and a lining)
const MID_THICK := 0.010                 ## an edge's midpoint this clear
const FRICTION := 0.1                    ## of the slide along a leg it is touching, taken away each substep
const DAMP := 1.2                        ## 1/s: the cloth's own damping, relative to the hips' travel
const DAMP_WET := 2.6
const WIND_GAIN := 1.7                   ## the weather's wind on the panels against the air of his own travel (a gale streams the
                                         ## robe and ripples it; a run only trails it a little)
const BACK_HEAVY := 2.0                  ## the back hem's weight against the air (the rows toward the hem, behind him)
const OVERLAP_SEP := 0.018               ## m: the inner front kept this far under the outer where they overlap (the coat's own gap
                                         ## there: wanderer_skirt.py GAP; more stood the outer front off the inner at rest)
const BUTTON_SLACK := Vector2(0.004, 0.012)   ## m: a button's give before it pulls (under the belt, at the hem)
const BUTTON_HOLD := Vector2(0.10, 0.22)      ## m apart: a button holds fully up to x and has let go at y, under the belt;
const BUTTON_HOLD_HEM := Vector2(0.26, 0.45)  ## and at the hem (a walk's leading shin carries one front 15-25 cm out there: the fronts
                                         ## parted to a V at every step; held, the other front goes with it. Knees in the saddle
                                         ## are 50 cm apart: they still part)
const BUTTON_FIRM := 0.6                 ## m: while his knees are together a button holds to this far apart (gone at 1.5 x): the fronts
                                         ## are as good as sewn, as round 11's closed cloth was, in every stride, turn and strafe (held by
                                         ## distance alone they flew open in a pivot). They are let go by the legs, not by the cloth:
const OPEN_KNEES := Vector2(0.42, 0.54)  ## m between the knees across him (0.32 at rest, ~0.6 in the saddle): from x the buttons ease
                                         ## to their own holds, all of it at y
const BUTTON_COLS := 5                   ## the other front's columns from its edge a button may lie on
const LIFT_MAX := 2.5                    ## m/s2: the most the air lifts a panel (a quarter of its weight)
const FLAP := 0.08                       ## m: the flutter's shake at the hem in a strong wind (W30: thrown as a force of it times its
                                         ## frequency squared, so a storm's 4-5 m/s shakes the hem ~2 cm at 2.5-3 Hz, a gale ~6 cm at 5 Hz)
const AERO := 0.3                        ## 1/s: the air on a panel's face per m/s of wind across it
const DRIVE := 2.6                       ## 1/s: back toward the garment as cut, at the hem (stronger up toward the waist)
const DRIVE_TOP := 14.0
const BACK_DRIVE := 2.0                  ## the back's hem driven this much harder (round 11: see _build_constraints)
const MAXD_HEM := 0.9                    ## m: the most a hem particle may stray from the cut (the waist row: 0; a sprinting knee
                                         ## carries the front half a metre out)
const INERTIA_LIN := 0.42                ## the share of the hips' frame motion the cloth feels (the rest it is carried by)
const INERTIA_ANG := 0.45
const BEND_COL := 0.25                   ## down the columns: softer (the hem swings and the wind ripples it)
const BEND_EDGE := 0.7                    ## down the outer front's edge columns (the band): it hangs straight, it does not crumple
const BAND_COLS := 3                     ## (the band is the outer front's first 10 cm: its edge column and the two beside it)
const BEND := 0.45                       ## of a curvature error (along a row or down a column, against the cut's) taken out a pass
const COMPRESS := 0.9                    ## how much of a compression the edges push back in one pass
const THIGH_DROP := 0.35                 ## the thighs' colliders start this far down the thigh (their round top end stood out of
                                         ## the hips into the coat's waist, where the coat hangs from the belt anyway)
const WAIST_CLEAR := 0.01                ## m: a thigh's collider keeps this clear of the pinned waist row (ClothBody.clear_of)
const WAIST_T_MAX := 0.6                 ## ... its top end moved down the thigh at most this share of it (the knee stays solid)
const STRETCH_LIM := 0.005               ## the last pass clamps every edge to its cut length + this
const THIGH_ROW := 2                     ## rows above this (the two just under the belt) let a thigh raised to the hip pass under
                                         ## them; the GPU push (core/anim/cloth_push.gdshaderinc) lays the wool on it there
const LEG_PAD := {"UpperLeg": 0.03, "LowerLeg": 0.010, "Foot": 0.012}
                                         ## m: the colliders grown for the skirt (round 11): ClothBody fits them to the trousers'
                                         ## inner surface, and the knee's wrap stood out of them through the cloth (shins grown 3 cm
                                         ## took the back's cloth forward). 2 Dec: the shins and heels a centimetre: the cloth lies on
                                         ## a capsule at its particles, and between them its triangles cut a chord inside it: the
                                         ## heel's back and the calf showed through the back of the skirt in a walk and the lunge
const RESET_JUMP := 1.5                  ## m: the hips moving further than this in one drawn frame is a teleport
const SNAP_OFF := 0.3                    ## m: ... and this far in the frame he leaves the saddle (put down at once, not climbing off)
const MAXCOL := 24                       ## (the shader's colour batches and colliders: robe_sim.glsl MAXCOL, MAXC)
const MAXC := 20
const F_HF := 0                          ## the frame buffer's layout (vec4 index; robe_sim.glsl F_*)
const F_RQ := 16
const F_HC := 28
const F_CARRY := 32
const F_PIVOT := 33
const F_LIN := 34
const F_VEL := 35
const F_WIND := 36
const F_MISC := 37
const F_MISC2 := 38
const F_H1I := 39
const F_DRAW := 43
const F_H1 := 47
const F_TUNE := 51
const F_CAP := 54
const F_RIDE := F_CAP + MAXC * 4          ## x: the seat's weight (0 on foot .. 1 in the saddle), y: the drive, z/w: the croup's y/z
const F_SX := F_RIDE + 1                 ## 4 substeps' skeleton (mat4): what carries the riding cut
const F_SIZE := F_SX + 16


var sk: Skeleton3D
var _k := 1.0                            ## the skeleton's world scale (the wanderer's rig: Player.BODY_SCALE): the cut's lengths are
                                         ## skeleton metres, the sim's are world metres
var step_dt := 0.0                       ## the drawn frame's time, set by the owner before each skel.advance() (WandererClips.frame)
var wind := Vector3.ZERO                 ## world m/s: the weather's wind with its gusts (WandererMotion.robe_wind)
var turb := 0.0                          ## 0..1 the wind's turbulence (the flutter)
var _wrap_k := 0.0                       ## the coat's clearance off the legs, by pace (0 walk .. 1 run)
var _wrap_sent := -1.0
var soak := 0.0                          ## 0..1 how wet the wool is
const HORSE := 5                         ## the horse's capsules (RobeRide.capsules)
const RIDE_IN := 3.0                     ## 1/s: the riding cut eased in as he sits, out as he gets down
const RIDE_DRIVE := 2.5                  ## the drive toward the riding cut over the standing one's (a gallop's bounce stays a ripple)
var saddle := Vector3.ZERO               ## the horse's barrel under him while he rides (CharacterRig.saddle: half width, its centre below
                                         ## the pelvis, half length; the rig's metres; zero: on foot): its colliders and the riding
                                         ## cut follow from it (core/anim/robe_ride.gd)
var croup := Vector3.ZERO                ## the horse's croup against its saddle, world metres (CharacterRig.croup, set by Horse each frame):
                                         ## the colliders' and the riding cut's back ends go with it (a gallop's beat drops the croup
                                         ## a hand under the saddle: the saddle's back showed under the back hem)
var _croup := Vector3.ZERO               ## the same in his skeleton's space, this frame
var _saddle_on := false
var _saddle_for := Vector3.ZERO          ## the barrel the riding cut and the capsules were last made for
var _ride := 0.0                         ## 0 on foot .. 1 in the saddle (eased)
var _ride_caps: Array = []
var _sx0 := Transform3D.IDENTITY         ## the skeleton in the world, last stepped frame
var live := false                        ## set up and stepping
var enabled := true                      ## (a review may freeze it: the cut, rigid on the hips)
var readback := false                    ## (the review: sync() reads the particles back into model_x; never in play)
var substeps_last := 0
var last_us := 0                         ## the main thread's share of the last frame (gather, pack, queue)
var rt_us := 0                           ## the render thread's share (upload the frame's buffer, record the dispatch)
var reset_count := 0
var dbg := 0                             ## (the review's switches: 1 no colliders, 2 no bending, 4 no tethers, 16 no final leash,
                                         ## 32 no overlap rule, 64 no buttons)
var model_x := PackedVector3Array()      ## the particles in the skeleton's (= the meshes') space as last read back (the review's twin)

var _hips := -1
var _hips_rest_inv := Transform3D.IDENTITY
var _hips_rest_q := Quaternion.IDENTITY      ## (the inverse of the hips' rest turn)
var _hrest_o := Vector3.ZERO
var _n := 0
var _rest := PackedVector3Array()        ## per particle: the garment as cut, skeleton space at rest
var _w := PackedFloat32Array()           ## inverse mass (0: pinned)
var _ea := PackedInt32Array()            ## the edges (rows, columns, both diagonals of every cell): ends, cut length
var _eb := PackedInt32Array()
var _el := PackedFloat32Array()
var _closed_rows := 0                    ## rows above the split's top: the seam between the last column and the first is sewn
var _knees := PackedInt32Array()         ## the two knees' bones
var _open := 0.0                         ## 0 knees together .. 1 spread (the saddle): how far the buttons are let go
var _cap_bone := PackedInt32Array()      ## the colliders: bone, ends in the bone's rest frame, radius, side (1: a leg, the skirt
var _cap_la := PackedVector3Array()      ## outside it; -1: an arm or a hand, the skirt inside it)
var _cap_lb := PackedVector3Array()
var _cap_r := PackedFloat32Array()
var _cap_side := PackedFloat32Array()
var _cap_up := PackedVector3Array()      ## a thigh's start near its hip joint (bone rest frame) and its rest direction (zero for the
var _cap_dir := PackedVector3Array()     ## others): a raised thigh's collider reaches up to the joint (round 11, as ClothBody's)
var _ca0 := PackedVector3Array()         ## their ends in the world, last stepped frame and this one
var _cb0 := PackedVector3Array()
var _ca1 := PackedVector3Array()
var _cb1 := PackedVector3Array()
var _h0 := Transform3D.IDENTITY          ## the hips' cut in the world, last stepped frame
var _h_ok := false
var _hp0 := Vector3.ZERO                 ## the hips in the world, last drawn frame (the teleport test)
var _foot_bones := PackedInt32Array()
var _waist := PackedVector3Array()       ## the waist row in the world this frame
var _feet := PackedInt32Array()          ## the boots' colliders (Foot, Toes) and their radii as fitted
var _foot_r := PackedFloat32Array()
var _t := 0.0
var _acc := 0.0                          ## time not yet stepped (s)
var _fb := PackedFloat32Array()          ## the frame buffer as packed (F_SIZE vec4)
var _part_bytes := PackedByteArray()     ## the static buffers, kept until the render thread has made them
var _cons_bytes := PackedByteArray()
var _img_bytes := PackedByteArray()
var _spirv: RDShaderSPIRV
var _tex: Texture2D                      ## what the materials read: the rest until the GPU's texture is made, then that
var _tex_rd: Texture2DRD
var _mats: Array = []
var _bound := 0
# the render thread's (made and used only there)
var _rd_ready := false
var _rd_queued := false
var _shader := RID()
var _pipe := RID()
var _b_state := RID()
var _b_part := RID()
var _b_cons := RID()
var _b_frame := RID()
var _tex_rid := RID()
var _uset := RID()
var _rb := PackedByteArray()


# --- setup --------------------------------------------------------------------------------------------------------------

## Build the cloth for `skel` from its coat mesh instances (`coats`: the full mesh first, then its levels of detail), drawn by the
## ShaderMaterials `mats` (the robe's particles are their robe_tex). False when the garment cannot carry it or there is no
## RenderingDevice to step it on.
func setup(skel: Skeleton3D, coats: Array, mats: Array) -> bool:
	sk = skel
	_hips = sk.find_bone("Hips")
	if _hips < 0 or coats.is_empty() or RenderingServer.get_rendering_device() == null:
		return false
	var sf := load(GLSL) as RDShaderFile
	if sf == null:
		return false
	_spirv = sf.get_spirv()
	if _spirv == null or _spirv.compile_error_compute != "":
		push_warning("robe_sim.glsl: " + (_spirv.compile_error_compute if _spirv != null else "no SPIR-V"))
		return false
	var base := coats[0] as MeshInstance3D
	if base == null or base.mesh == null or base.skin == null:
		return false
	var grid: Dictionary = RobeGrid._grid(sk, base)
	if grid.is_empty():
		return false
	_hips_rest_inv = sk.get_bone_global_rest(_hips).affine_inverse()
	_hips_rest_q = sk.get_bone_global_rest(_hips).basis.get_rotation_quaternion().inverse()
	_hrest_o = sk.get_bone_global_rest(_hips).origin
	_rest = grid["rest"]
	_closed_rows = grid["closed"]
	_knees = PackedInt32Array([sk.find_bone("LeftLowerLeg"), sk.find_bone("RightLowerLeg")])
	_n = _rest.size()
	_k = sk.global_basis.get_scale().y if sk.is_inside_tree() else 1.0
	if _n != N:
		return false
	if not _build_constraints():
		return false
	_build_colliders()
	_foot_bones = PackedInt32Array([sk.find_bone("LeftToes"), sk.find_bone("RightToes"), sk.find_bone("LeftFoot"), sk.find_bone("RightFoot")])
	model_x = _rest.duplicate()
	# the meshes: every coat level of detail embedded in the grid (CUSTOM0..3), the same materials over them
	for mi: MeshInstance3D in coats:
		var em := RobeGrid._embedded(mi, grid)
		if em == null:
			continue
		var over: Array = []
		for s in mi.mesh.get_surface_count():
			over.append(mi.get_surface_override_material(s))
		mi.mesh = em
		for s in over.size():
			mi.set_surface_override_material(s, over[s])
		mi.set_instance_shader_parameter(&"robe_on", 1.0)
	# the texture: the particles (as drawn) over the rest (constant), both the cut until the first step
	var img := PackedFloat32Array()
	img.resize(N * 2 * 4)
	for l in 2:
		for i in N:
			var o := (l * N + i) * 4
			img[o] = _rest[i].x
			img[o + 1] = _rest[i].y
			img[o + 2] = _rest[i].z
			img[o + 3] = 1.0
	_img_bytes = img.to_byte_array()
	_tex = ImageTexture.create_from_image(Image.create_from_data(COLS, ROWS * 2, false, Image.FORMAT_RGBAF, _img_bytes))
	_tex_rd = Texture2DRD.new()
	_fb.resize(F_SIZE * 4)
	_put4(F_TUNE, THICK, MID_THICK, FRICTION, WIND_GAIN)
	_put4(F_TUNE + 1, LIFT_MAX, AERO, COMPRESS, STRETCH_LIM)
	_put4(F_TUNE + 2, OVERLAP_SEP, GRAV, FLAP, 0.0)
	_mats = mats                          # (the skeleton's "cloth_push_mats": WandererLook appends its snow pass to it later)
	for m: ShaderMaterial in _mats:
		_bind(m)
	_bound = _mats.size()
	_rd_queued = true
	RenderingServer.call_on_render_thread(_rt_init)
	live = true
	return true


## A material that draws the coat (the cloth shader, the snow pass) gets the grid's texture and shape.
func _bind(m: ShaderMaterial) -> void:
	m.set_shader_parameter(&"robe_tex", _tex)
	m.set_shader_parameter(&"robe_cols", COLS)
	m.set_shader_parameter(&"robe_rows", ROWS)
	m.set_shader_parameter(&"robe_closed", _closed_rows)


## The constraints, packed for the shader: per particle its rest, inverse mass, leash, drive, air and tether length; the edges,
## the bends and the clasps, the edges and the bends each sorted into colours (greedy: no two of a colour share a free particle).
func _build_constraints() -> bool:
	_w.resize(_n)
	var maxd := PackedFloat32Array()
	var drive := PackedFloat32Array()
	var tlen := PackedFloat32Array()
	var aero := PackedFloat32Array()
	maxd.resize(_n)
	drive.resize(_n)
	tlen.resize(_n)
	aero.resize(_n)
	for r in ROWS:
		var f := clampf(float(r - 1) / FREE_ROWS, 0.0, 1.0)
		for k in COLS:
			var i := r * COLS + k
			_w[i] = 0.0 if r <= 1 else 1.0
			maxd[i] = MAXD_HEM * _k * pow(f, 0.6)
			drive[i] = lerpf(DRIVE_TOP, DRIVE, pow(f, 0.35))
			var l := 0.0
			for rr in range(2, r + 1):
				l += _rest[rr * COLS + k].distance_to(_rest[(rr - 1) * COLS + k])
			tlen[i] = l * _k
			# the air's grip (round 10: the back's lower rows hang heavier: a head gale streamed the back panel off his legs)
			var p := _rest[i] - _hrest_o
			var back := smoothstep(0.2, 0.85, -p.z / maxf(Vector2(p.x, p.z).length(), 0.01))
			aero[i] = 1.0 / (1.0 + BACK_HEAVY * back * f * f)
			# round 11: the closed front carries the skirt round with a stride (the leading knee takes the front out); the back's
			# lower rows are driven back to the cut harder so the back hem stays over the trailing calf
			drive[i] *= 1.0 + BACK_DRIVE * back * f
	var emid := PackedInt32Array()          # 1: a row's or a column's edge clear of the belt rows (its midpoint meets the body)
	var add := func(a: int, b: int) -> void:
		if _w[a] == 0.0 and _w[b] == 0.0:
			return
		_ea.append(a)
		_eb.append(b)
		_el.append(_rest[a].distance_to(_rest[b]) * _k)
		var st := absi(a - b) == 1 or absi(a - b) == COLS or absi(a - b) == COLS - 1 and a / COLS == b / COLS
		emid.append(1 if st and mini(a, b) >= THIGH_ROW * COLS else 0)
	for r in ROWS:
		var seam := r < _closed_rows
		for k in COLS:
			var i := r * COLS + k
			if k + 1 < COLS:
				add.call(i, i + 1)
			elif seam:
				add.call(i, r * COLS)
			if r + 1 < ROWS:
				add.call(i, i + COLS)
				# shear: both diagonals of the cell (without them a cell sheared freely into a diamond)
				if k + 1 < COLS:
					add.call(i, i + COLS + 1)
					add.call(i + 1, i + COLS)
				elif r + 1 < _closed_rows:
					add.call(i, (r + 1) * COLS)
					add.call(r * COLS, i + COLS)
	var ta := PackedInt32Array()
	var tb := PackedInt32Array()
	var tc := PackedInt32Array()
	var tk := PackedVector3Array()           # the cut's second difference (a + c - 2b) in the hips' rest frame: the curvature kept
	var tkk := PackedFloat32Array()          # strength (round the rows firmer than down the columns) / (wa + wc + 4 wb)
	var tri := func(a: int, b: int, c: int) -> void:
		var ws := _w[a] + _w[c] + 4.0 * _w[b]
		if ws <= 0.0:
			return
		ta.append(a)
		tb.append(b)
		tc.append(c)
		tk.append((_rest[a] + _rest[c] - _rest[b] * 2.0) * _k)
		var along_row := absi(c - a) == 2 or absi(c - a) == COLS - 2
		tkk.append((BEND if along_row else (BEND_EDGE if b % COLS < BAND_COLS and b / COLS >= _closed_rows else BEND_COL)) / ws)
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
	# the buttons (round 14): two an open row, the outer front's edge on the inner front's cloth under it and the inner front's
	# edge on the outer front's cloth over it, each where it lies at rest (a point between two of the other front's particles).
	# The old clasp tied the two EDGES together, which lie the overlap apart: it let them slide that far past each other.
	var ca := PackedInt32Array()             # the edge's particle
	var cb := PackedInt32Array()             # the two particles of the other front it lies between
	var cc := PackedInt32Array()
	var ct := PackedFloat32Array()           # where between them (0 at cb)
	var cl := PackedFloat32Array()           # its length (the rest distance + the give)
	var ch := PackedVector2Array()           # holds fully up to x apart, has let go at y
	for r in range(_closed_rows, ROWS):
		var f := clampf(float(r - 1) / FREE_ROWS, 0.0, 1.0)
		for side in 2:
			var a := r * COLS + (0 if side == 0 else COLS - 1)
			var best := -1
			var bt := 0.0
			var bd := INF
			for q in BUTTON_COLS - 1:
				var b := r * COLS + (COLS - 1 - q if side == 0 else q)
				var c := r * COLS + (COLS - 2 - q if side == 0 else q + 1)
				var bc := _rest[c] - _rest[b]
				var t := clampf((_rest[a] - _rest[b]).dot(bc) / maxf(bc.length_squared(), 1e-9), 0.0, 1.0)
				var d := _rest[a].distance_to(_rest[b] + bc * t)
				if d < bd:
					bd = d
					bt = t
					best = q
			ca.append(a)
			cb.append(r * COLS + (COLS - 1 - best if side == 0 else best))
			cc.append(r * COLS + (COLS - 2 - best if side == 0 else best + 1))
			ct.append(bt)
			cl.append((bd + lerpf(BUTTON_SLACK.x, BUTTON_SLACK.y, f)) * _k)
			ch.append(BUTTON_HOLD.lerp(BUTTON_HOLD_HEM, f) * _k)
	var ecol := _colour([_ea, _eb])
	var bcol := _colour([ta, tb, tc])
	if ecol.is_empty() or bcol.is_empty():
		return false
	var ne := 0
	var nb := 0
	for c in ecol:
		ne = maxi(ne, c + 1)
	for c in bcol:
		nb = maxi(nb, c + 1)
	# the constraint buffer: the header, the edges by colour, the bends by colour (two vec4 each), the clasps
	var head := 2 + MAXCOL
	var total := head + _el.size() + ta.size() * 2 + ca.size() * 2
	var cbuf := PackedByteArray()
	cbuf.resize(total * 16)
	var at := head
	for col in ne:
		var s0 := at
		for e in _el.size():
			if ecol[e] != col:
				continue
			cbuf.encode_s32(at * 16, _ea[e])
			cbuf.encode_s32(at * 16 + 4, _eb[e])
			cbuf.encode_float(at * 16 + 8, _el[e])
			cbuf.encode_s32(at * 16 + 12, emid[e])
			at += 1
		cbuf.encode_s32((1 + col) * 16, s0)
		cbuf.encode_s32((1 + col) * 16 + 4, at)
	for col in nb:
		var s0 := at
		for e in ta.size():
			if bcol[e] != col:
				continue
			cbuf.encode_s32(at * 16, ta[e])
			cbuf.encode_s32(at * 16 + 4, tb[e])
			cbuf.encode_s32(at * 16 + 8, tc[e])
			cbuf.encode_float(at * 16 + 12, tkk[e])
			cbuf.encode_float(at * 16 + 16, tk[e].x)
			cbuf.encode_float(at * 16 + 20, tk[e].y)
			cbuf.encode_float(at * 16 + 24, tk[e].z)
			at += 2
		cbuf.encode_s32((1 + col) * 16 + 8, s0)
		cbuf.encode_s32((1 + col) * 16 + 12, at)
	var c0 := at
	for e in ca.size():                      # (two vec4 a button; a row's two run one after the other: robe_sim.glsl)
		cbuf.encode_s32(at * 16, ca[e])
		cbuf.encode_s32(at * 16 + 4, cb[e])
		cbuf.encode_s32(at * 16 + 8, cc[e])
		cbuf.encode_float(at * 16 + 12, ct[e])
		cbuf.encode_float(at * 16 + 16, cl[e])
		cbuf.encode_float(at * 16 + 20, ch[e].x)
		cbuf.encode_float(at * 16 + 24, ch[e].y)
		cbuf.encode_float(at * 16 + 28, BUTTON_FIRM * _k)
		at += 2
	for v in [[0, ne], [4, nb], [8, c0], [12, ca.size()]]:
		cbuf.encode_s32(v[0], v[1])
	var hx := (1 + MAXCOL) * 16
	for v in [[0, _closed_rows], [4, ITER], [8, FINAL_PASSES], [12, THIGH_ROW]]:
		cbuf.encode_s32(hx + v[0], v[1])
	_cons_bytes = cbuf
	var part := PackedFloat32Array()
	part.resize(N * 16)                       # (rest, prm, prm2, the riding cut: the cut itself until he rides)
	for i in N:
		part[i * 4] = _rest[i].x
		part[i * 4 + 1] = _rest[i].y
		part[i * 4 + 2] = _rest[i].z
		part[i * 4 + 3] = 1.0
		part[(N + i) * 4] = _w[i]
		part[(N + i) * 4 + 1] = maxd[i]
		part[(N + i) * 4 + 2] = drive[i]
		part[(N + i) * 4 + 3] = aero[i]
		part[(2 * N + i) * 4] = tlen[i]
		part[(3 * N + i) * 4] = _rest[i].x
		part[(3 * N + i) * 4 + 1] = _rest[i].y
		part[(3 * N + i) * 4 + 2] = _rest[i].z
	_part_bytes = part.to_byte_array()
	return true


## Greedy colours for constraints over the particles (`ends`: one index array per end): no two constraints of one colour share a
## free particle (pinned ones are only read). Empty when more than MAXCOL colours would be needed.
func _colour(ends: Array) -> PackedInt32Array:
	var used := PackedInt64Array()
	used.resize(_n)
	var n := (ends[0] as PackedInt32Array).size()
	var out := PackedInt32Array()
	out.resize(n)
	for e in n:
		var m := 0
		for arr: PackedInt32Array in ends:
			if _w[arr[e]] > 0.0:
				m |= used[arr[e]]
		var c := 0
		while ((m >> c) & 1) == 1:
			c += 1
		if c >= MAXCOL:
			return PackedInt32Array()
		out[e] = c
		for arr: PackedInt32Array in ends:
			if _w[arr[e]] > 0.0:
				used[arr[e]] |= 1 << c
	return out


## The colliders: ClothBody's capsules (fitted to his trousers, boots and gloves) on the bones a skirt can meet.
func _build_colliders() -> void:
	# (not the pelvis or the waist: the skirt hangs from the belt there, its top rows pinned)
	var want := ["LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot",
		"LeftToes", "RightToes", "LeftHand", "RightHand", "LeftLowerArm", "RightLowerArm"]
	for c: Array in ClothBody.capsules(sk):
		if not want.has(String(c[0])) or _cap_bone.size() >= MAXC - HORSE:
			continue
		var bi := sk.find_bone(c[0])
		if bi < 0:
			continue
		var inv := sk.get_bone_global_rest(bi).affine_inverse()
		var ca: Vector3 = c[1]
		var up := String(c[0]).ends_with("UpperLeg")
		var hip := sk.get_bone_global_rest(bi).origin
		if up:
			ca = ca.lerp(c[2] as Vector3, THIGH_DROP)          # (from ClothBody's start, itself a third of the way down)
		_cap_up.append(inv * hip.lerp(c[2] as Vector3, ClothBody.THIGH_TOP) if up else Vector3.ZERO)
		_cap_dir.append(((c[2] as Vector3) - hip).normalized() if up else Vector3.ZERO)
		_cap_bone.append(bi)
		_cap_side.append(-1.0 if String(c[0]).ends_with("Hand") or String(c[0]).ends_with("Arm") else 1.0)
		_cap_la.append(inv * ca)
		_cap_lb.append(inv * (c[2] as Vector3))
		_cap_r.append((float(c[3]) + float(LEG_PAD.get(String(c[0]).trim_prefix("Left").trim_prefix("Right"), 0.0))) * _k)
	# the lantern (28 Nov; Luke: "when the lamp goes inside the dress it seems to light those up"): it hangs from the left hand on a
	# swinging chain bone and was no collider, so it swung into the skirt and lit the cloth from inside. Its body, the glass and
	# frame (G_LanternFrame: 0.69 to 1.05 m up, 0.14 m across at rest), is one more capsule, outside like a hand
	for lb in ["Cloth_lantern_0_1", "Prop_Lantern"]:
		var li := sk.find_bone(lb)
		if li < 0 or _cap_bone.size() >= MAXC - HORSE:
			continue
		var lr := sk.get_bone_global_rest(li)
		var top := Vector3(lr.origin.x, minf(lr.origin.y + 0.16, 1.0), lr.origin.z)
		var bot := Vector3(lr.origin.x, top.y - 0.26, lr.origin.z)
		var linv := lr.affine_inverse()
		_cap_up.append(Vector3.ZERO)
		_cap_dir.append(Vector3.ZERO)
		_cap_bone.append(li)
		_cap_side.append(-1.0)
		_cap_la.append(linv * top)
		_cap_lb.append(linv * bot)
		_cap_r.append(0.07 * _k)
		break
	var nc := _cap_bone.size()
	_waist.resize(COLS)
	_foot_r = _cap_r.duplicate()
	for c in nc:
		if String(sk.get_bone_name(_cap_bone[c])).ends_with("Foot") or String(sk.get_bone_name(_cap_bone[c])).ends_with("Toes"):
			_feet.append(c)
	_ca0.resize(nc + HORSE)               # (each by name: a packed array put in an Array is a copy; + the horse's)
	_cb0.resize(nc + HORSE)
	_ca1.resize(nc + HORSE)
	_cb1.resize(nc + HORSE)
	for h in HORSE:
		_cap_r.append(0.0)
		_cap_side.append(2.0)             # (set with the saddle: RobeRide.capsules)


# --- the step -----------------------------------------------------------------------------------------------------------

## Back to the garment as cut, at rest on the hips as they are now (a teleport, a respawn): in the saddle the seat's cut, on foot
## the standing one, never the blend between (the next frame's reset, _process_modification).
func reset() -> void:
	_h_ok = false


## Each drawn frame: the hips and the colliders gathered, the frame's steps (0..MAX_SUB at 60 Hz) and the draw packed, the
## dispatch queued on the render thread (it runs before this frame is drawn).
func _process_modification() -> void:
	if not live or sk == null:
		return
	var t_us := Time.get_ticks_usec()
	if not _rd_ready:
		return
	if _tex != _tex_rd:                       # the GPU's texture is made (and wrapped): the materials read it from now on
		_tex = _tex_rd
		for m: ShaderMaterial in _mats:
			_bind(m)
		_bound = _mats.size()
	elif _mats.size() != _bound:              # a material added since (the snow pass)
		for k in range(_bound, _mats.size()):
			_bind(_mats[k])
		_bound = _mats.size()
	var dt := step_dt
	step_dt = 0.0
	var sx := sk.get_global_transform_interpolated()
	var hpose := sx * sk.get_bone_global_pose(_hips)
	var h1 := hpose * _hips_rest_inv                                     # the cut, carried by the hips (world)
	var jump := hpose.origin.distance_to(_hp0)                           # (the hips themselves: h1's origin swings ~2 m in a roll)
	_hp0 = hpose.origin
	var nc := _cap_bone.size()
	var hq := hpose.basis.get_rotation_quaternion() * _hips_rest_q
	for k in _waist.size():                   # (9 Dec, W1) the waist row as pinned this frame: a raised thigh's collider swelled
		_waist[k] = h1 * _rest[COLS + k]      # through it, and the front's columns under the belt could not leave the thigh
	for c in nc:
		var g := sx * sk.get_bone_global_pose(_cap_bone[c])          # (the ends are kept in the bone's own rest frame)
		_ca1[c] = g * _cap_la[c]
		_cb1[c] = g * _cap_lb[c]
		if _cap_dir[c] != Vector3.ZERO:                             # a raised thigh: its collider reaches up toward the joint
			var raise := smoothstep(ClothBody.THIGH_RAISE.x, ClothBody.THIGH_RAISE.y, (hq * _cap_dir[c]).angle_to((_cb1[c] - g.origin).normalized()))
			if raise > 0.0:
				_ca1[c] = _ca1[c].lerp(g * _cap_up[c], raise)
			_ca1[c] = ClothBody.clear_of(_ca1[c], _cb1[c], _cap_r[c] + THICK + WAIST_CLEAR * _k, _waist, WAIST_T_MAX)
	var riding := saddle.x > 0.0
	# (W109, 2 Dec: in the frame he sat, the horse's five colliders came in round a skirt still hanging as on foot, inside the barrel,
	# and threw it up and out for frames before it settled) taking the saddle starts the cloth again as the seat's cut, on him as he
	# is now. Leaving it eases back to the standing cut down the climb off (no jump: the cloth is already round his legs), unless
	# he was put off at once (dismount(false): travel, a fall, a respawn): then the standing cut, where he now stands
	var switched := riding != _saddle_on and (riding or jump > SNAP_OFF)
	if riding:                                # the horse under him, in his skeleton's own frame (the saddle carries it)
		if saddle != _saddle_for:
			_saddle_for = saddle
			_ride_caps = RobeRide.capsules(saddle, _k)
			RenderingServer.call_on_render_thread(_rt_ride.bind(RobeRide.cut(_rest, COLS, ROWS, saddle, _k)))
		_croup = sx.basis.inverse() * croup
		for h in HORSE:
			var hc: Array = _ride_caps[h]
			_ca1[nc + h] = sx * (hc[0] as Vector3)
			_cb1[nc + h] = sx * ((hc[1] as Vector3) + (_croup if h < 2 else Vector3.ZERO))   # (the barrel's and the back's hind ends: the croup)
			_cap_r[nc + h] = float(hc[2]) * _k
			_cap_side[nc + h] = float(hc[3])
			if not _saddle_on:
				_ca0[nc + h] = _ca1[nc + h]
				_cb0[nc + h] = _cb1[nc + h]
	_saddle_on = riding
	if not riding:
		_croup = Vector3.ZERO
	var to_cut := switched or not _h_ok or dt > 0.25 or jump > RESET_JUMP or not enabled
	_ride = (1.0 if riding else 0.0) if to_cut else move_toward(_ride, 1.0 if riding else 0.0, RIDE_IN * maxf(dt, 0.0))
	var gy := INF
	for b in _foot_bones:
		if b >= 0:
			gy = minf(gy, (sx * sk.get_bone_global_pose(b)).origin.y)
	var ground := (gy - 0.035) if gy != INF else sx.origin.y
	if riding:
		ground -= 1.2 * _k                    # (his feet are in the stirrups: the ground is far under them)
		nc += HORSE
	for c: int in _feet:                      # (9 Dec, W1) the boots' colliders sit on the floor (ClothBody.floor_r)
		_cap_r[c] = ClothBody.floor_r(minf(_ca1[c].y, _cb1[c].y), _foot_r[c] + THICK, ground)
		_ca1[c].y = maxf(_ca1[c].y, ground + _cap_r[c])
		_cb1[c].y = maxf(_cb1[c].y, ground + _cap_r[c])
		_cap_r[c] -= THICK
	var mode := 0
	var ns := 0
	if to_cut:                                # (a teleport, travel, a respawn, a stall, the saddle taken or left: no step across it)
		mode = 2
		_acc = 0.0
		_h_ok = true
		reset_count += 1
	else:
		_acc += maxf(dt, 0.0)
		ns = mini(int(_acc / STEP), MAX_SUB)
		if ns > 0:
			mode = 1
			_acc = minf(_acc - ns * STEP, STEP * 0.999)
	substeps_last = ns
	if mode == 1:
		_pack_step(ns, h1, sx)
	else:
		_fb[F_PIVOT * 4 + 3] = 0.0
		_put_xf(F_SX, sx)
		if mode == 2:
			_h0 = h1
			_sx0 = sx
	_fb[F_LIN * 4 + 3] = float(mode)
	_put_xf(F_H1, h1)
	_put_xf(F_H1I, h1.affine_inverse())
	_put_xf(F_DRAW, sx.affine_inverse() * h1)
	_put4(F_MISC2, ground, clampf(_acc / STEP, 0.0, 1.0), float(dbg), float(nc))
	if _knees[0] >= 0 and _knees[1] >= 0:        # the knees apart across him (the skeleton's own metres): the buttons' release
		var across := sk.get_bone_global_pose(_hips).basis.x.normalized()
		var sep := absf((sk.get_bone_global_pose(_knees[0]).origin - sk.get_bone_global_pose(_knees[1]).origin).dot(across))
		_open = lerpf(_open, smoothstep(OPEN_KNEES.x, OPEN_KNEES.y, sep), 1.0 - exp(-8.0 * maxf(dt, 0.0)))
	_fb[(F_TUNE + 2) * 4 + 3] = _open
	_put4(F_RIDE, smoothstep(0.0, 1.0, _ride), RIDE_DRIVE, _croup.y, _croup.z)   # (z, w: the croup, for the cut behind him)
	for c in nc:
		var o := F_CAP + c * 4
		var a0 := _ca1[c] if mode != 1 else _ca0[c]
		var b0 := _cb1[c] if mode != 1 else _cb0[c]
		_put4(o, a0.x, a0.y, a0.z, _cap_r[c])
		_put4(o + 1, b0.x, b0.y, b0.z, _cap_side[c])
		_put4(o + 2, _ca1[c].x, _ca1[c].y, _ca1[c].z, 0.0)
		_put4(o + 3, _cb1[c].x, _cb1[c].y, _cb1[c].z, 0.0)
		if mode != 0:                         # (a frame that only draws keeps the last step's: the next sweeps from there)
			_ca0[c] = _ca1[c]
			_cb0[c] = _cb1[c]
	if mode == 1:
		_h0 = h1
		_sx0 = sx
		_t += ns * STEP
	RenderingServer.call_on_render_thread(_rt_step.bind(_fb.to_byte_array()))
	last_us = Time.get_ticks_usec() - t_us


## The frame's steps: the hips' cut at each substep (and its turn and centre), the share of the frame's motion the cloth is
## carried by, the hips' velocity, the weather (the shader does the rest).
func _pack_step(ns: int, h1: Transform3D, sx: Transform3D) -> void:
	var dt := ns * STEP
	var vel_h := (h1.origin - _h0.origin) / dt
	var dh := h1 * _h0.affine_inverse()
	var dq := dh.basis.get_rotation_quaternion()
	var spin := dq.get_angle() / dt
	var ang_k := lerpf(1.0 - INERTIA_ANG, 0.9, smoothstep(4.0, 9.0, spin))     # tumbling (a roll, a pivot): carried round with him
	var cq := Quaternion.IDENTITY.slerp(dq, ang_k)
	var lin := (h1.origin - _h0.origin) * (1.0 - INERTIA_LIN)
	for s in ns:
		var hf := _h0.interpolate_with(h1, float(s + 1) / ns)
		_put_xf(F_HF + s * 4, hf)
		var rq := hf.basis.orthonormalized()
		_put4(F_RQ + s * 3, rq.x.x, rq.x.y, rq.x.z, 0.0)
		_put4(F_RQ + s * 3 + 1, rq.y.x, rq.y.y, rq.y.z, 0.0)
		_put4(F_RQ + s * 3 + 2, rq.z.x, rq.z.y, rq.z.z, 0.0)
		var hc := hf * _hrest_o
		_put4(F_HC + s, hc.x, hc.y, hc.z, 0.0)
		_put_xf(F_SX + s * 4, _sx0.interpolate_with(sx, float(s + 1) / ns))
	_put4(F_CARRY, cq.x, cq.y, cq.z, cq.w)
	_put4(F_PIVOT, _h0.origin.x, _h0.origin.y, _h0.origin.z, float(ns))
	_put4(F_LIN, lin.x, lin.y, lin.z, 1.0)
	_put4(F_VEL, vel_h.x, vel_h.y, vel_h.z, STEP)
	# the coat's clearance off the legs by his pace (cloth_push.gdshaderinc robe_wrap_k): tight at a walk, full from a run
	var sp := Vector2(vel_h.x, vel_h.z).length()
	_wrap_k = lerpf(_wrap_k, smoothstep(2.2, 3.8, sp), 1.0 - exp(-maxf(dt, 0.0) * (8.0 if sp > 2.2 else 2.0)))
	if absf(_wrap_k - _wrap_sent) > 0.02 or (_wrap_k < 0.001 and _wrap_sent != 0.0) or (_wrap_k > 0.999 and _wrap_sent != 1.0):
		_wrap_sent = 0.0 if _wrap_k < 0.001 else (1.0 if _wrap_k > 0.999 else _wrap_k)
		for m in _mats:
			(m as ShaderMaterial).set_shader_parameter(&"robe_wrap_k", _wrap_sent)
	_put4(F_WIND, wind.x, wind.y, wind.z, turb)
	var calm := 1.0 / (1.0 + wind.length() * WIND_GAIN / 8.0)      # the drive eases off in a wind (it held a gale's push)
	_put4(F_MISC, exp(-lerpf(DAMP, DAMP_WET, soak) * STEP), 1.0 / (1.0 + 0.9 * soak), calm, _t)


func _put4(o: int, a: float, b: float, c: float, d: float) -> void:
	var k := o * 4
	_fb[k] = a
	_fb[k + 1] = b
	_fb[k + 2] = c
	_fb[k + 3] = d


func _put_xf(o: int, x: Transform3D) -> void:
	_put4(o, x.basis.x.x, x.basis.x.y, x.basis.x.z, 0.0)
	_put4(o + 1, x.basis.y.x, x.basis.y.y, x.basis.y.z, 0.0)
	_put4(o + 2, x.basis.z.x, x.basis.z.y, x.basis.z.z, 0.0)
	_put4(o + 3, x.origin.x, x.origin.y, x.origin.z, 1.0)


## (the review) The particles as drawn this frame read back into model_x: the frame's dispatch and a texture read run on the
## render thread before this returns (a stall: never in play).
func sync() -> void:
	if not readback or not _rd_ready:
		return
	RenderingServer.call_on_render_thread(_rt_read)
	RenderingServer.force_sync()
	if _rb.size() < N * 16:
		return
	var f := _rb.to_float32_array()
	for i in N:
		model_x[i] = Vector3(f[i * 4], f[i * 4 + 1], f[i * 4 + 2])


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd_queued:
		RenderingServer.call_on_render_thread(_rt_free)
		RenderingServer.force_sync()             # (every queued call of this node's runs before it is gone)


# --- the render thread --------------------------------------------------------------------------------------------------

func _rt_init() -> void:
	var rd := RenderingServer.get_rendering_device()
	if rd == null:
		return
	_shader = rd.shader_create_from_spirv(_spirv, "robe_sim")
	if not _shader.is_valid():
		return
	_pipe = rd.compute_pipeline_create(_shader)
	var zero := PackedByteArray()
	zero.resize(N * 16 * 4)
	_b_state = rd.storage_buffer_create(zero.size(), zero)
	_b_part = rd.storage_buffer_create(_part_bytes.size(), _part_bytes)
	_b_cons = rd.storage_buffer_create(_cons_bytes.size(), _cons_bytes)
	_b_frame = rd.storage_buffer_create(F_SIZE * 16)
	var tf := RDTextureFormat.new()
	tf.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	tf.width = COLS
	tf.height = ROWS * 2
	tf.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT \
		| RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	_tex_rid = rd.texture_create(tf, RDTextureView.new(), [_img_bytes])
	# wrapped here, on the render thread, where it is immediate: set from the main thread it is deferred to this thread, and a
	# material bound meanwhile made its own placeholder (the skirt drew nothing and that texture leaked)
	_tex_rd.texture_rd_rid = _tex_rid
	var us: Array[RDUniform] = []
	for b in 4:
		var u := RDUniform.new()
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		u.binding = b
		u.add_id([_b_state, _b_part, _b_cons, _b_frame][b])
		us.append(u)
	var ui := RDUniform.new()
	ui.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	ui.binding = 4
	ui.add_id(_tex_rid)
	us.append(ui)
	_uset = rd.uniform_set_create(us, _shader, 0)
	if not _uset.is_valid():
		return
	_part_bytes = PackedByteArray()
	_cons_bytes = PackedByteArray()
	_rd_ready = true


func _rt_step(frame: PackedByteArray) -> void:
	var t0 := Time.get_ticks_usec()
	var rd := RenderingServer.get_rendering_device()
	if rd == null or not _uset.is_valid():
		return
	rd.buffer_update(_b_frame, 0, frame.size(), frame)
	var cl := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl, _pipe)
	rd.compute_list_bind_uniform_set(cl, _uset, 0)
	rd.compute_list_dispatch(cl, 1, 1, 1)
	rd.compute_list_end()
	rt_us = Time.get_ticks_usec() - t0


## The riding cut for this horse into the particles' buffer (its fourth block).
func _rt_ride(cut: PackedVector3Array) -> void:
	var rd := RenderingServer.get_rendering_device()
	if rd == null or not _b_part.is_valid() or cut.size() != N:
		return
	var b := PackedFloat32Array()
	b.resize(N * 4)
	for i in N:
		b[i * 4] = cut[i].x
		b[i * 4 + 1] = cut[i].y
		b[i * 4 + 2] = cut[i].z
		b[i * 4 + 3] = 1.0
	var bytes := b.to_byte_array()
	rd.buffer_update(_b_part, 3 * N * 16, bytes.size(), bytes)


func _rt_read() -> void:
	var rd := RenderingServer.get_rendering_device()
	if rd != null and _tex_rid.is_valid():
		_rb = rd.texture_get_data(_tex_rid, 0)


func _rt_free() -> void:
	var rd := RenderingServer.get_rendering_device()
	if rd == null:
		return
	if _tex_rd != null:
		_tex_rd.texture_rd_rid = RID()           # (unwrapped first, here: immediate on this thread)
	for r in [_uset, _tex_rid, _b_frame, _b_cons, _b_part, _b_state, _pipe, _shader]:
		if (r as RID).is_valid():
			rd.free_rid(r)
	_uset = RID()
	_rd_ready = false


# --- the shader's twin (the review) -------------------------------------------------------------------------------------

## The grid point (c, r) as a sum of particles (the shader's rules: rows past the grid and columns past an open row's edge
## extended along their last step, closed rows wrapped): {particle index: coefficient}.
func _gp_w(c: int, r: int) -> Dictionary:
	if r < 0:
		return RobeGrid._wsum(_gp_w(c, 0), 2.0, _gp_w(c, 1), -1.0)
	if r > ROWS - 1:
		var k := float(r - ROWS + 1)
		return RobeGrid._wsum(_gp_w(c, ROWS - 1), 1.0 + k, _gp_w(c, ROWS - 2), -k)
	if c < 0 or c > COLS - 1:
		if r < _closed_rows:
			c = posmod(c, COLS)
		elif c < 0:
			return {r * COLS: 1.0 + float(-c), r * COLS + 1: -float(-c)}
		else:
			var k2 := float(c - COLS + 1)
			return {r * COLS + COLS - 1: 1.0 + k2, r * COLS + COLS - 2: -k2}
	return {r * COLS + c: 1.0}


## One vertex's surface as fixed weights over the particles (its (u, row) never changes): [indices, point weights, d/du weights,
## d/drow weights, its offset in the cut surface's frame]. The review draws thousands of vertices a frame with it.
func embed_weights(m: Vector3, rest: Vector3) -> Array:
	var i := int(floor(m.x))
	var j := int(floor(m.y))
	var wu: Array = RobeGrid._cr(m.x - i)
	var wv: Array = RobeGrid._cr(m.y - j)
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
	var f0 := RobeGrid._frame(sd[1], sd[2])
	var k0 := RobeGrid._curv(sd, f0.z)
	return [idx, ws, f0.transposed() * (rest - (sd[0] as Vector3)), ws2, k0]


## A vertex as drawn from its embed_weights() record and the particles as last read back (blend applied by the caller).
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
	var f := RobeGrid._frame(sd[1], sd[2])
	var o: Vector3 = rec[2]
	o.z *= RobeGrid.flatten(o.z, rec[4], RobeGrid._curv(sd, f.z))
	return (sd[0] as Vector3) + f * o


## The grid's particles as last read back in the skeleton's space and their cut (the review's strips and numbers).
func grid_points(cur := true) -> PackedVector3Array:
	return model_x if cur else _rest


func cols() -> int:
	return COLS


func rows() -> int:
	return ROWS


func closed_rows() -> int:
	return _closed_rows


## The edges of the grid and their cut lengths (the review's stretch of the simulation itself).
func edges() -> Array:
	return [_ea, _eb, _el]


## The colliders as of the last frame (world): ends, radius and bone (the review).
func colliders() -> Array:
	return [_ca1, _cb1, _cap_r, _cap_bone]
