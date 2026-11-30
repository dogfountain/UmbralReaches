extends RefCounted
## The village's own animals: a dog (floppy ears, a broad blunt muzzle, a curled tail, a saddle on a tan coat) and a cat (a round head, upright
## ears, a long tail carried up, white socks and chest on a grey tabby), each lofted like the wildlife's fox and in the fox's frame (the same hips
## and head pivot, so the creature shader's gait, head turn and tail sway are the fox's numbers). Built once and cached (GenCache, keyed on this
## file); pets.gd draws them as two small MultiMeshes. Part ids and facing as life_beast_mesh.gd (-Z forward, +Y up).

const Beast := preload("res://core/life/wildlife/life_beast_mesh.gd")

const BODY := 0.0
const HEAD := 1.0
const LEG_FR := 4.0
const LEG_FL := 5.0
const LEG_BR := 6.0
const LEG_BL := 7.0
const TAIL := 8.0


static func dog(cm) -> void:
	_pet(cm, true)


static func cat(cm) -> void:
	_pet(cm, false)


static func _k(x: float, y: float, z: float, rx: float, ry: float) -> Array:
	return Beast.key(x, y, z, rx, ry)


static func _pet(cm, dog: bool) -> void:
	var coat := Color(0.55, 0.4, 0.24) if dog else Color(0.4, 0.38, 0.36)
	var dark := coat.darkened(0.38)
	var pale := Color(0.84, 0.74, 0.58) if dog else Color(0.88, 0.86, 0.82)
	var black := Color(0.05, 0.04, 0.035)
	var w := 1.0 if dog else 0.84                  # a cat's trunk and limbs are slimmer
	Beast.loft(cm, [_k(0, 0.335, -0.2, 0.055 * w, 0.08 * w), _k(0, 0.35, -0.14, 0.085 * w, 0.11 * w), _k(0, 0.345, -0.03, 0.085 * w, 0.105 * w),
		_k(0, 0.34, 0.07, 0.075 * w, 0.095 * w), _k(0, 0.34, 0.16, 0.085 * w, 0.1 * w), _k(0, 0.335, 0.24, 0.07 * w, 0.085 * w), _k(0, 0.325, 0.31, 0.035, 0.05),
		_k(0, 0.32, 0.34, 0.008, 0.016)], 1.0, 20, 14, coat, Beast.coat_fn(coat, dark, pale, coat, 2.0, 0.3, pale), BODY)
	var sock := func(t: float, _up: float, _sd: float) -> Color:
		return coat.lerp(pale if not dog else dark, smoothstep(0.55 if not dog else 0.45, 0.7, t))
	for side: float in [1.0, -1.0]:
		var x := 0.05 * side
		var fp := LEG_FR if side > 0.0 else LEG_FL
		var bp := LEG_BR if side > 0.0 else LEG_BL
		var lw := 1.35 if dog else 1.0
		Beast.loft(cm, [_k(x * 0.55, 0.32, -0.16, 0.034 * lw, 0.05 * lw), _k(x * 0.9, 0.25, -0.17, 0.03 * lw, 0.04 * lw), _k(x, 0.17, -0.178, 0.022 * lw, 0.028 * lw),
			_k(x, 0.09, -0.186, 0.017 * lw, 0.02 * lw), _k(x, 0.04, -0.19, 0.016 * lw, 0.019 * lw)], 1.0, 12, 8, coat, sock, fp, Vector3.BACK)
		Beast.loft(cm, [_k(x, 0.04, -0.188, 0.017, 0.022), _k(x, 0.017, -0.2, 0.019, 0.028), _k(x, 0.006, -0.225, 0.015, 0.022)], 1.0, 5, 8, pale if not dog else dark, Callable(), fp, Vector3.UP)
		Beast.loft(cm, [_k(x * 0.5, 0.32, 0.17, 0.034 * lw, 0.055 * lw), _k(x * 0.85, 0.27, 0.175, 0.034 * lw, 0.05 * lw), _k(x, 0.2, 0.17, 0.025 * lw, 0.035 * lw),
			_k(x, 0.14, 0.2, 0.018 * lw, 0.022 * lw), _k(x, 0.08, 0.195, 0.016 * lw, 0.019 * lw), _k(x, 0.04, 0.19, 0.016 * lw, 0.019 * lw)], 1.0, 12, 8, coat, sock, bp, Vector3.BACK)
		Beast.loft(cm, [_k(x, 0.04, 0.188, 0.017, 0.022), _k(x, 0.017, 0.178, 0.019, 0.028), _k(x, 0.006, 0.153, 0.015, 0.022)], 1.0, 5, 8, pale if not dog else dark, Callable(), bp, Vector3.UP)
		var ear := func(t: float, up: float, _sd: float) -> Color:
			return (dark if dog else coat).lerp(Color(0.62, 0.45, 0.42), smoothstep(0.0, -0.8, up) * (0.0 if dog else 0.5)).lerp(dark, smoothstep(0.8, 0.95, t) * (0.0 if dog else 0.8))
		if dog:       # floppy: from the crown, out and down beside the cheek
			Beast.loft(cm, [_k(0.04 * side, 0.49, -0.318, 0.03, 0.026), _k(0.07 * side, 0.475, -0.312, 0.034, 0.02), _k(0.09 * side, 0.43, -0.305, 0.03, 0.014),
				_k(0.095 * side, 0.39, -0.3, 0.012, 0.006)], 1.0, 10, 8, dark, ear, HEAD, Vector3(0.7 * side, 0, 0.7))
		else:         # upright and pointed
			Beast.loft(cm, [_k(0.04 * side, 0.475, -0.322, 0.032, 0.026), _k(0.05 * side, 0.53, -0.318, 0.026, 0.02), _k(0.056 * side, 0.58, -0.314, 0.012, 0.008),
				_k(0.058 * side, 0.605, -0.312, 0.003, 0.002)], 1.0, 10, 8, coat, ear, HEAD, Vector3(0.3 * side, 0, 0.95))
		cm.blob(Vector3(0.036 * side, 0.468, -0.374), Vector3(0.012, 0.01, 0.009), Basis.IDENTITY, black, 0.0, 0.0, HEAD, 3, 5, 1.0)
	Beast.loft(cm, [_k(0, 0.35, -0.16, 0.06 * w, 0.085 * w), _k(0, 0.405, -0.23, 0.054 * w, 0.074 * w), _k(0, 0.44, -0.29, 0.05, 0.062)], 1.0, 6, 12, coat,
		Beast.coat_fn(coat, dark, pale, coat, 2.0, 0.9, pale), HEAD)
	var head := func(t: float, up: float, _side: float) -> Color:
		var c := coat.lerp(dark, smoothstep(0.7, 1.0, up) * (0.4 if dog else 0.25))
		c = c.lerp(pale, smoothstep(-0.2, -0.8, up) * 0.8)
		return c.lerp(black, smoothstep(0.9, 0.99, t) * (1.0 if dog else 0.5))
	if dog:
		Beast.loft(cm, [_k(0, 0.455, -0.29, 0.058, 0.056), _k(0, 0.45, -0.335, 0.074, 0.064), _k(0, 0.435, -0.385, 0.054, 0.047), _k(0, 0.426, -0.425, 0.038, 0.035),
			_k(0, 0.42, -0.452, 0.03, 0.028)], 1.0, 12, 12, coat, head, HEAD)
		cm.blob(Vector3(0, 0.425, -0.456), Vector3(0.022, 0.016, 0.014), Basis.IDENTITY, black, 1.0, 0.0, HEAD, 4, 7)
		Beast.loft(cm, [_k(0, 0.335, 0.26, 0.024, 0.026), _k(0, 0.36, 0.33, 0.021, 0.023), _k(0, 0.43, 0.38, 0.019, 0.021), _k(0, 0.5, 0.365, 0.013, 0.013), _k(0, 0.53, 0.33, 0.004, 0.004)],
			1.0, 12, 8, coat, Callable(), TAIL, Vector3.RIGHT)
	else:
		Beast.loft(cm, [_k(0, 0.45, -0.29, 0.05, 0.05), _k(0, 0.45, -0.33, 0.062, 0.058), _k(0, 0.44, -0.365, 0.05, 0.045), _k(0, 0.43, -0.39, 0.026, 0.026)], 1.0, 12, 12, coat, head, HEAD)
		cm.blob(Vector3(0, 0.428, -0.394), Vector3(0.012, 0.009, 0.008), Basis.IDENTITY, Color(0.62, 0.4, 0.4), 1.0, 0.0, HEAD, 4, 7)
		Beast.loft(cm, [_k(0, 0.33, 0.26, 0.02, 0.022), _k(0, 0.32, 0.36, 0.024, 0.026), _k(0, 0.36, 0.46, 0.022, 0.024), _k(0, 0.44, 0.52, 0.02, 0.02), _k(0, 0.5, 0.5, 0.014, 0.014),
			_k(0, 0.52, 0.46, 0.004, 0.006)], 1.0, 14, 8, coat.darkened(0.1), Callable(), TAIL, Vector3.RIGHT)


