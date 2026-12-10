class_name DwarfRig
extends Node3D
## The tavern dwarves' rig: a 15-bone runtime skeleton (+ the eyelids' bone):
##   root, spine (pelvis), chest, head, jaw, arm/fore/hand x2, thigh/shin x2.
## It builds no body of its own: a dwarf is an authored model (art/models/aaa/folk_dwarf.gltf and folk_dwarf_b.gltf, built by
## tools/blender/aaa_folk.py: a broad MakeHuman body with short legs, a large head and hands, photographed skin, fitted
## clothes, hair and a grown beard), worn under this rig as the villagers wear theirs: core/life/village/folk_model.gd lays
## the rig's rest joints on the body's and carries every pose onto the body's own skeleton. The rig keeps its own rest pose
## (forearms forward for the tankard; a seated one's thighs forward, `dirs`). Its dress and colours are drawn by seed
## (`_look`). The tankard (right fist) and the keep's cloth (left) are built here and ride the body's hands.
## Front is -Z, the origin is on the floor; a seated dwarf sits on a 0.47 m seat (`SEAT`).
## Animate with `q()` / `arm_to()` / `apply()` (DwarfNpc, Bartender). The villagers' rig extends this one.

const GenCache := preload("res://core/world/realm/gen_cache.gd")
const DwarfMesh := preload("res://core/npc/dwarf_mesh.gd")
const DwarfLook := preload("res://core/npc/dwarf_look.gd")
const FolkModel := preload("res://core/life/village/folk_model.gd")   ## the authored bodies (9 Dec): this rig poses them
const MESH_SRC := "res://core/npc/dwarf_mesh.gd"        ## (the villagers' rig salts its cache key with these two)

const Face := preload("res://core/npc/npc_face.gd")
const FACE_SRC := "res://core/npc/npc_face.gd"
const WARM_THREADS := 3                ## measured: past three workers the generators slow each other as much as they gain

const BONES := ["root", "spine", "chest", "head", "jaw", "arm_r", "fore_r", "hand_r", "arm_l", "fore_l", "hand_l", "thigh_r", "shin_r", "thigh_l", "shin_l", "lid"]
const PARENT := [-1, 0, 1, 2, 3, 2, 5, 6, 2, 8, 9, 0, 11, 0, 13, 3]
enum { B_ROOT, B_SPINE, B_CHEST, B_HEAD, B_JAW, B_ARM_R, B_FORE_R, B_HAND_R, B_ARM_L, B_FORE_L, B_HAND_L, B_THIGH_R, B_SHIN_R, B_THIGH_L, B_SHIN_L, B_LID }

const SEAT := 0.47              ## seat top a seated dwarf rests on (bench and chair)
const H := 0.57                 ## pelvis height (seated and standing alike)

# palettes, authored in sRGB (dwarf.gdshader converts): deep enough to hold colour under the grade
## Tunics are madder, moss, ochre, woad, russet, teal, slate and rust: deep and only moderately
## saturated, so the grade's x1.42 saturation lands them at "dyed wool" rather than neon orange,
## while warm ones keep enough chroma (> 0.4) to stay out of the azure pull.
const TUNICS := [Color(0.56, 0.27, 0.14), Color(0.27, 0.42, 0.22), Color(0.62, 0.47, 0.2), Color(0.24, 0.32, 0.52), Color(0.5, 0.33, 0.19), Color(0.18, 0.4, 0.38), Color(0.4, 0.38, 0.42), Color(0.48, 0.22, 0.12)]
const TROUSERS := [Color(0.36, 0.25, 0.15), Color(0.34, 0.33, 0.34), Color(0.24, 0.28, 0.17), Color(0.2, 0.22, 0.32), Color(0.44, 0.33, 0.2)]
## greys and whites are warm (ivory, ash-brown): neutral greys fall into the grade's azure band
const BEARDS := [Color(0.6, 0.28, 0.1), Color(0.19, 0.13, 0.09), Color(0.54, 0.47, 0.4), Color(0.7, 0.64, 0.54), Color(0.44, 0.17, 0.06), Color(0.72, 0.54, 0.26), Color(0.32, 0.18, 0.08)]
const SKINS := [Color(0.84, 0.6, 0.43), Color(0.76, 0.55, 0.37), Color(0.64, 0.46, 0.3), Color(0.86, 0.68, 0.5), Color(0.52, 0.37, 0.23)]
# models pass: irises as eyes are (mostly browns, a muted grey-blue and a hazel); the saturated blue
# and green read as painted doll eyes under the moon's key
const EYES := [Color(0.2, 0.12, 0.06), Color(0.27, 0.17, 0.08), Color(0.24, 0.3, 0.36), Color(0.28, 0.25, 0.14), Color(0.16, 0.1, 0.05)]
const LEATHERS := [Color(0.5, 0.3, 0.15), Color(0.38, 0.23, 0.11), Color(0.6, 0.4, 0.2)]
const LINEN := Color(0.7, 0.6, 0.45)
const IRON := Color(0.45, 0.45, 0.48)
const IRON_WARM := Color(0.34, 0.27, 0.2)   ## a tankard's hoops: dark iron gone warm with use, shaded as a dull (not metal) surface: the metal one mirrored the tavern's night blue
const BRASS := Color(0.78, 0.58, 0.24)
const WOOD := Color(0.5, 0.32, 0.16)
const FOAM := Color(0.78, 0.72, 0.6)       ## a head of ale foam: cream, not white (white blew out to a lamp under the grade)

