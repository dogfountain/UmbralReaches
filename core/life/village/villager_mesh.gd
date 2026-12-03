extends "res://core/npc/dwarf_mesh.gd"
## Mesh builder for Hearthward's villagers (village system; no class_name). DwarfMesh with one
## addition: long garments (coats, dresses, robes) can be skinned in "skirt" mode, where each vertex
## is shared between the pelvis and the thigh on its own side, more toward the thigh the lower and
## further out from the centre seam it is. The hem then follows the stride instead of the legs
## walking through the cloth, and the front/back seams stay on the pelvis so they never split.
## Load by path: const VMesh := preload("res://core/life/village/villager_mesh.gd")

const B_SPINE := 1
const B_THIGH_R := 11
const B_THIGH_L := 13

var _skirt := false
var _sk_top := 0.0
var _sk_bot := 0.0
var _sk_w := 0.7
var _sk_span := 0.12


func _init(seed_value := 0) -> void:
	super(seed_value)


## Skirt skinning from y `top` (all pelvis) down to `bot` (thigh share `w` at the sides).
func bind_skirt(top: float, bot: float, w := 0.7, span := 0.12) -> void:
	_skirt = true
	_sk_top = top
	_sk_bot = bot
	_sk_w = w
	_sk_span = span


func bind(bone: int) -> void:
	_skirt = false
	super(bone)


func bind_blend(a: int, b: int, p0: Vector3, p1: Vector3) -> void:
	_skirt = false
	super(a, b, p0, p1)


func _vert(p: Vector3, n: Vector3, uv: Vector2, col: Color, mat: int, ao := 1.0) -> int:
	if not _skirt:
		return super(p, n, uv, col, mat, ao)
	_v.append(p)
	_n.append(n)
	_uv.append(uv)
	_uv2.append(Vector2(float(mat), 0.0))
	_col.append(Color(col.r, col.g, col.b, ao))
	var down := clampf((_sk_top - p.y) / maxf(_sk_top - _sk_bot, 0.01), 0.0, 1.0)
	down = down * down * (3.0 - 2.0 * down)
	var side := clampf(absf(p.x) / _sk_span, 0.0, 1.0)
	var w := _sk_w * down * side
	var thigh := B_THIGH_R if p.x >= 0.0 else B_THIGH_L
	_bones.append_array(PackedInt32Array([B_SPINE, thigh, 0, 0]))
	_w.append_array(PackedFloat32Array([1.0 - w, w, 0.0, 0.0]))
	return _v.size() - 1