# --- the settlements' stock (30 Nov, NPC-6) ---------------------------------------------------------------------------------
## The pens had stand-ins: the hens were a lapwing at twice its size, the goats the deer Luke cut for their look (14 Nov), the pigs
## the unused boar ("no better up close", 16 Nov). These are the farm's own beasts, lofted like the dog and the cat (the same part
## ids, so the creature shader walks, turns the head and swings the tail from settle_stock.gd's four numbers), each at its own
## size (drawn at scale 1): a brown hen with a red comb and a cocked tail, a horned and bearded goat in a pied coat, and an old
## spotted pig, round in the barrel with a disc of a snout and its ears over its eyes. Feet on the ground at y = 0, facing -Z.
const WING_R := 2.0
const WING_L := 3.0


## A hen (~0.45 m to the comb): a round body tipped up behind, folded wings, a cocked tail, the neck and head forward, yellow legs.
static func hen(cm) -> void:
	var feather := Color(0.46, 0.27, 0.13)
	var dark := Color(0.2, 0.12, 0.07)
	var pale := Color(0.62, 0.44, 0.24)
	var comb := Color(0.62, 0.08, 0.06)
	var horn := Color(0.82, 0.66, 0.3)
	var leg := Color(0.78, 0.62, 0.26)
	var tip := Basis(Vector3.RIGHT, 0.25)
	cm.blob(Vector3(0, 0.27, 0.02), Vector3(0.115, 0.12, 0.17), tip, feather, 0.0, 0.1, BODY, 8, 12)
	cm.blob(Vector3(0, 0.235, -0.04), Vector3(0.1, 0.095, 0.12), Basis.IDENTITY, pale, 0.0, 0.08, BODY, 6, 10)
	# the neck's hackles, the head, the comb, the wattles, the beak, the eyes
	cm.tube(PackedVector3Array([Vector3(0, 0.3, -0.1), Vector3(0, 0.36, -0.14), Vector3(0, 0.4, -0.155)]), PackedFloat32Array([0.07, 0.05, 0.04]), 8, feather.lightened(0.12), 0.0, 0.08, HEAD)
	cm.blob(Vector3(0, 0.425, -0.165), Vector3(0.042, 0.045, 0.05), Basis.IDENTITY, feather.lightened(0.1), 0.0, 0.06, HEAD, 6, 8)
	for k in 4:
		var z := -0.2 + 0.025 * float(k)
		cm.blob(Vector3(0, 0.475 - 0.004 * absf(float(k) - 1.5), z), Vector3(0.009, 0.024 - 0.003 * absf(float(k) - 1.5), 0.014), Basis.IDENTITY, comb, 0.0, 0.0, HEAD, 3, 5)
	cm.blob(Vector3(0, 0.385, -0.2), Vector3(0.012, 0.022, 0.012), Basis.IDENTITY, comb, 0.0, 0.0, HEAD, 3, 5)
	cm.tube(PackedVector3Array([Vector3(0, 0.418, -0.205), Vector3(0, 0.41, -0.235)]), PackedFloat32Array([0.012, 0.0]), 5, horn, 1.0, 0.0, HEAD)
	for side: float in [1.0, -1.0]:
		cm.blob(Vector3(0.03 * side, 0.43, -0.185), Vector3(0.007, 0.007, 0.006), Basis.IDENTITY, Color(0.9, 0.55, 0.1), 0.0, 0.0, HEAD, 3, 5, 1.0)
		# a folded wing along the flank
		var wp := WING_R if side > 0.0 else WING_L
		cm.blob(Vector3(0.1 * side, 0.29, 0.03), Vector3(0.025, 0.07, 0.13), Basis(Vector3.RIGHT, 0.2), dark.lerp(feather, 0.5), 0.0, 0.1, wp, 5, 8)
		# the leg: a feathered thigh, a bare yellow shank, three toes forward and one back
		var lp := LEG_FR if side > 0.0 else LEG_FL
		var hip := Vector3(0.045 * side, 0.17, 0.02)
		var foot := Vector3(0.05 * side, 0.004, 0.0)
		cm.blob(hip + Vector3(0, 0.015, 0), Vector3(0.038, 0.045, 0.045), Basis.IDENTITY, feather, 0.0, 0.08, lp, 4, 6)
		cm.tube(PackedVector3Array([hip, Vector3(0.05 * side, 0.08, 0.01), foot]), PackedFloat32Array([0.011, 0.009, 0.008]), 5, leg, 0.5, 0.0, lp)
		for t: Vector3 in [Vector3(0.0, 0, -0.05), Vector3(0.022 * side, 0, -0.04), Vector3(-0.012 * side, 0, -0.04), Vector3(0.0, 0, 0.03)]:
			cm.tube(PackedVector3Array([foot, foot + t]), PackedFloat32Array([0.005, 0.002]), 3, leg, 0.5, 0.0, lp)
	# the tail: a cocked fan of dark feathers, sickled at the tips
	for k in 5:
		var a := (float(k) - 2.0) * 0.18
		var base := Vector3(0.012 * (float(k) - 2.0), 0.3, 0.14)
		cm.tube(PackedVector3Array([base, base + Vector3(sin(a) * 0.03, 0.1, 0.05), base + Vector3(sin(a) * 0.05, 0.15, 0.11)]), PackedFloat32Array([0.022, 0.018, 0.0]), 4,
			dark if k % 2 == 0 else feather.darkened(0.25), 0.0, 0.0, TAIL, Vector2(0.35, 1.0))