var skeleton: Skeleton3D
var mesh_instance: MeshInstance3D       ## empty under an authored body (its range is what npc_life.gd reads as the rig's)
var seated := true
var rests: Array[Vector3] = []          ## bone rest positions, model space
var mouth := Vector3.ZERO               ## lips at rest (model space)
var mug_rim := Vector3.ZERO             ## the tankard's rim nearest the face, at rest
var mug_base := Vector3.ZERO            ## bottom centre of the tankard, at rest
var has_mug := true
var hips := H                          ## compatibility (old callers)
var applied := 0                        ## counts apply() / pose() writes to the skeleton (npc_life.gd's blend reads it)
var cfg := {}                           ## what the body wears (folk_model.gd outfit() and palette() read it)
var k := 1.0                            ## body size factor (a villager child 0.68)
var hs := 1.0                           ## head size factor
var hc := Vector3.ZERO                  ## head centre at rest
var grip: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]      ## [r, l] grip point at rest
var fist: Array[Dictionary] = [{}, {}]  ## [r, l]: the body's fist fitted round a handle (folk_model.gd _fit_fist); {}: none
var body := &""                         ## the authored body worn (folk_model.gd body_of; &"" = none: a villager's own mesh)
var model: FolkModel                    ## ...its node, once built
var foot := Vector3.ZERO                ## ...its right ankle at rest
var fit := Vector2.ONE                  ## ...its size under the rig and its lift (m)
var toes := 0.0                         ## a seated one's feet point down by this (rad): his legs are short, the soles do not reach the floor
var walk := 0.0                         ## how far into a walk (0..1, set by whoever poses): the body's stride clip's weight
var dirs: Array[Vector3] = []           ## this rig's own rest directions, right side (upper arm, forearm, thigh, shin); empty: the villagers' standing rest
var _q: Array[Quaternion] = []
var _gq: Array[Quaternion] = []
var _gp: Array[Vector3] = []
var _rng := RandomNumberGenerator.new()
var _key := ""
var _o := {}                            ## build options


## opts: seated (bool), seed (int), apron (bool: the keep's linen), hat ("helm"/"hood"/"cap"/"bare"/"" = random),
## rag (bool: a cloth in the left hand, the keep), mug (bool, default true); `apron` is also drawn by seed
static func make(opts := {}) -> DwarfRig:
	var r := DwarfRig.new()
	r.name = "Rig"
	r._build(opts)
	return r


func _build(opts: Dictionary) -> void:
	_prep(opts)
	_assemble(ArrayMesh.new())
	if body == &"":
		push_error("DwarfRig: the dwarves' body is missing (art/models/aaa/folk_dwarf.gltf, tools/blender/aaa_folk.py --body dwarf)")
		return
	model = FolkModel.new()
	model.build(self, body)
	for mi in model.shown:                  # indoors, under a dozen lamps: no shadow cast (the Keg's people never did)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for t in model.find_children("Tool", "MeshInstance3D", true, false):
		(t as MeshInstance3D).material_override = DwarfLook.material()      # (the served tankards' look: bartender.gd make_mug)


## Take the options in (the look, the layout); returns the mesh cache key (a villager's: this rig has no mesh).
func _prep(opts: Dictionary) -> String:
	_o = opts
	seated = bool(opts.get("seated", true))
	has_mug = bool(opts.get("mug", true))
	_rng.seed = int(opts.get("seed", 1))
	cfg = _look()
	_rest_layout()
	return _key


## What this dwarf wears and his colours, drawn by seed (the colours first and in the old code-built body's order, so each
## keeps the tunic, beard and skin he had). The helm, the cap and the apron are made pieces (aaa_folk.py MADE); a helmed one wears the mail.
func _look() -> Dictionary:
	var tunic: Color = _pick(TUNICS)
	var trouser: Color = _pick(TROUSERS)
	var beard: Color = _pick(BEARDS)
	var skin: Color = _pick(SKINS)
	_pick(EYES)
	var leather: Color = _pick(LEATHERS)
	var hat := String(_o.get("hat", ""))
	if hat == "":
		hat = String(_pick(["helm", "hood", "cap", "bare", "bare"]))
	var keep := bool(_o.get("apron", false))
	var beard_cut := String(_pick(["long", "big", "big", "fork", "fork"]))
	var out := {"seed": int(_o.get("seed", 1)), "age": "dwarf", "hat": hat, "tash": true,
		"garment": "coat" if keep or _rng.randf() < 0.45 else "shirt",
		"beard": "long" if hat == "hood" else beard_cut,          # (a broad one stood out through a cowl's sides)
		"hair": String(_pick(["bald", "fringe", "short", "short", "fringe"])),      # (no tail: a bare dwarf's long red one read as a woman's from behind)
		"cloth": tunic, "cloth2": trouser, "hair_c": beard, "skin": skin, "leather": leather,
		"r": "mug" if has_mug else "", "l": "rag" if bool(_o.get("rag", false)) else ""}
	var a := _rng.randf()                   # (drawn last: every colour and cut above stays as it was)
	var apron := "linen" if keep else ("" if a > 0.3 else ("leather" if a < 0.15 else "linen"))      # the keep's linen; a third of the rest wear one
	if apron != "" and hat != "helm":       # (a helmed one wears the mail)
		out.apron = apron
		out.garment = "coat"
	return out