## A swept limb with muscle (1 Dec, the sculpted-bodies pass: the arms and legs were straight tubes, jointed dolls in the
## close two-shot). tube() with `bulges`, each [t_centre, t_width, dir, amp, sharp]: along the limb (0..1 of its length) a
## gaussian swell of `amp` x radius toward world `dir` (pow(max(0, d . dir), sharp)); dir ZERO swells all round (amp < 0: a
## crease or a sleeve's pinch). Normals come from the finished surface, so a deltoid or a calf shades as a form, not as a
## tube's radial. opts as tube(): lumps, squash, folds, ripple, ao, ref, caps.
func limb(pts: PackedVector3Array, radii: PackedFloat32Array, sides: int, col: Color, mat: int, bulges: Array, opts := {}) -> void:
	var n := pts.size()
	if n < 2 or radii.size() != n:
		push_error("VMesh.limb: need >= 2 points and one radius per point")
		return
	var lumps: float = opts.get("lumps", 0.03)
	var squash: Vector2 = opts.get("squash", Vector2.ONE)
	var folds: Vector2 = opts.get("folds", Vector2.ZERO)
	var ripple: Vector2 = opts.get("ripple", Vector2.ZERO)
	var ao: float = opts.get("ao", 1.0)
	var refv: Vector3 = opts.get("ref", Vector3.ZERO)
	var tans: Array[Vector3] = []
	for i in n:
		tans.append((pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized())
	if refv == Vector3.ZERO:
		refv = Vector3.BACK if absf(tans[0].dot(Vector3.BACK)) < 0.9 else Vector3.RIGHT
	var nrm := tans[0].cross(refv).normalized()
	var total := 0.0
	for i in range(1, n):
		total += pts[i].distance_to(pts[i - 1])
	var mean_r := 0.0
	for r in radii:
		mean_r += r
	mean_r /= float(n)
	var circ := TAU * maxf(mean_r, 0.004)
	var G := PackedVector3Array()
	var D := PackedVector3Array()
	var A := PackedFloat32Array()
	var along := 0.0
	for i in n:
		if i > 0:
			var axis := tans[i - 1].cross(tans[i])
			if axis.length_squared() > 1e-10:
				nrm = nrm.rotated(axis.normalized(), tans[i - 1].angle_to(tans[i]))
			along += pts[i].distance_to(pts[i - 1])
		var t := along / maxf(total, 1e-4)
		var bin := tans[i].cross(nrm).normalized()
		var rip := 1.0 + ripple.x * sin(along * ripple.y * TAU)
		for s in sides + 1:
			var a := TAU * float(s) / float(sides)
			var d := (nrm * cos(a) * squash.x + bin * sin(a) * squash.y).normalized()
			var bump := 1.0 + lumps * (fbm(pts[i] * 9.0 + d * 1.7) - 0.5) * 2.0
			bump *= 1.0 + folds.x * (sin(a * folds.y + fbm(pts[i] * 5.0) * 2.0) * 0.5 + 0.5 * sin(a * folds.y * 2.0 + 1.3) * 0.4)
			bump *= rip
			for b: Array in bulges:
				var g := exp(-pow((t - float(b[0])) / maxf(float(b[1]), 1e-3), 2.0))
				var bd: Vector3 = b[2]
				var aim := 1.0 if bd == Vector3.ZERO else pow(maxf(0.0, d.dot(bd.normalized())), float(b[4]))
				bump *= 1.0 + float(b[3]) * g * aim
			G.append(pts[i] + (nrm * cos(a) * squash.x + bin * sin(a) * squash.y) * radii[i] * bump)
			D.append(d)
			A.append(along)
		_occ_capsule(pts[maxi(i - 1, 0)], pts[i], radii[i] * 0.85 * minf(squash.x, squash.y))
	var start := _v.size()
	var w := sides + 1
	for i in n:
		for s in w:
			var k := i * w + s
			var sp := i * w + (s + 1 if s < sides else 1)
			var sm := i * w + (s - 1 if s > 0 else sides - 1)
			var dv := G[mini(i + 1, n - 1) * w + s] - G[maxi(i - 1, 0) * w + s]
			var nn := (G[sp] - G[sm]).cross(dv).normalized()
			if nn.dot(D[k]) < 0.0:
				nn = -nn
			if nn.length_squared() < 0.5:
				nn = D[k]
			var sh := 1.0 - 0.18 * clampf(-nn.y, 0.0, 1.0)
			_vert(G[k], nn, Vector2(float(s) / float(sides) * circ, A[k]), col, mat, ao * sh)
	for i in n - 1:
		for s in sides:
			var a0 := start + i * w + s
			var a1 := a0 + 1
			var b0 := a0 + w
			var b1 := a1 + w
			_tri(a0, b0, a1)
			_tri(a1, b0, b1)
	if not opts.get("caps", true):
		return
	for end: int in [0, n - 1]:
		if radii[end] <= 0.002:
			continue
		var tn: Vector3 = tans[end] * (-1.0 if end == 0 else 1.0)
		var ring: int = start + end * w
		var c := Vector3.ZERO
		for s in sides:
			c += G[end * w + s]
		c /= float(sides)
		var tip := _vert(c + tn * radii[end] * 0.35, tn, Vector2(0.5 * circ, A[end * w]), col, mat, ao)
		for s in sides:
			_tri(tip, ring + s, ring + s + 1)


## Each tool's working end at rest, as VillagerRig._tool() places it: [along the fist's axis, along the fingers] x the
## body size. Set on the rig with its layout (17 Nov: a mesh from GenCache skipped _tool, the tips stayed at zero and a
## lantern's glow hung by the feet).
const TIP := {"hammer": [0.28, 0.045], "tongs": [0.36, 0.0], "pole": [1.8, 0.0], "staff": [-1.05, 0.0], "crook": [-1.05, 0.0],
	"spade": [1.16, 0.0], "axe": [0.52, 0.1], "sword": [0.83, 0.0], "scoop": [0.28, 0.0], "lantern": [0.0, 0.2], "candle": [0.135, 0.0],
	"broom": [1.5, 0.0], "bucket": [0.0, 0.34], "sack": [0.0, 0.4], "fiddle": [0.26, 0.0], "bow": [0.62, 0.0], "torch": [0.6, 0.0], "jug": [0.0, 0.17]}


static func tool_tips(rig: Variant) -> void:
	for side in 2:
		var t: Array = TIP.get(String((rig.cfg as Dictionary).get("r" if side == 0 else "l", "")), [])
		var ax: Vector3 = rig.grip_ax[side]
		var fd: Vector3 = (rig.grip_up[side] as Vector3).slide(ax).normalized()
		rig.tips[side] = (rig.grip[side] as Vector3) + (ax * float(t[0]) + fd * float(t[1])) * float(rig.k) if not t.is_empty() else Vector3.ZERO