## A goat (~0.72 m at the withers): a narrow deep body on thin legs, a pied coat, swept-back horns, a beard, ears out sideways.
static func goat(cm) -> void:
	var coat := Color(0.62, 0.56, 0.47)
	var dark := Color(0.17, 0.13, 0.1)
	var pale := Color(0.8, 0.76, 0.68)
	var horn := Color(0.5, 0.44, 0.36)
	var hoofc := Color(0.12, 0.1, 0.08)
	var pied := func(t: float, up: float, side: float) -> Color:
		var c := coat.lerp(pale, smoothstep(0.0, -0.8, up) * 0.7)
		var patch := smoothstep(0.35, 0.5, sin(t * 9.0 + side * 2.0) * 0.5 + sin(t * 4.0 + up * 3.0) * 0.5)
		return c.lerp(dark, patch * 0.85).lerp(dark, smoothstep(0.75, 1.0, up) * 0.4)
	Beast.loft(cm, [_k(0, 0.6, -0.36, 0.1, 0.14), _k(0, 0.63, -0.26, 0.135, 0.19), _k(0, 0.62, -0.08, 0.15, 0.2), _k(0, 0.6, 0.1, 0.145, 0.19),
		_k(0, 0.6, 0.26, 0.13, 0.17), _k(0, 0.6, 0.36, 0.09, 0.12), _k(0, 0.59, 0.42, 0.03, 0.05)], 1.0, 18, 14, coat, pied, BODY)
	for side: float in [1.0, -1.0]:
		var x := 0.085 * side
		var fp := LEG_FR if side > 0.0 else LEG_FL
		var bp := LEG_BR if side > 0.0 else LEG_BL
		Beast.loft(cm, [_k(x * 0.9, 0.56, -0.3, 0.045, 0.07), _k(x, 0.42, -0.31, 0.034, 0.045), _k(x, 0.3, -0.31, 0.022, 0.026), _k(x, 0.16, -0.32, 0.02, 0.022),
			_k(x, 0.07, -0.325, 0.02, 0.022)], 1.0, 12, 8, coat, Beast.leg_fn(coat, dark, 0.6), fp, Vector3.BACK)
		Beast.hoof(cm, x, -0.33, 1.0, fp, hoofc, 0.022)
		Beast.loft(cm, [_k(x * 0.9, 0.56, 0.3, 0.06, 0.09), _k(x * 1.05, 0.44, 0.33, 0.045, 0.07), _k(x, 0.32, 0.37, 0.026, 0.032), _k(x, 0.2, 0.35, 0.021, 0.024),
			_k(x, 0.08, 0.34, 0.02, 0.022)], 1.0, 12, 8, coat, Beast.leg_fn(coat, dark, 0.6), bp, Vector3.BACK)
		Beast.hoof(cm, x, 0.335, 1.0, bp, hoofc, 0.022)
		# ears straight out to the side, the horns swept back and out over the neck, the eyes
		cm.tube(PackedVector3Array([Vector3(0.05 * side, 0.83, -0.42), Vector3(0.11 * side, 0.82, -0.41), Vector3(0.15 * side, 0.8, -0.4)]), PackedFloat32Array([0.028, 0.022, 0.0]), 6, coat, 0.0, 0.02, HEAD, Vector2(1.0, 0.35))
		cm.tube(PackedVector3Array([Vector3(0.035 * side, 0.86, -0.46), Vector3(0.05 * side, 0.95, -0.42), Vector3(0.075 * side, 1.0, -0.34), Vector3(0.09 * side, 0.98, -0.27)]),
			PackedFloat32Array([0.022, 0.017, 0.011, 0.0]), 6, horn, 1.0, 0.04, HEAD)
		cm.blob(Vector3(0.048 * side, 0.82, -0.53), Vector3(0.011, 0.011, 0.01), Basis.IDENTITY, Color(0.55, 0.42, 0.12), 0.0, 0.0, HEAD, 3, 5, 1.0)
	# the neck up to a long head, the muzzle, the beard
	var head := func(t: float, up: float, _side: float) -> Color:
		return coat.lerp(dark, smoothstep(0.6, 1.0, t) * 0.5).lerp(pale, smoothstep(-0.2, -0.8, up) * 0.4)
	Beast.loft(cm, [_k(0, 0.64, -0.3, 0.08, 0.12), _k(0, 0.72, -0.4, 0.07, 0.1), _k(0, 0.8, -0.47, 0.06, 0.075)], 1.0, 8, 12, coat, pied, HEAD)
	Beast.loft(cm, [_k(0, 0.84, -0.46, 0.055, 0.07), _k(0, 0.83, -0.53, 0.05, 0.062), _k(0, 0.79, -0.6, 0.036, 0.045), _k(0, 0.76, -0.65, 0.026, 0.032)], 1.0, 10, 12, coat, head, HEAD)
	cm.blob(Vector3(0, 0.755, -0.66), Vector3(0.022, 0.018, 0.012), Basis.IDENTITY, dark, 1.0, 0.0, HEAD, 3, 6)
	cm.tube(PackedVector3Array([Vector3(0, 0.74, -0.6), Vector3(0, 0.68, -0.59), Vector3(0, 0.63, -0.57)]), PackedFloat32Array([0.018, 0.014, 0.0]), 5, coat.darkened(0.2), 0.0, 0.05, HEAD)
	# a short tail, carried up
	cm.tube(PackedVector3Array([Vector3(0, 0.62, 0.4), Vector3(0, 0.68, 0.44), Vector3(0, 0.71, 0.45)]), PackedFloat32Array([0.022, 0.018, 0.0]), 5, dark, 0.0, 0.05, TAIL, Vector2(0.6, 1.0))