## Start making the meshes of the rigs that still build their own (a villager whose body has no model: village.gd warm_start)
## on worker threads, from a list of their option dictionaries, so the cache misses of a first night are built beside the rest
## of the load and not one after another. Cache hits are only loaded here; warm_finish() collects the rest. `maker` returns a
## fresh instance of the rig class, `script_path` is its generator. Returns the handle warm_finish() takes.
static func warm_begin(list: Array, maker: Callable, script_path: String, threads := WARM_THREADS) -> Dictionary:
	var seen := {}
	var miss: Array = []                 # [rig, cache key] still to generate
	for o: Dictionary in list:
		if seen.has(str(o)):
			continue
		seen[str(o)] = true
		var r: DwarfRig = maker.call()
		var key := r._prep(o)
		if GenCache.prime_mesh(key, script_path):
			r.free()
		else:
			miss.append([r, key])
	var h := {"miss": miss, "made": [], "script": script_path, "group": -1}
	(h.made as Array).resize(miss.size())
	if not miss.is_empty():
		var made: Array = h.made
		h.group = WorkerThreadPool.add_group_task(func(i: int) -> void:
			if _abandon:
				return                       # the night is being torn down: this rig is skipped (and freed unused)
			var rig: Variant = miss[i][0]
			made[i] = rig._generate(), miss.size(), threads, false, "rig meshes")
	return h


## Wait (by frames: the renderer is served from the main thread) for a warm_begin() batch, then
## save its meshes to the cache and hold them for the rigs' build. Safe to call twice.
static func warm_finish(h: Dictionary, tree: SceneTree) -> void:
	var group := int(h.get("group", -1))
	if group < 0 or bool(h.get("finishing", false)):
		return
	h.finishing = true                      # (one finisher; the group id stays until it has been waited for, so
	                                        # warm_abandon_all still waits for and frees a batch abandoned meanwhile: perf audit PERF-13)
	while not WorkerThreadPool.is_group_task_completed(group):
		await tree.process_frame
		if int(h.get("group", -1)) != group:
			return                          # warm_abandon_all waited for it and freed its rigs meanwhile
	h.group = -1
	WorkerThreadPool.wait_for_group_task_completion(group)
	var miss: Array = h.miss
	for i in miss.size():
		var mesh := ((h.made as Array)[i] as ImporterMesh).get_mesh()
		GenCache.save_mesh(miss[i][1], h.script, mesh)
		GenCache.prime(miss[i][1], mesh)
		(miss[i][0] as DwarfRig).free()


## Batches started early (the Realm's), by name, until their stage collects them.
static var warm_batches := {}
static var _abandon := false             ## set by warm_abandon_all() while it waits: rigs not yet begun are skipped


## The night is torn down mid-build: let every batch's workers finish, then free its rigs.
static func warm_abandon_all() -> void:
	_abandon = true
	for h: Dictionary in warm_batches.values():
		var group := int(h.get("group", -1))
		if group >= 0:
			h.group = -1
			WorkerThreadPool.wait_for_group_task_completion(group)
			for m: Array in h.miss:
				(m[0] as DwarfRig).free()
	warm_batches.clear()
	_abandon = false


func _rest_layout() -> void:
	rests.clear()
	var arm := func(s: float) -> Array:
		return [Vector3(s * 0.25, H + 0.5, 0.02), Vector3(s * 0.31, H + 0.25, 0.05), Vector3(s * 0.28, H + 0.17, -0.19)]
	var leg := func(s: float) -> Array:
		if seated:
			return [Vector3(s * 0.12, H - 0.035, 0.0), Vector3(s * 0.13, 0.38, -0.27)]      # (thigh 30 degrees below the level)
		return [Vector3(s * 0.12, H - 0.035, 0.0), Vector3(s * 0.13, 0.31, -0.02)]
	var ar: Array = arm.call(1.0)
	var al: Array = arm.call(-1.0)
	var lr: Array = leg.call(1.0)
	var ll: Array = leg.call(-1.0)
	rests = [Vector3.ZERO, Vector3(0, H, 0), Vector3(0, H + 0.3, 0.01), Vector3(0, H + 0.64, -0.01), Vector3(0, H + 0.73, -0.05),
		ar[0], ar[1], ar[2], al[0], al[1], al[2], lr[0], lr[1], ll[0], ll[1], Vector3.ZERO]
	# the body is laid under this rest: the fist level (the tankard stands in it), a seated one's thighs forward, the shins down
	var an := Vector3(0.13, -0.03, -0.28) if seated else Vector3(0.13, 0.095, 0.0)
	var fa := Vector3(0, 0.065 if seated else 0.0, 0)          # a seated one's forearms rise to the board: the fists rest on it, not in it
	dirs = [(ar[1] as Vector3) - (ar[0] as Vector3), ((ar[2] as Vector3) - (ar[1] as Vector3)) * Vector3(1, 0, 1) + fa, (lr[1] as Vector3) - (lr[0] as Vector3), an - (lr[1] as Vector3)]
	toes = 0.38 if seated else 0.0
	body = FolkModel.body_of(cfg)
	if body != &"":
		FolkModel.layout(self, body)
	_mug_center()
	_q.clear()
	_gq.clear()
	_gp.clear()
	for i in BONES.size():
		_q.append(Quaternion.IDENTITY)
		_gq.append(Quaternion.IDENTITY)
		_gp.append(rests[i])


func ankle(s: float) -> Vector3:
	return Vector3(s * foot.x, foot.y, foot.z)


func head_top() -> float:
	return hc.y + 0.112


## art pass: people of a cold valley are not saturated clay. Pull the palette's skin toward its own
## grey (saturation x0.72), shift its value by the person (seeded, +-11%) and give it a faint cool
## undertone in the shade side; the baked skin maps add the pores and mottling on top.
func _realistic_skin(c: Color) -> Color:
	var r := RandomNumberGenerator.new()
	r.seed = int(_o.get("seed", 1)) * 104729 + 7
	var g := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
	var out := Color(g, g, g).lerp(c, 0.72)
	var v := r.randf_range(0.89, 1.11)
	out = Color(out.r * v, out.g * v * r.randf_range(0.98, 1.02), out.b * v * r.randf_range(0.98, 1.05))
	if String(_o.get("age", "adult")) == "old":
		out = out.lerp(Color(g, g, g), 0.15)
	return Color(clampf(out.r, 0.0, 1.0), clampf(out.g, 0.0, 1.0), clampf(out.b, 0.0, 1.0))


func _pick(a: Array) -> Variant:
	return a[_rng.randi_range(0, a.size() - 1)]


## What a hand carries, built at rest for folk_model.gd to hang on the body's hand: the tankard in the right fist (staves,
## iron hoops, a handle into the fist, a foam head with a drip), the keep's cloth in the left.
func _tool(mb: Variant, _side: int, kind: String, _skin: Color) -> void:
	if kind == "mug":
		_tankard(mb, _mug_center(), _mug_side(), fist[0])
	elif kind == "rag":
		_rag(mb)


func _mug_side() -> Vector3:
	var fo := (rests[B_HAND_R] - rests[B_FORE_R]).normalized()
	return Vector3(fo.x, 0.0, fo.z).normalized().cross(Vector3.UP).normalized()


## The body's fist closed round a handle (folk_model.gd _fit_fist, before the tools are built): the grip is its hollow, and the
## tankard and the keep's cloth are built round it.
func set_fist(side: int, f: Dictionary) -> void:
	fist[side] = f
	if f.is_empty():
		return
	grip[side] = ((f.top as Vector3) + (f.bot as Vector3)) * 0.5
	if side == 0:
		_mug_center()


## The tankard stands on the palm's side of the right fist (rest pose), its handle's bar through the fist's hollow and its wall
## as near the fingers as clears them; also sets mug_base / mug_rim, which the animation reads.
func _mug_center() -> Vector3:
	var f: Dictionary = fist[0]
	if f.is_empty():
		var mc0: Vector3 = grip[0] - _mug_side() * 0.085 + Vector3.DOWN * 0.005
		_mug_ends(mc0, 0.07)
		return mc0
	if not f.has("mc"):
		place_mug(f)
	_mug_ends(f.mc, float(f.hh))
	return f.mc


## Where the tankard stands by a fitted fist `f` (sets f.mc, f.hh): tall enough for the arms over and under the fist, its wall
## as near the fingers as clears them along the palm's side.
static func place_mug(f: Dictionary) -> void:
	f.hh = maxf(0.07, ((f.top as Vector3).y - (f.bot as Vector3).y) * 0.5 + 0.016)
	var at: Vector3 = ((f.top as Vector3) + (f.bot as Vector3)) * 0.5
	var d := 0.03
	while d < 0.14 and not mug_clear(at + (f.n as Vector3) * d, float(f.hh), f.pts):
		d += 0.0005
	f.mc = at + (f.n as Vector3) * d


func _mug_ends(mc: Vector3, hh: float) -> void:
	mug_base = mc + Vector3.DOWN * hh
	mug_rim = mc + Vector3(0, hh + 0.005, 0.05)