## A pig (~0.55 m at the back): an old spotted kind, pale with dark spots, a round barrel on short legs, a heavy head with a disc
## snout, the ears lopped forward over the eyes, a curled tail.
static func pig(cm) -> void:
	var skin := Color(0.74, 0.6, 0.54)
	var spot := Color(0.16, 0.12, 0.11)
	var belly := Color(0.8, 0.66, 0.6)
	var hoofc := Color(0.2, 0.15, 0.12)
	var snout := Color(0.7, 0.48, 0.46)
	var hide := func(t: float, up: float, side: float) -> Color:
		var c := skin.lerp(belly, smoothstep(-0.1, -0.8, up))
		var s := smoothstep(0.55, 0.62, sin(t * 13.0 + side * 3.0 + up * 4.0) * 0.5 + sin(t * 7.0 - up * 5.0) * 0.5)
		return c.lerp(spot, s * smoothstep(-0.4, 0.2, up))
	Beast.loft(cm, [_k(0, 0.42, -0.36, 0.11, 0.14), _k(0, 0.45, -0.26, 0.17, 0.2), _k(0, 0.46, -0.08, 0.19, 0.22), _k(0, 0.45, 0.12, 0.19, 0.22),
		_k(0, 0.43, 0.28, 0.16, 0.19), _k(0, 0.42, 0.38, 0.1, 0.12), _k(0, 0.42, 0.43, 0.03, 0.04)], 1.0, 18, 14, skin, hide, BODY)
	for side: float in [1.0, -1.0]:
		var x := 0.11 * side
		var fp := LEG_FR if side > 0.0 else LEG_FL
		var bp := LEG_BR if side > 0.0 else LEG_BL
		Beast.loft(cm, [_k(x * 0.9, 0.36, -0.24, 0.06, 0.08), _k(x, 0.26, -0.25, 0.045, 0.055), _k(x, 0.14, -0.26, 0.03, 0.034), _k(x, 0.06, -0.265, 0.028, 0.03)],
			1.0, 10, 8, skin, Callable(), fp, Vector3.BACK)
		Beast.hoof(cm, x, -0.27, 1.0, fp, hoofc, 0.026)
		Beast.loft(cm, [_k(x * 0.9, 0.36, 0.28, 0.07, 0.1), _k(x * 1.05, 0.26, 0.3, 0.05, 0.07), _k(x, 0.14, 0.3, 0.031, 0.036), _k(x, 0.06, 0.295, 0.028, 0.03)],
			1.0, 10, 8, skin, Callable(), bp, Vector3.BACK)
		Beast.hoof(cm, x, 0.29, 1.0, bp, hoofc, 0.026)
		# the ears, lopped forward and down over the eyes; the small eyes under them
		cm.tube(PackedVector3Array([Vector3(0.06 * side, 0.58, -0.46), Vector3(0.1 * side, 0.6, -0.52), Vector3(0.11 * side, 0.55, -0.58)]), PackedFloat32Array([0.045, 0.04, 0.0]), 6, skin.darkened(0.05), 0.0, 0.02, HEAD, Vector2(1.0, 0.3))
		cm.blob(Vector3(0.062 * side, 0.52, -0.6), Vector3(0.009, 0.009, 0.008), Basis.IDENTITY, spot, 0.0, 0.0, HEAD, 3, 5, 1.0)
	var head := func(t: float, up: float, _side: float) -> Color:
		return skin.lerp(snout, smoothstep(0.65, 0.95, t)).lerp(belly, smoothstep(-0.2, -0.8, up) * 0.4)
	Beast.loft(cm, [_k(0, 0.46, -0.32, 0.15, 0.18), _k(0, 0.48, -0.44, 0.13, 0.15), _k(0, 0.45, -0.56, 0.1, 0.11), _k(0, 0.41, -0.66, 0.07, 0.075),
		_k(0, 0.39, -0.72, 0.058, 0.06)], 1.0, 12, 12, skin, head, HEAD)
	cm.blob(Vector3(0, 0.39, -0.735), Vector3(0.058, 0.052, 0.016), Basis.IDENTITY, snout, 1.0, 0.05, HEAD, 5, 9)
	for side2: float in [1.0, -1.0]:
		cm.blob(Vector3(0.02 * side2, 0.39, -0.75), Vector3(0.009, 0.012, 0.004), Basis.IDENTITY, spot, 1.0, 0.0, HEAD, 3, 5)
	# the curled tail
	var curl := PackedVector3Array()
	var rad := PackedFloat32Array()
	for k in 7:
		var a := float(k) / 6.0 * TAU * 1.1
		curl.append(Vector3(0.025 * sin(a), 0.44 + 0.025 * cos(a) + 0.01 * float(k), 0.43 + 0.012 * float(k)))
		rad.append(lerpf(0.011, 0.004, float(k) / 6.0))
	cm.tube(curl, rad, 4, skin, 0.0, 0.0, TAIL)