## No skin inside the tankard (staves 0.051, the hoops 0.055) with a millimetre to spare, from its foot to its foam.
static func mug_clear(mc: Vector3, hh: float, pts: PackedVector3Array) -> bool:
	for p in pts:
		var y := p.y - mc.y
		if y < -hh - 0.001 or y > hh + 0.03:
			continue
		var wall := 0.0515
		for hy: float in [-(hh - 0.016), 0.0, hh - 0.016]:
			if absf(y - hy) < 0.0075:
				wall = 0.055
		if Vector2(p.x - mc.x, p.z - mc.z).length() < wall + 0.001:
			return false
	return true


## The handle's centre-line: level arms out of the wall into the bar, the bar down through the fist's hollow (`f`, rig rest
## space) or, a served tankard's, upright at `side` (corners filleted, sampled smooth: no facets).
static func handle_line(mc: Vector3, side: Vector3, f: Dictionary) -> PackedVector3Array:
	var bar := PackedVector3Array()
	var u := Vector3.UP
	if f.is_empty():
		var hs := mc + side * 0.092
		bar = PackedVector3Array([hs + Vector3.UP * 0.05, hs, hs + Vector3.DOWN * 0.05])
	else:
		bar.append(f.top)
		bar.append_array(f.c)
		bar.append(f.bot)
		u = f.u
	var r := float(f.get("r", 0.011))
	var t: Vector3 = bar[0]
	var b: Vector3 = bar[bar.size() - 1]
	var ctl := PackedVector3Array()
	for end: Vector3 in [t, b]:
		var out := Vector3(end.x - mc.x, 0.0, end.z - mc.z).normalized()
		var wall := Vector3(mc.x, end.y, mc.z) + out * 0.046
		var up := u if end == t else -u
		var leg := (wall - end).normalized()
		var arc := PackedVector3Array([wall, end + leg * 1.2 * r, end + (leg + up) * 0.35 * r, end - up * 1.2 * r])
		if end == t:
			ctl.append_array(arc)
			for i in range(1, bar.size() - 1):
				ctl.append(bar[i])
		else:
			arc.reverse()
			ctl.append_array(arc)
	var line := PackedVector3Array()
	for i in ctl.size() - 1:
		var p0 := ctl[maxi(i - 1, 0)]
		var p3 := ctl[mini(i + 2, ctl.size() - 1)]
		for k in 6:
			line.append(Vector3(ctl[i]).cubic_interpolate(ctl[i + 1], p0, p3, float(k) / 6.0))
	line.append(ctl[ctl.size() - 1])
	if f.has("hh"):                                  # (the lower arm never hangs under the tankard's foot)
		for i in line.size():
			var q := line[i]
			q.y = maxf(q.y, mc.y - float(f.hh) + 0.012 + r)
			line[i] = q
	return line


## A coopered tankard round `mc`: fourteen staves (each its own tint and grain, bowed, dark at the joins) on a flat foot,
## three iron hoops lying 4 mm proud, a foam head over the rim, and the round handle (handle_line: through a fist `f`).
static func _tankard(mb: Variant, mc: Vector3, side: Vector3, f := {}) -> void:
	var hh := float(f.get("hh", 0.07))
	var base := mc + Vector3.DOWN * hh
	var h2 := hh * 2.0
	var wall := PackedVector2Array([Vector2(0.044, 0.0), Vector2(0.0465, 0.0015), Vector2(0.0475, 0.006), Vector2(0.0495, hh * 0.5),
		Vector2(0.051, hh), Vector2(0.0505, hh * 1.5), Vector2(0.0495, h2), Vector2(0.0465, h2), Vector2(0.0465, h2 - 0.012)])
	for i in 14:
		var a0 := TAU * float(i) / 14.0
		var tone := 0.92 + 0.16 * fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0)
		var c := Color(WOOD.r * tone, WOOD.g * tone, WOOD.b * tone)
		_lathe(mb, base, wall, a0, a0 + TAU / 14.0, 3, c, DwarfMesh.MAT_WOOD, {"bow": 0.03, "edge": 0.6, "grain": 0.2, "off": Vector2(float(i) * 0.37, float(i) * 0.21), "smooth": true})
	# the foot: a flat board under the staves (it stands)
	_lathe(mb, base, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.044, 0.0)]), 0.0, TAU, 28, WOOD.darkened(0.25), DwarfMesh.MAT_WOOD, {"plan": true})
	# the hoops: flat iron straps, warm (they take the hearth, not the sky), smooth faces with a slightly raised lip at each edge
	for hy: float in [0.016, hh, h2 - 0.016]:
		var rw := 0.0475 + (0.051 - 0.0475) * clampf(hy / hh, 0.0, 1.0) if hy <= hh else 0.051 - 0.0015 * (hy - hh) / hh
		_lathe(mb, base, PackedVector2Array([Vector2(rw - 0.0005, hy - 0.005), Vector2(rw + 0.003, hy - 0.005), Vector2(rw + 0.0038, hy - 0.0042),
			Vector2(rw + 0.003, hy - 0.0033), Vector2(rw + 0.003, hy + 0.0033), Vector2(rw + 0.0038, hy + 0.0042), Vector2(rw + 0.003, hy + 0.005),
			Vector2(rw - 0.0005, hy + 0.005)]), 0.0, TAU, 40, IRON_WARM, DwarfMesh.MAT_LEATHER, {"smooth": true})
	# the head: the ale's face inside the rim and the foam domed over it (seen from above: no pole of specks)
	_lathe(mb, base, PackedVector2Array([Vector2(0.0, h2 - 0.009), Vector2(0.0466, h2 - 0.009)]), 0.0, TAU, 28, Color(0.55, 0.32, 0.08), DwarfMesh.MAT_FOAM, {"plan": true, "flip": true, "smooth": true})
	# a thin wet line of ale where the foam meets the staves, then the foam: soft and creamy, a gentle dome, its lip uneven
	_lathe(mb, base, PackedVector2Array([Vector2(0.0466, h2 - 0.003), Vector2(0.0472, h2 - 0.0005), Vector2(0.0478, h2 + 0.001)]), 0.0, TAU, 36,
		Color(0.42, 0.24, 0.07), DwarfMesh.MAT_EYE)
	_lathe(mb, base, PackedVector2Array([Vector2(0.0478, h2 + 0.0005), Vector2(0.0488, h2 + 0.004), Vector2(0.045, h2 + 0.009), Vector2(0.034, h2 + 0.0135),
		Vector2(0.018, h2 + 0.019), Vector2(0.0, h2 + 0.021)]), 0.0, TAU, 36, FOAM, DwarfMesh.MAT_FOAM, {"plan": true, "lumps": 0.45, "smooth": true})
	# the handle, round in section so the fist closes on it
	var line := handle_line(mc, side, f)
	var radii := PackedFloat32Array()
	radii.resize(line.size())
	radii.fill(float(f.get("r", 0.011)))
	mb.smooth = 1.0                                  # (the wood map wound round the tube read as twisted rope: plain turned wood)
	mb.tube(line, radii, 14, WOOD.darkened(0.15), DwarfMesh.MAT_WOOD, {"lumps": 0.0, "caps": false})
	mb.smooth = 0.0


## A turned shape: the profile (radius, height above `base`) swept round the upright from a0 to a1 in `segs` steps, its
## normals out of the profile's right side. o: bow (the middle of the sweep stands out by this share: a stave's belly),
## edge (its ends darken by this share: the joins), grain (u's scale round: < 1 draws the wood's grain out along the stave),
## off (uv offset), plan (uv = the shape seen from above, m), flip (a face seen from above), lumps (plan only: a foam's bubbling), smooth (no detail
## normal or texture: dwarf.gdshader's smooth parts)
static func _lathe(mb: Variant, base: Vector3, prof: PackedVector2Array, a0: float, a1: float, segs: int, col: Color, mat: int, o := {}) -> void:
	var bow := float(o.get("bow", 0.0))
	var edge := float(o.get("edge", 0.0))
	var grain := float(o.get("grain", 1.0))
	var off: Vector2 = o.get("off", Vector2.ZERO)
	var plan := bool(o.get("plan", false))
	var lumps := float(o.get("lumps", 0.0))
	mb.smooth = 1.0 if bool(o.get("smooth", false)) else 0.0
	var start: int = mb.vertex_count()
	var rows := prof.size()
	for s in segs + 1:
		var k := float(s) / float(segs)
		var a := lerpf(a0, a1, k)
		var d := Vector3(cos(a), 0.0, sin(a))
		var belly := 1.0 + bow * 0.06 * sin(PI * k)
		var c := col.darkened(edge * (1.0 - sin(PI * k))) if edge > 0.0 else col
		var along := 0.0
		for i in rows:
			if i > 0:
				along += prof[i].distance_to(prof[i - 1])
			var t := prof[mini(i + 1, rows - 1)] - prof[maxi(i - 1, 0)]
			var n2 := Vector2(t.y, -t.x).normalized()
			if bool(o.get("flip", false)):
				n2 = -n2
			var lift := lumps * 0.004 * sin(a * 7.0 + prof[i].x * 300.0) * sin(a * 3.0 - prof[i].x * 170.0) if prof[i].x > 0.001 else 0.0
			var p := base + d * prof[i].x * belly + Vector3.UP * (prof[i].y + lift)
			var uv := Vector2(p.x - base.x, p.z - base.z) if plan else Vector2((a - a0) * prof[i].x * grain, along) + off
			if mat == DwarfMesh.MAT_WOOD and not plan:
				uv = Vector2(along, (a - a0) * prof[i].x * grain * 5.0) + off      # (the wood map's grain runs along u: up the stave)
			mb.vert_w(p, (d * n2.x + Vector3.UP * n2.y).normalized(), uv, c, mat, 1.0, 0, 0, 0.0)
	for s in segs:
		for i in rows - 1:
			var v := start + s * rows + i
			mb.tri(v, v + rows, v + 1)
			mb.tri(v + 1, v + rows, v + rows + 1)
	mb.smooth = 0.0