# --- the Great Elk and the white hart (30 Nov) -------------------------------------------------------------------------
## They were the deer body Luke cut for its look (14 Nov: "we can get rid of deer, they suck"; NPC audit NPC-6): the herds went,
## the elk (life_director._place_elk) and the hart (phenomena.gd) kept it. This is their own body, lofted the farm's way
## (one clean trunk, plain legs, the head and antlers on HEAD), not the deer's. It keeps the deer's FRAME, because the creature
## shader moves it with life_kit.gd's RIG["stag"] / RIG["elk"] numbers: the hips at (y 0.9, z -0.36) and (0.95, 0.38), the
## knees at y 0.47 (z -0.365 / 0.52), the head pivot at the chest (0, 1.0, -0.5); `s` scales it all (the elk is ELK_S).
## The hart (elk false): a slender white stag, a long neck, a narrow head, branching antlers. The elk: a heavier dark beast,
## a shoulder hump and a shaggy mane and bell, a pale rump, broad palmed antlers. Feet at y = 0, facing -Z. Not yet seen in a
## render (built blind on 30 Nov by the patcher; tools: zz/beast_studio.gd, zz/life_shots.gd).
static func hart(cm, s: float, elk: bool) -> void:
	var coat := Color(0.3, 0.19, 0.1) if elk else Color(0.86, 0.85, 0.82)
	var dark := Color(0.14, 0.09, 0.05) if elk else Color(0.62, 0.6, 0.57)
	var pale := Color(0.74, 0.62, 0.45) if elk else Color(0.95, 0.94, 0.92)
	var hoofc := Color(0.06, 0.05, 0.04)
	var horn := Color(0.42, 0.3, 0.18) if elk else Color(0.7, 0.66, 0.58)
	var tip := Color(0.82, 0.72, 0.55) if elk else Color(0.92, 0.9, 0.84)
	var heft := 1.18 if elk else 0.92                 # trunk and neck girth
	var hide := func(t: float, up: float, _side: float) -> Color:
		var c := coat.lerp(pale, smoothstep(-0.1, -0.85, up) * 0.6)
		c = c.lerp(dark, smoothstep(0.55, 1.0, up) * 0.5)
		return c.lerp(pale, smoothstep(0.86, 0.94, t) * (1.0 - smoothstep(0.1, 0.7, up)) * (0.9 if elk else 0.4))   # the pale rump
	# the trunk: deep behind the shoulder, a lean waist, the haunch (an elk carries a hump over the withers)
	var hump := 0.06 if elk else 0.0
	Beast.loft(cm, [_k(0, 0.97, -0.56, 0.09 * heft, 0.14 * heft), _k(0, 1.0 + hump, -0.44, 0.15 * heft, 0.25 * heft),
		_k(0, 1.01 + hump * 0.6, -0.24, 0.17 * heft, 0.27 * heft), _k(0, 0.99, 0.0, 0.16 * heft, 0.24 * heft), _k(0, 1.0, 0.2, 0.15 * heft, 0.21 * heft),
		_k(0, 1.03, 0.4, 0.16 * heft, 0.22 * heft), _k(0, 1.01, 0.56, 0.12 * heft, 0.17 * heft), _k(0, 0.99, 0.65, 0.05, 0.08)], s, 20, 14, coat, hide, BODY)
	# a short tail
	Beast.loft(cm, [_k(0, 1.05, 0.63, 0.03, 0.04), _k(0, 1.0, 0.69, 0.026, 0.035), _k(0, 0.94, 0.7, 0.008, 0.012)], s, 5, 7, pale, Callable(), TAIL, Vector3.BACK)
	var lw := 1.15 if elk else 0.9                    # leg girth
	for side: float in [1.0, -1.0]:
		var x := 0.115 * side
		var fp := LEG_FR if side > 0.0 else LEG_FL
		var bp := LEG_BR if side > 0.0 else LEG_BL
		# foreleg: shoulder, forearm, knee (y 0.47), cannon, fetlock
		Beast.loft(cm, [_k(x * 0.85, 0.92, -0.36, 0.06 * lw, 0.1 * lw), _k(x, 0.72, -0.36, 0.05 * lw, 0.075 * lw), _k(x, 0.5, -0.364, 0.035 * lw, 0.045 * lw),
			_k(x, 0.44, -0.365, 0.032 * lw, 0.038 * lw), _k(x, 0.2, -0.366, 0.022 * lw, 0.026 * lw), _k(x, 0.08, -0.37, 0.02 * lw, 0.022 * lw)],
			s, 12, 8, coat, Beast.leg_fn(coat, dark, 0.55, side), fp, Vector3.BACK)
		Beast.hoof(cm, x, -0.372, s, fp, hoofc, 0.024 * lw)
		# hind leg: thigh, stifle, the hock pointing back (y 0.47, z 0.52), cannon, fetlock
		Beast.loft(cm, [_k(x * 0.85, 0.97, 0.38, 0.075 * lw, 0.13 * lw), _k(x * 1.05, 0.8, 0.42, 0.075 * lw, 0.12 * lw), _k(x, 0.62, 0.48, 0.045 * lw, 0.065 * lw),
			_k(x, 0.48, 0.52, 0.033 * lw, 0.04 * lw), _k(x, 0.3, 0.48, 0.024 * lw, 0.028 * lw), _k(x, 0.08, 0.448, 0.02 * lw, 0.022 * lw)],
			s, 12, 8, coat, Beast.leg_fn(coat, dark, 0.6, side), bp, Vector3.BACK)
		Beast.hoof(cm, x, 0.445, s, bp, hoofc, 0.024 * lw)
		# the eye, the ear (cupped, out and back), and the antler
		cm.blob(Vector3(0.062 * side, 1.5, -0.93) * s, Vector3(0.022, 0.02, 0.018) * s, Basis.IDENTITY, hoofc, 0.0, 0.0, HEAD, 4, 6, 1.0)
		var ear_b := Basis(Vector3.FORWARD, -side * 0.9) * Basis(Vector3.RIGHT, -0.4)
		cm.blob(Vector3(0.1 * side, 1.58, -0.85) * s, Vector3(0.03, 0.075, 0.014) * s, ear_b, coat, 0.0, 0.03, HEAD, 6, 10)
		if elk:
			_antler_palm(cm, side, s, horn, tip)
		else:
			_antler_branch(cm, side, s, horn, tip)
	# the neck from the chest pivot (grazing lowers it all), then the head: long and narrow, the muzzle darker
	Beast.loft(cm, [_k(0, 1.0, -0.48, 0.11 * heft, 0.18 * heft), _k(0, 1.14, -0.58, 0.1 * heft, 0.16 * heft),
		_k(0, 1.3, -0.7, 0.08 * heft, 0.12 * heft), _k(0, 1.44, -0.82, 0.065, 0.09)], s, 10, 12, coat, hide, HEAD)
	var face := func(t: float, up: float, _side: float) -> Color:
		return coat.lerp(dark, smoothstep(0.65, 1.0, t) * 0.7).lerp(pale, smoothstep(-0.2, -0.8, up) * 0.35)
	Beast.loft(cm, [_k(0, 1.52, -0.84, 0.06, 0.075), _k(0, 1.53, -0.9, 0.058, 0.07), _k(0, 1.48, -0.99, 0.045, 0.06), _k(0, 1.42, -1.07, 0.034, 0.045),
		_k(0, 1.39, -1.11, 0.026, 0.034)], s, 10, 12, coat, face, HEAD)
	cm.blob(Vector3(0, 1.39, -1.115) * s, Vector3(0.026, 0.022, 0.012) * s, Basis.IDENTITY, hoofc, 1.0, 0.0, HEAD, 3, 6)
	if elk:
		# the shaggy mane down the neck and the bell under the throat
		cm.tube(PackedVector3Array([Vector3(0, 1.08, -0.62) * s, Vector3(0, 1.18, -0.72) * s, Vector3(0, 1.3, -0.8) * s]),
			PackedFloat32Array([0.05 * s, 0.045 * s, 0.02 * s]), 7, dark, 0.0, 0.18, HEAD, Vector2(1.0, 0.5))
		cm.tube(PackedVector3Array([Vector3(0, 1.22, -0.84) * s, Vector3(0, 1.1, -0.86) * s, Vector3(0, 1.0, -0.85) * s]),
			PackedFloat32Array([0.035 * s, 0.03 * s, 0.0]), 6, dark, 0.0, 0.15, HEAD, Vector2(0.6, 1.0))


## A stag's antler (the hart): a beam swept up and back, a brow tine forward, a second tine, and a three-point crown.
static func _antler_branch(cm, side: float, s: float, horn: Color, tip: Color) -> void:
	var beam := PackedVector3Array([Vector3(0.045 * side, 1.6, -0.86), Vector3(0.13 * side, 1.74, -0.8), Vector3(0.21 * side, 1.93, -0.72),
		Vector3(0.25 * side, 2.12, -0.65), Vector3(0.23 * side, 2.28, -0.6)])
	for i in beam.size():
		beam[i] *= s
	cm.tube(beam, PackedFloat32Array([0.028 * s, 0.024 * s, 0.02 * s, 0.017 * s, 0.013 * s]), 6, horn, 1.0, 0.06, HEAD)
	for t: Array in [[1, Vector3(0.02 * side, 0.06, -0.17)], [2, Vector3(0.03 * side, 0.08, -0.15)]]:
		var a: Vector3 = beam[int(t[0])]
		cm.tube(PackedVector3Array([a, a + (t[1] as Vector3) * s * 0.55, a + (t[1] as Vector3) * s]), PackedFloat32Array([0.015 * s, 0.01 * s, 0.0]), 5, tip, 1.0, 0.0, HEAD)
	var top: Vector3 = beam[4]
	for d: Vector3 in [Vector3(0.05 * side, 0.13, -0.03), Vector3(-0.03 * side, 0.12, 0.05), Vector3(0.0, 0.1, -0.08)]:
		cm.tube(PackedVector3Array([top, top + d * s]), PackedFloat32Array([0.012 * s, 0.0]), 5, tip, 1.0, 0.0, HEAD)