## The wadded cloth's centre-line through a fitted fist `f`: a puff over the index, down the hollow, out under the little finger.
static func wad_line(f: Dictionary) -> PackedVector3Array:
	var line := PackedVector3Array([(f.top as Vector3) + (f.u as Vector3) * 0.014, f.top])
	line.append_array(f.c)
	line.append(f.bot)
	return line


## The keep's bar cloth: a linen sheet gathered through the left fist (its hollow, folk_model.gd _fit_fist), rolled where the
## fingers close on it, a loose end standing over the index, the rest falling from under the little finger and opening into
## soft folds. Two-sided and cloth-thin (1.5 mm), the linen at the apron's weave.
func _rag(mb: Variant) -> void:
	var f: Dictionary = fist[1]
	if f.is_empty():
		return
	mb.bind(B_HAND_L)
	var u: Vector3 = f.u
	var n: Vector3 = f.n
	var r := float(f.r)
	var mid := ((f.top as Vector3) + (f.bot as Vector3)) * 0.5
	var top := mid + u * minf(((f.top as Vector3) - mid).length(), 0.04)       # (a slanted fist's bar ends run long: the cloth
	var bot := mid - u * minf(((f.bot as Vector3) - mid).length(), 0.04)       # shows only a short end over the index)
	var across := u.cross(n).normalized()
	var wr := (r + 0.004) * TAU * 0.85                      # rolled a little thicker than the bar the fingers shut on: it fills the fist
	# the spine (with how open the cloth is there: 0 rolled, 1 hanging free) and its width; over the index the roll is gathered
	# shut to a tuft (an open end read from above as an empty ring in the fist)
	var key := [[top + u * 0.016 + n * 0.004, 0.0, wr * 0.08], [top + u * 0.009 + n * 0.002, 0.0, wr * 0.55], [top, 0.0, wr], [mid, 0.0, wr], [bot - u * 0.004, 0.0, wr],
		[bot + Vector3.DOWN * 0.03 + n * 0.006, 0.45, 0.09], [bot + Vector3.DOWN * 0.08 + n * 0.014 + across * 0.006, 0.8, 0.13],
		[bot + Vector3.DOWN * 0.14 + n * 0.012 + across * 0.012, 1.0, 0.15], [bot + Vector3.DOWN * 0.19 + n * 0.006 + across * 0.014, 1.0, 0.16]]
	var rows := (key.size() - 1) * 4
	var cols := 14
	var grid: Array[Vector3] = []
	for ri in rows + 1:
		var t := float(ri) / 4.0
		var i := mini(int(t), key.size() - 2)
		var k := t - float(i)
		var p0: Vector3 = key[maxi(i - 1, 0)][0]
		var p3: Vector3 = key[mini(i + 2, key.size() - 1)][0]
		var sp: Vector3 = (key[i][0] as Vector3).cubic_interpolate(key[i + 1][0], p0, p3, k)
		var g := lerpf(float(key[i][1]), float(key[i + 1][1]), k)
		var w := lerpf(float(key[i][2]), float(key[i + 1][2]), k)
		var span := lerpf(TAU * 0.85, PI * 0.45, g)          # rolled near round in the fist, a shallow curve hanging
		var rad := w / span
		for ci in cols + 1:
			var th := (float(ci) / float(cols) - 0.5) * span
			var fold := 1.0 + 0.09 * g * sin(th * 9.0 + t * 1.7)
			var d := n * cos(th) + across * sin(th)
			grid.append(sp + (d * rad * fold - n * rad * g) * (0.95 if g < 0.01 else 1.0))
	mb.sheet(grid, cols, rows, LINEN.darkened(0.12), DwarfMesh.MAT_LINEN, 0.0015, n)


# =====================================================================================================
# skeleton, skin, mesh instance
# =====================================================================================================

func _assemble(mesh: ArrayMesh) -> void:
	skeleton = Skeleton3D.new()
	skeleton.name = "Skeleton"
	add_child(skeleton)
	for i in BONES.size():
		skeleton.add_bone(BONES[i])
		if PARENT[i] >= 0:
			skeleton.set_bone_parent(i, PARENT[i])
	for i in BONES.size():
		var parent_at: Vector3 = rests[PARENT[i]] if PARENT[i] >= 0 else Vector3.ZERO
		skeleton.set_bone_rest(i, Transform3D(Basis.IDENTITY, rests[i] - parent_at))
	skeleton.reset_bone_poses()
	var skin := Skin.new()
	for i in BONES.size():
		skin.add_named_bind(BONES[i], skeleton.get_bone_global_rest(i).affine_inverse())
	mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	mesh_instance.mesh = mesh
	mesh_instance.skin = skin
	skeleton.add_child(mesh_instance)
	mesh_instance.skeleton = NodePath("..")
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_instance.visibility_range_end = 40.0
	mesh_instance.visibility_range_end_margin = 6.0
	mesh_instance.extra_cull_margin = 0.6       # the arms reach out of the rest bounds