## An elk's antler: a heavy beam out to the side, a broad flat palm, its points along the top edge, a brow tine.
static func _antler_palm(cm, side: float, s: float, horn: Color, tip: Color) -> void:
	var beam := PackedVector3Array([Vector3(0.05 * side, 1.58, -0.83), Vector3(0.17 * side, 1.66, -0.78), Vector3(0.31 * side, 1.77, -0.7), Vector3(0.42 * side, 1.88, -0.63)])
	for i in beam.size():
		beam[i] *= s
	cm.tube(beam, PackedFloat32Array([0.04 * s, 0.035 * s, 0.03 * s, 0.026 * s]), 7, horn, 1.0, 0.08, HEAD)
	var palm_b := Basis(Vector3.FORWARD, side * 0.55) * Basis(Vector3.UP, side * 0.3)
	cm.blob(Vector3(0.46 * side, 1.95, -0.6) * s, Vector3(0.19, 0.12, 0.025) * s, palm_b, horn, 1.0, 0.08, HEAD, 6, 12)
	for k in 6:
		var p0 := Vector3((0.34 + 0.05 * float(k)) * side, 2.02 + 0.04 * sin(float(k) * 1.3), -0.62 + 0.01 * float(k)) * s
		cm.tube(PackedVector3Array([p0, p0 + Vector3(0.025 * side, 0.12, -0.01) * s]), PackedFloat32Array([0.018 * s, 0.0]), 4, tip, 1.0, 0.0, HEAD)
	var b1: Vector3 = beam[1]
	cm.tube(PackedVector3Array([b1, b1 + Vector3(0.02 * side, 0.06, -0.16) * s]), PackedFloat32Array([0.02 * s, 0.0]), 4, horn, 1.0, 0.0, HEAD)