# =====================================================================================================
# posing: local rotations, forward kinematics, two-bone arm IK
# =====================================================================================================

func bone(n: String) -> int:
	return BONES.find(n)


## Set a bone's rotation relative to its rest (identity = rest pose). Call apply() when done.
func q(b: int, rot: Quaternion) -> void:
	_q[b] = rot


func get_q(b: int) -> Quaternion:
	return _q[b]


## Compatibility: pose by name and push at once.
func pose(n: String, rot: Quaternion) -> void:
	var i := bone(n)
	if i >= 0:
		_q[i] = rot
		skeleton.set_bone_pose_rotation(i, rot)
		applied += 1


func reset() -> void:
	for i in _q.size():
		_q[i] = Quaternion.IDENTITY


## Model-space rotation / position of bone b under the current local rotations.
func fk(b: int) -> void:
	var p: int = PARENT[b]
	if p < 0:
		_gq[b] = _q[b]
		_gp[b] = rests[b]
		return
	_gq[b] = _gq[p] * _q[b]
	_gp[b] = _gp[p] + _gq[p] * (rests[b] - rests[p])


func fk_all() -> void:
	for i in BONES.size():
		fk(i)


func gpos(b: int) -> Vector3:
	return _gp[b]


func grot(b: int) -> Quaternion:
	return _gq[b]


## A rest-pose point carried by bone b into its current place (needs fk up to b).
func carry(b: int, rest_point: Vector3) -> Vector3:
	return _gp[b] + _gq[b] * (rest_point - rests[b])


## Lips under the current head and jaw pose (call fk_all first).
func lips() -> Vector3:
	return carry(B_HEAD, mouth)


## Two-bone IK: put the wrist of `side` ("r"/"l") on `target` (model space) with the elbow toward
## `pole`, and turn the hand to `hand_q` (model space; null = keep the forearm's line). Uses the
## current chest pose: set spine/chest first. Writes arm/fore/hand local rotations.
func arm_to(side: String, target: Vector3, pole := Vector3.ZERO, hand_q: Variant = null) -> void:
	var ba := B_ARM_R if side == "r" else B_ARM_L
	var s := 1.0 if side == "r" else -1.0
	fk(B_ROOT)
	fk(B_SPINE)
	fk(B_CHEST)
	fk(ba)
	var sp := _gp[ba]
	var u0: Vector3 = rests[ba + 1] - rests[ba]
	var f0: Vector3 = rests[ba + 2] - rests[ba + 1]
	var l1 := u0.length()
	var l2 := f0.length()
	var to := target - sp
	var d := clampf(to.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.002)
	var dir := to.normalized() if to.length() > 1e-5 else Vector3.DOWN
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	if pole == Vector3.ZERO:
		pole = Vector3(s * 0.7, -0.5, 0.5)
	var pp := (pole - dir * pole.dot(dir))
	if pp.length() < 1e-4:
		pp = Vector3(s, 0, 0).slide(dir)
	pp = pp.normalized()
	var e := sp + dir * a + pp * h
	var t := sp + dir * d
	var u1 := (e - sp).normalized()
	var f1 := (t - e).normalized()
	var n0 := u0.normalized().cross(f0.normalized()).normalized()
	var n1 := u1.cross(f1).normalized()
	var b0 := Basis(u0.normalized(), n0, u0.normalized().cross(n0)).orthonormalized()
	var b1 := Basis(u1, n1, u1.cross(n1)).orthonormalized()
	var r1 := Quaternion(b1 * b0.inverse()).normalized()
	var fr := r1 * f0.normalized()
	var r2 := (_quat_arc(fr, f1) * r1).normalized()
	_q[ba] = (_gq[B_CHEST].inverse() * r1).normalized()
	_q[ba + 1] = (r1.inverse() * r2).normalized()
	_q[ba + 2] = (r2.inverse() * (hand_q as Quaternion)).normalized() if hand_q != null else Quaternion.IDENTITY
	fk(ba)
	fk(ba + 1)
	fk(ba + 2)


static func _quat_arc(a: Vector3, b: Vector3) -> Quaternion:
	var c := a.cross(b)
	var dt := a.dot(b)
	if c.length() < 1e-6:
		return Quaternion.IDENTITY if dt > 0.0 else Quaternion(Vector3.UP, PI)
	return Quaternion(c.normalized(), atan2(c.length(), dt))


## The wrist target that puts a point of the hand (rest position `rest_point`, e.g. the mug rim)
## on `goal` with the hand turned to `hand_q` (model space).
func wrist_for(side: String, rest_point: Vector3, goal: Vector3, hand_q: Quaternion) -> Vector3:
	var bh := B_HAND_R if side == "r" else B_HAND_L
	return goal - hand_q * (rest_point - rests[bh])


func rest_of(n: String) -> Vector3:
	return rests[bone(n)]


func apply() -> void:
	for i in BONES.size():
		skeleton.set_bone_pose_rotation(i, _q[i])
	applied += 1


## The shared dwarf material (served tankards on the counter use it too).
static func _cloth() -> Material:
	return DwarfLook.material()
