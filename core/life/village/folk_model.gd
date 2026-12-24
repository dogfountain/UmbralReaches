extends Node3D
## The folk's authored bodies (villagers, wayfarers, the watch, the Living Night's people): a MakeHuman body with its
## clothes, hair and beard (art/models/aaa/folk_<body>.gltf, built by tools/blender/aaa_folk.py), worn under the villager
## rig. The rig's fifteen bones stay the driver: every routine, hold and gesture poses them as before, and this node
## carries each pose onto the body's own skeleton when the rig's skeleton updates (so npc_life.gd's pose blends come
## along). Walking is a motion-captured stride (anim_folk.glb "walk") laid over legs, hips, back and free arms by the
## rig's `walk`, timed by the ground covered; an arm with a tool, the head and the face keep the rig's own turn.
## Tools are the rig's own, built as before, carried on the body's hands.
## Load by path (no class_name): const FolkModel := preload("res://core/life/village/folk_model.gd")

const Data := preload("res://core/life/village/folk_data.gd")
const AaaClips := preload("res://core/enemy/aaa_clips.gd")
const VMesh := preload("res://core/life/village/villager_mesh.gd")
const Outfits := preload("res://core/life/village/folk_outfits.gd")
const DwarfLook := preload("res://core/npc/dwarf_look.gd")
const DIR := "res://art/models/aaa/"
const REF_H := 1.7243          ## the man's height: adults are sized against it (a woman stays shorter than a man)
const BUILT := 1.51            ## the height the rig lays an adult out at (shown at the rig's SCALE)
# the rig's rest directions, its right side (villager_rig.gd _rest_layout): upper arm, forearm, thigh, shin
const DIR_U := Vector3(0.028, -0.25, 0.023)
const DIR_F := Vector3(0.006, -0.225, -0.035)
const DIR_T := Vector3(0.007, -0.34, -0.012)
const DIR_S := Vector3(0.005, -0.35, 0.024)
const DIRS: Array[Vector3] = [DIR_U, DIR_F, DIR_T, DIR_S]
const FACE := {&"Eyes": 30.0, &"Brows": 14.0, &"Lashes": 14.0, &"Teeth": 14.0}      ## drawn to this far (m)
const HAIR := {"short": &"Hair_short", "fringe": &"Hair_crop", "bun": &"Hair_bun", "braids": &"Hair_braids", "long": &"Hair_long", "wild": &"Hair_long"}
const FIST := [1.2, 1.4, 1.0]          ## finger joints round a tool (rad)
const OPEN := [-0.2, 0.05, 0.1]       ## an empty hand: relaxed, near flat (half curled read as a claw)
const LID := 0.45                      ## the body's lid turn for the rig's whole blink
const FINGERS: Array[String] = ["Index", "Middle", "Ring", "Little"]
const JOINTS: Array[String] = ["Proximal", "Intermediate", "Distal"]
const THUMB: Array[String] = ["Metacarpal", "Proximal", "Distal"]
const THUMB_FIST := [0.5, 0.6, 0.8]      ## the thumb folds down onto the fist's index finger (probed on the body: its tip 1.4 cm off the index knuckle)
const THUMB_OPEN := [0.55, 0.3, 0.2]    ## ...and lies relaxed by an empty hand
const HANDLE_R := 0.011                 ## the bar a fist closes round (rig m): the tankard's handle, the keep's wadded cloth (a chunky hand's hook is deep: a thinner bar leaves daylight under the knuckles)
const BAR_AT := Vector2(0.0, 0.23)     ## ...its axis from the knuckles' middle, in hand lengths out along the fingers and off the palm (searched: every part of every finger on it)
const CARRY_FAR := 150.0                ## past this from the camera (m), or past the body's own range if it ends sooner, no pose is carried
const FOOT_R := 19                       ## CHAIN rows of the feet
const FOOT_L := 23
enum { TORSO, PIN, LIDS, ARM_R, ARM_L, LEG }
# the body's bones the rig drives, parents first: [bone, its parent's row, the rig's bone (-1: rides its parent), kind]
const CHAIN := [
	["Hips", -1, DwarfRig.B_SPINE, TORSO], ["Spine", 0, DwarfRig.B_SPINE, TORSO], ["Chest", 1, DwarfRig.B_SPINE, TORSO],
	["UpperChest", 2, DwarfRig.B_CHEST, TORSO], ["Neck", 3, DwarfRig.B_HEAD, PIN], ["Head", 4, DwarfRig.B_HEAD, PIN],
	["Jaw", 5, DwarfRig.B_JAW, PIN], ["LidLeft", 5, DwarfRig.B_LID, LIDS], ["LidRight", 5, DwarfRig.B_LID, LIDS],
	["RightShoulder", 3, -1, ARM_R], ["RightUpperArm", 9, DwarfRig.B_ARM_R, ARM_R], ["RightLowerArm", 10, DwarfRig.B_FORE_R, ARM_R],
	["RightHand", 11, DwarfRig.B_HAND_R, ARM_R],
	["LeftShoulder", 3, -1, ARM_L], ["LeftUpperArm", 13, DwarfRig.B_ARM_L, ARM_L], ["LeftLowerArm", 14, DwarfRig.B_FORE_L, ARM_L],
	["LeftHand", 15, DwarfRig.B_HAND_L, ARM_L],
	["RightUpperLeg", 0, DwarfRig.B_THIGH_R, LEG], ["RightLowerLeg", 17, DwarfRig.B_SHIN_R, LEG], ["RightFoot", 18, DwarfRig.B_SHIN_R, LEG],
	["RightToes", 19, -1, LEG],
	["LeftUpperLeg", 0, DwarfRig.B_THIGH_L, LEG], ["LeftLowerLeg", 21, DwarfRig.B_SHIN_L, LEG], ["LeftFoot", 22, DwarfRig.B_SHIN_L, LEG],
	["LeftToes", 23, -1, LEG],
]
const NECK := 4

static var _bodies := {}               ## body -> its PackedScene: with nothing holding it, each person of a body read the file again
static var _mats := {}                 ## "piece|pictures|...|tint|face" -> the piece's material in that colour (_sig)
static var _maps := {}                 ## body -> {bone, pre, rest}: the chain on that body's skeleton
static var _stride := {}               ## the walk: {anim, track (per CHAIN row), pos, ref, length, metres}
static var _have := {}                 ## body -> whether its model is there
static var _tools := {}                ## "kind|side|body|size" -> the tool's mesh
static var _fists := {}                ## "body|side|size" -> a fist fitted round a handle (_fit_fist)

var shown: Array[MeshInstance3D] = []
var shadow: MeshInstance3D              ## the pieces' merged shadow stand-in (folk_shadow.gd; VillagerRig sets it), ranged with them
var _rig: Node3D
var _vsk: Skeleton3D
var _sk: Skeleton3D
var _m := Transform3D.IDENTITY          ## the rig's space <- the body's skeleton space
var _inv := Transform3D.IDENTITY
var _bone := PackedInt32Array()
var _pre: Array[Quaternion] = []
var _rest: Array[Quaternion] = []
var _av: Array[Quaternion] = []         ## each row's turn as the rig poses it (skeleton space)
var _af: Array[Quaternion] = []         ## ...and as drawn, the stride laid in
var _g: Array[Quaternion] = []
var _root := Quaternion.IDENTITY
var _root_inv := Transform3D.IDENTITY
var _lid_head := Quaternion.IDENTITY
var _free := [true, true]               ## [r, l]: the arm swings with the stride (false: it carries something)
var _grip: Array[BoneAttachment3D] = [null, null]
var _grip_x: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _w := 0.0
var _dist := 0.0
var _at := Vector3.INF
var _ms := 0
var _hips_rest := Vector3.ZERO
var _world := 1.0                       ## metres of the world to one of the skeleton's
var _dr: Array[Vector3] = DIRS          ## the rig's rest directions (its own, where it has `dirs`)


static func release() -> void:
	_bodies.clear()
	_mats.clear()
	_maps.clear()
	_tools.clear()
	_fists.clear()
	_stride.clear()
	Outfits.release()


## The authored body these options wear (&"" = none: the rig builds its own mesh).
static func body_of(cfg: Dictionary) -> StringName:
	var f := String(cfg.get("sex", "m")) == "f"
	var age := String(cfg.get("age", "adult"))
	var b: StringName = &"woman" if f else &"man"
	if age == "child" or age == "dwarf":
		b = StringName(age)
	elif age == "old":
		b = &"oldwoman" if f else &"oldman"
	# a grown villager wears one of the body's faces, dealt by seed (aaa_folk.py "<body>", "<body>_b", "<body>_c"; the ones made)
	var faces: Array[StringName] = []
	for sfx: String in ["", "_b", "_c"]:
		var nm := StringName(String(b) + sfx)
		if not _have.has(nm):
			_have[nm] = Data.BODIES.has(nm) and ResourceLoader.exists(DIR + "folk_%s.gltf" % nm)
		if bool(_have[nm]):
			faces.append(nm)
	return &"" if faces.is_empty() else faces[posmod(int(cfg.get("seed", 0)), faces.size())]


## Lay the rig out on the body's own joints (the rig's rest pose kept: arms hanging, legs straight), so a hand or a foot
## the routines place lands where the body's does. Sets rests, mouth, head centre, grips, `foot` and `fit` on the rig.
## A rig with `dirs` (the tavern's dwarves) keeps its own rest directions (a seated one's thighs lie forward) and its pelvis height.
static func layout(rig: Variant, body: StringName) -> void:
	var d: Dictionary = Data.BODIES[body]
	var j: Dictionary = d.joints
	var k := float(rig.k)
	var dr: Array[Vector3] = rig.dirs
	var s := BUILT * k / (float(d.height) if body == &"child" else REF_H)
	if dr.is_empty():
		dr = DIRS
	else:
		s = DwarfRig.H / (j[&"Hips"] as Vector3).y
	var rests: Array[Vector3] = rig.rests
	var hip: Vector3 = (j[&"UpperLeg"] as Vector3) * s
	var knee := hip + dr[2].normalized() * ((j[&"LowerLeg"] as Vector3) - (j[&"UpperLeg"] as Vector3)).length() * s
	var ank := knee + dr[3].normalized() * ((j[&"Foot"] as Vector3) - (j[&"LowerLeg"] as Vector3)).length() * s
	var lift := Vector3(0, (j[&"Foot"] as Vector3).y * s - ank.y, 0)          # the soles on the ground under the straighter legs
	if bool(rig.seated):
		lift = Vector3.ZERO                                                  # (the seat holds the pelvis; the feet hang)
	var lu := ((j[&"LowerArm"] as Vector3) - (j[&"UpperArm"] as Vector3)).length() * s
	var lf := ((j[&"Hand"] as Vector3) - (j[&"LowerArm"] as Vector3)).length() * s
	var palm := ((j[&"Palm"] as Vector3) - (j[&"Hand"] as Vector3)).length() * s
	for side in 2:
		var m := Vector3(1.0 if side == 0 else -1.0, 1, 1)
		var ba := DwarfRig.B_ARM_R if side == 0 else DwarfRig.B_ARM_L
		var bt := DwarfRig.B_THIGH_R if side == 0 else DwarfRig.B_THIGH_L
		rests[ba] = ((j[&"UpperArm"] as Vector3) * s + lift) * m
		rests[ba + 1] = rests[ba] + dr[0].normalized() * m * lu
		rests[ba + 2] = rests[ba + 1] + dr[1].normalized() * m * lf
		rests[bt] = (hip + lift) * m
		rests[bt + 1] = (knee + lift) * m
		var fo := (rests[ba + 2] - rests[ba + 1]).normalized()
		var pn := Vector3(-m.x, 0, 0).slide(fo).normalized()
		rig.grip[side] = rests[ba + 2] + fo * palm * 0.8 + pn * 0.03 * s
	rests[DwarfRig.B_SPINE] = (j[&"Hips"] as Vector3) * s + lift
	rests[DwarfRig.B_CHEST] = (j[&"UpperChest"] as Vector3) * s + lift
	rests[DwarfRig.B_HEAD] = (j[&"Neck"] as Vector3) * s + lift
	rests[DwarfRig.B_JAW] = (j[&"Jaw"] as Vector3) * s + lift
	var eye: Vector3 = (j[&"Eye"] as Vector3) * s + lift
	rests[DwarfRig.B_LID] = Vector3(0, eye.y, eye.z)
	rig.mouth = (j[&"Mouth"] as Vector3) * s + lift
	rig.hc = Vector3(0, float(d.height) * s + lift.y - 0.112 * float(rig.hs), -0.012 * k)
	rig.foot = ank + lift
	rig.fit = Vector2(s, lift.y)


## What these options wear of the body's pieces.
static func outfit(cfg: Dictionary, pieces: Dictionary) -> Array[StringName]:
	var f := String(cfg.get("sex", "m")) == "f"
	var hood := bool(cfg.get("hood", false)) or String(cfg.get("hat", "")) == "hood"
	var want: Array[StringName] = []
	var boots := false
	var skirt: StringName = &"Legs_skirt" if f else &"Legs_trews"
	if String(cfg.get("hat", "")) == "helm" and pieces.has(&"Top_mail"):
		want.append(&"Top_mail")
		want.append(&"Legs_trews")
		boots = true
		if pieces.has(&"Hat_helm"):
			want.append(&"Hat_helm")
	else:
		match String(cfg.get("garment", "shirt")):
			"robe":
				want.append(&"Top_robe")
				if not hood:
					want.append(&"Hood_off")
			"coat":
				want.append(&"Top_smock")
				want.append(skirt)
				boots = true
			"dress":
				want.append(&"Top_wool")
				want.append(&"Legs_skirt")
			_:
				want.append(&"Top_smock" if f else &"Top_wool")
				want.append(&"Legs_skirt" if f else &"Legs_wool")
		if hood:
			want.append(&"Hood_up")
	if not bool(cfg.get("barefoot", false)):
		want.append(&"Feet_boots" if boots and pieces.has(&"Feet_boots") else &"Feet_shoes")
	if String(cfg.get("hat", "")) == "cap" and pieces.has(&"Hat_cap"):
		want.append(&"Hat_cap")
	if want.has(&"Top_smock") and String(cfg.get("apron", "")) != "" and pieces.has(&"Top_apron"):
		want.append(&"Top_apron")                                    # (made on the smock: aaa_folk.py apron_piece())
	want.append_array(Outfits.wear(cfg, want, pieces))                 # (a human's hat, kerchief, shawl and apron: folk_outfits.gd)
	if not want.has(&"Hood_up") and String(cfg.get("hair", "")) != "bald":
		var h: StringName = HAIR.get(String(cfg.get("hair", "short")), &"Hair_short")
		if want.has(&"Hat_helm") or want.has(&"Hat_kerchief") or (want.has(&"Hat_cap") and pieces.has(&"Hair_nape")):
			h = &"Hair_nape" if h == &"Hair_long" else &""           # (under a hat: only what hangs below it)
		else:
			h = h if pieces.has(h) else (&"Hair_tail" if pieces.has(&"Hair_tail") and h != &"Hair_crop" else &"Hair_short")
		if h != &"":
			want.append(h)
	want.append(StringName("Beard_" + String(cfg.get("beard", ""))))        # (a villager's is "long"; a short one is in the skin's picture)
	if bool(cfg.get("tash", false)):
		want.append(&"Beard_tash")
	var out: Array[StringName] = []
	for p in want:
		if pieces.has(p):
			out.append(p)
		elif Outfits.INFO.has(p):
			out.append(p)
		elif p == &"Legs_skirt" or p == &"Legs_trews":
			out.append(&"Legs_wool")
	return out


## The villager's colours, picked as the rig's own body picks them (villager_rig.gd _body_v: the same draws in the same
## order, so a villager keeps the colours they had).
static func palette(cfg: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cfg.get("seed", 1))
	var skin := _c(cfg, "skin", DwarfRig.SKINS[rng.randi_range(0, DwarfRig.SKINS.size() - 1)] as Color)
	skin = skin.lerp(Color(0.62, 0.48, 0.37), rng.randf_range(0.1, 0.4))
	if bool(cfg.get("pale", false)):
		skin = skin.lerp(Color(0.78, 0.8, 0.86), 0.55)
	var cloth := _c(cfg, "cloth", DwarfRig.TUNICS[rng.randi_range(0, DwarfRig.TUNICS.size() - 1)] as Color)
	var cloth2 := _c(cfg, "cloth2", DwarfRig.TROUSERS[rng.randi_range(0, DwarfRig.TROUSERS.size() - 1)] as Color)
	var hair := _c(cfg, "hair_c", DwarfRig.BEARDS[rng.randi_range(0, DwarfRig.BEARDS.size() - 1)] as Color)
	var leather := _c(cfg, "leather", DwarfRig.LEATHERS[rng.randi_range(0, DwarfRig.LEATHERS.size() - 1)] as Color)
	# the skin is a photograph: the villager's tone only leans it (against the palette's fairest)
	var lean := Color.WHITE.lerp(Color(minf(skin.r / 0.86, 1.0), minf(skin.g / 0.68, 1.0), minf(skin.b / 0.5, 1.0)), 0.6)
	# the eye's picture is a lit studio eye, bright blue: under a brow it is in shade, and most eyes here are dark
	var eye: Color = [Color(0.5, 0.4, 0.33), Color(0.46, 0.38, 0.3), Color(0.56, 0.58, 0.46), Color(0.6, 0.64, 0.68)][rng.randi_range(0, 3)]
	# (the made pieces' colours, as the rig's own headwear took them: a felt, a red-tinged scarf, a shawl in the dull of the trousers' cloth)
	var felt := cloth2.darkened(0.25).lerp(Color(0.18, 0.16, 0.15), 0.4)
	return {&"cloth": cloth, &"cloth2": cloth2, &"hair": hair, &"leather": leather, &"linen": DwarfRig.LINEN, &"skin": lean, &"eye": eye, &"": Color.WHITE,
		&"felt": felt, &"cap": cloth2.lightened(0.05), &"kerchief": DwarfRig.LINEN.lerp(cloth2.lerp(Color(0.62, 0.22, 0.12), 0.45), 0.36), &"shawl": cloth2.lerp(Color(0.3, 0.27, 0.25), 0.4),
		&"leather_apron": Color(0.34, 0.22, 0.13), &"linen_apron": DwarfRig.LINEN.darkened(0.06)}


static func _c(cfg: Dictionary, key: String, fallback: Color) -> Color:
	var v: Variant = cfg.get(key, null)
	return v if v is Color else fallback


## The body under `rig` (built, its layout from layout()): the model, its outfit, its hands and tools.
func build(rig: Variant, body: StringName) -> void:
	name = "Folk"
	_rig = rig as Node3D
	_vsk = rig.skeleton as Skeleton3D
	var held: MeshInstance3D = rig.mesh_instance         # (empty: its range is what npc_life.gd reads as the rig's)
	held.visibility_range_end = 60.0
	held.visibility_range_end_margin = 8.0
	var fit: Vector2 = rig.fit
	transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * fit.x), Vector3(0, fit.y, 0))
	_rig.add_child(self)
	if not _bodies.has(body):
		_bodies[body] = load(DIR + "folk_%s.gltf" % body)
	var inst := (_bodies[body] as PackedScene).instantiate() as Node3D
	add_child(inst)
	_sk = inst.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for hem: String in ["LeftHem", "RightHem", "LeftHemTop", "RightHemTop"]:          # a seated one's seat and hems lie flat on the bench (aaa_folk.py hem_bones())
		if bool(rig.seated) and _sk.find_bone(hem) >= 0:
			_sk.set_bone_pose_scale(_sk.find_bone(hem), Vector3(1, 0.05, 1))
	var up := Transform3D.IDENTITY
	var n: Node = _sk
	while n != self:
		up = (n as Node3D).transform * up
		n = n.get_parent()
	_m = transform * up
	_inv = _m.affine_inverse()
	_world = fit.x * _rig.scale.y
	var own: Array[Vector3] = rig.dirs
	if not own.is_empty():
		_dr = own
	_mapping(StringName("%s|%s" % [body, own]) if not own.is_empty() else body)
	_dress(rig.cfg as Dictionary, body, inst)
	_hands(rig)
	_vsk.skeleton_updated.connect(_carry)
	_carry()


func _mapping(key: StringName) -> void:
	if not _maps.has(key):
		var bone := PackedInt32Array()
		var pre: Array[Quaternion] = []
		var rest: Array[Quaternion] = []
		for row: Array in CHAIN:
			var b := _sk.find_bone(String(row[0]))
			bone.append(b)
			rest.append(_sk.get_bone_rest(b).basis.get_rotation_quaternion() if b >= 0 else Quaternion.IDENTITY)
			pre.append(_pre_of(String(row[0]), b, int(row[3])))
		_maps[key] = {"bone": bone, "pre": pre, "rest": rest}
	var mp: Dictionary = _maps[key]
	_bone = mp.bone
	_pre = mp.pre
	_rest = mp.rest
	_av.resize(CHAIN.size())
	_af.resize(CHAIN.size())
	_g.resize(DwarfRig.BONES.size())
	var hips := _bone[0]
	var root := _sk.get_bone_parent(hips)
	if root >= 0:
		_root = _sk.get_bone_global_rest(root).basis.get_rotation_quaternion()
		_root_inv = _sk.get_bone_global_rest(root).affine_inverse()
	_hips_rest = _sk.get_bone_rest(hips).origin
	_lid_head = _grest(_bone[5]).inverse()


func _grest(b: int) -> Quaternion:
	return _sk.get_bone_global_rest(b).basis.get_rotation_quaternion() if b >= 0 else Quaternion.IDENTITY


func _at_rest(nm: String) -> Vector3:
	return _sk.get_bone_global_rest(_sk.find_bone(nm)).origin


## A row's rest turn as the rig's rest pose wants it (skeleton space): the body's own rest, its limb turned from where
## the model holds it (arms out and bent) to where the rig's rest has it (hanging); a hand by its palm.
func _pre_of(nm: String, b: int, kind: int) -> Quaternion:
	var r := _grest(b)
	if b < 0 or (kind != ARM_R and kind != ARM_L and kind != LEG) or nm.ends_with("Shoulder") or nm.ends_with("Foot") or nm.ends_with("Toes"):
		return r
	var side := "Right" if nm.begins_with("Right") else "Left"
	var sg := 1.0 if side == "Right" else -1.0
	var part := nm.substr(side.length())
	var to_sk := Vector3(-sg, 1, -1)              # the rig's right-side direction, mirrored for the left, turned half round
	if part == "UpperArm":
		return Quaternion((_at_rest(side + "LowerArm") - _at_rest(nm)).normalized(), (_dr[0] * to_sk).normalized()) * r
	if part == "UpperLeg":
		return Quaternion((_at_rest(side + "LowerLeg") - _at_rest(nm)).normalized(), (_dr[2] * to_sk).normalized()) * r
	if part == "LowerLeg":
		return Quaternion((_at_rest(side + "Foot") - _at_rest(nm)).normalized(), (_dr[3] * to_sk).normalized()) * r
	var hand := _at_rest(side + "Hand")
	var a := _at_rest(side + "IndexProximal") - hand
	var c := _at_rest(side + "LittleProximal") - hand
	var palm := a.cross(c) if side == "Right" else c.cross(a)
	var dm := (hand - _at_rest(nm)) if part == "LowerArm" else (_at_rest(side + "MiddleProximal") - hand)
	var dv := (_dr[1] * to_sk).normalized()
	return Quaternion((_frame(dv, Vector3(sg, 0, 0)) * _frame(dm.normalized(), palm).inverse()).orthonormalized()) * r


static func _frame(d: Vector3, n: Vector3) -> Basis:
	var nn := n.slide(d).normalized()
	return Basis(d, nn, d.cross(nn))


func _dress(cfg: Dictionary, body: StringName, inst: Node3D) -> void:
	var bd: Dictionary = Data.BODIES[body]
	var pieces: Dictionary = bd.pieces
	var wear := outfit(cfg, pieces)
	Outfits.make(inst, body, wear)
	var bare := {&"Head": 1, &"Hands": 1, &"Torso": 1, &"UpperArms": 1, &"Forearms": 1, &"Thighs": 1, &"Shins": 1, &"Feet": 1}
	for p in wear:
		for c: StringName in (Outfits.INFO[p] if Outfits.INFO.has(p) else pieces[p] as Dictionary).covers:
			bare.erase(c)
	var pal := palette(cfg)
	var face: Texture2D = null
	var skins: Dictionary = bd.skins
	if String(cfg.get("beard", "")) != "" and skins.has(&"beard"):
		face = load(DIR + "folk_tex/" + String(skins[&"beard"])) as Texture2D
	for node in inst.find_children("G_*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var nm := StringName(String(mi.name).substr(2))
		var skin := String(nm).begins_with("Skin_")
		if not (wear.has(nm) or FACE.has(nm) or (skin and bare.has(StringName(String(nm).substr(5))))):
			mi.get_parent().remove_child(mi)
			mi.queue_free()
			continue
		var info: Dictionary = pieces.get(nm, Outfits.INFO.get(nm, {}))
		var tint: Color = pal[&"skin"] if skin else pal[&"eye" if nm == &"Eyes" else info.get("tint", &"")]
		var pic: Texture2D = face if skin else null
		if skin and pic == null and bool(cfg.get("pale", false)):
			pic = Outfits.pale((mi.mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture)      # (a pale face has no red nose and lips)
		mi.material_override = _material("%s|%s" % [body, "Skin" if skin else String(nm)], mi.mesh.surface_get_material(0),
			tint, bool(info.get("cut", false)), skin, pic)
		mi.visibility_range_end = float(FACE.get(nm, 60.0))
		mi.visibility_range_end_margin = 8.0 if not FACE.has(nm) else 2.0
		mi.extra_cull_margin = 0.3
		var casts := skin or String(nm).begins_with("Top_") or String(nm).begins_with("Legs_") or String(nm).begins_with("Hood_")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shown.append(mi)
	_free = _arms_free(cfg)


## One material per look, not per body: the bodies' same piece in the same pictures and colour (teeth, brows, lashes, an eye, a boot,
## a hair) is the one instance, so a village of forty binds a few dozen materials, not a few hundred (10 Dec, perf campaign).
## A piece whose picture is not a file (embedded) keeps its body's own.
static func _sig(key: String, base: Material) -> String:
	var b := base as BaseMaterial3D
	if b == null or b.albedo_texture == null or b.albedo_texture.resource_path == "":
		return key
	var nrm := b.normal_texture.resource_path if b.normal_texture != null else ""
	return "%s|%s|%s|%s|%d|%d|%s" % [key.get_slice("|", 1), b.albedo_texture.resource_path, nrm, b.uv1_scale, b.cull_mode, b.transparency, b.normal_scale]


static func _material(key: String, base: Material, tint: Color, cut: bool, skin: bool, face: Texture2D) -> Material:
	var id := "%s|%s|%s" % [_sig(key, base), tint.to_html(false), face.resource_path if face != null else ""]
	if not _mats.has(id):
		var m := base.duplicate() as BaseMaterial3D
		m.albedo_color = tint
		if face != null:
			m.albedo_texture = face
		m.metallic = 0.0
		m.metallic_specular = 0.35 if skin else (0.0 if cut else 0.2)      # (hair, beards and brows: no sheen, or a cold rim light turns the strands at their edge blue-grey, 10 Dec)
		if cut:
			m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP      # (the key's warmth wraps round a lock's side: a strand turned from the candle took only the cold rim, 10 Dec)
		m.roughness = 0.6 if skin else (0.12 if key.ends_with("|Eyes") else (0.55 if key.ends_with("|Hat_helm") or key.ends_with("|Top_mail") else 0.9))      # (a wet eye takes a point of light; iron a little sheen)
		# cloth and hair are single sheets drawn both sides (the glTF's doubleSided), so no sleeve, hood or hem shows a hole from
		# inside; a dwarf's grown beard is one-sided, its back built (aaa_folk.py grow()) so no lock is lit from behind
		if skin:
			m.cull_mode = BaseMaterial3D.CULL_BACK
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR if cut else BaseMaterial3D.TRANSPARENCY_DISABLED
		m.alpha_scissor_threshold = 0.35
		_mats[id] = m
	return _mats[id]


## The pieces' range (the roads' people are drawn nearer than the village's).
func set_range(end: float, margin: float) -> void:
	var all: Array[MeshInstance3D] = shown.duplicate()
	if shadow != null:
		all.append(shadow)
	for mi in all:
		mi.visibility_range_end = minf(mi.visibility_range_end, end)
		mi.visibility_range_end_margin = minf(mi.visibility_range_end_margin, margin)


static func _arms_free(cfg: Dictionary) -> Array:
	return [String(cfg.get("r", "")) == "", String(cfg.get("l", "")) == "" and String(cfg.get("r", "")) != "candle"]


## The hands' things as the rig's `cfg` has them now (VillagerRig.take_up).
func regrip(rig: Variant) -> void:
	for at in _grip:
		var held: Node = at.get_node_or_null(^"Tool") if at != null else null
		if held != null:
			at.remove_child(held)
			held.queue_free()
	_hands(rig)
	_free = _arms_free(rig.cfg as Dictionary)


## Fingers (a fist round a tool, half curled when empty) and the rig's tools on the body's hands.
func _hands(rig: Variant) -> void:
	for side in 2:
		var S := "Right" if side == 0 else "Left"
		var kind := String((rig.cfg as Dictionary).get("r" if side == 0 else "l", ""))
		var hand := _at_rest(S + "Hand")
		var a := _at_rest(S + "IndexProximal") - hand
		var c := _at_rest(S + "LittleProximal") - hand
		var palm := (a.cross(c) if side == 0 else c.cross(a)).normalized()
		var curl: Array = FIST if kind != "" else OPEN
		for f in FINGERS:
			_bend(S + f, JOINTS, palm, curl)
		# the thumb folds across the palm (toward the little finger) and down to the palm's plane: it rests out on the palm's side,
		# so "toward the palm" would push it further out (probed: a stiff thumb); the fingers' own curl is toward the palm
		var across := (c - a).slide(palm).normalized()
		var thumb := (across - palm).normalized()
		_bend(S + "Thumb", THUMB, thumb, THUMB_FIST if kind != "" else THUMB_OPEN)
		# the hand's bone with the rig at rest: what the rig builds in the fist sits there
		var row := 12 if side == 0 else 16
		var h0 := Transform3D(Basis(_pre[row]), _inv * (rig.rests[DwarfRig.B_HAND_R if side == 0 else DwarfRig.B_HAND_L] as Vector3))
		_grip_x[side] = (_m * h0).affine_inverse()
		if kind == "mug" or kind == "rag":
			# a fist closed round a handle: each finger curled onto it, measured on this body's own skinned hand (_fit_fist)
			var key := "%s|%d|%.3f|%s" % [rig.body, side, float(rig.k), rig.fit]
			if not _fists.has(key):
				_fists[key] = _fit_fist(S, kind, h0, palm, thumb)
			var fist: Dictionary = _fists[key]
			for f: String in (fist.get("curl", {}) as Dictionary):
				if f == "Thumb":
					_bend(S + f, THUMB, fist.thumb_to, fist.curl[f])
				else:
					_bend(S + f, JOINTS, palm, fist.curl[f], float(fist.spread[f]), fist.pn_sk)
			rig.set_fist(side, fist)
		var held := _tool_mesh(rig, side)
		if held != null:
			var mi := MeshInstance3D.new()
			mi.name = "Tool"
			mi.mesh = held
			mi.transform = _grip_x[side]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 60.0
			mi.visibility_range_end_margin = 8.0
			mi.extra_cull_margin = 1.2
			_holder(side).add_child(mi)


## One finger's joints bent toward `toward` (a direction in the hand's frame) by `curl` radians each; the first joint is
## also turned `spread` about `spread_axis` (skeleton space: the palm's normal), to bring the finger to its neighbours.
func _bend(finger: String, joints: Array, toward: Vector3, curl: Array, spread := 0.0, spread_axis := Vector3.ZERO) -> void:
	var dir := Vector3.ZERO
	for i in 3:
		var b := _sk.find_bone(finger + String(joints[i]))
		if b < 0:
			continue
		var kids := _sk.get_bone_children(b)
		if not kids.is_empty():
			dir = (_sk.get_bone_global_rest(kids[0]).origin - _sk.get_bone_global_rest(b).origin).normalized()
		var inv := _sk.get_bone_global_rest(b).basis.orthonormalized().inverse()
		var axis := inv * dir.cross(toward).normalized()
		var turn := Quaternion(axis.normalized(), float(curl[i]))
		if i == 0 and spread != 0.0:
			turn = Quaternion((inv * spread_axis).normalized(), spread) * turn
		_sk.set_bone_pose_rotation(b, _sk.get_bone_rest(b).basis.get_rotation_quaternion() * turn)


## A fist closed round a bar of HANDLE_R (a tankard's handle, a wadded cloth), measured on the body's skinned hand with the
## rig at rest. The bar lies in the palm's crease (under the knuckles, on the palm); the fingers are brought together, then
## each closes joint by joint (knuckle, middle, tip) until that part of it meets the bar or the palm; the thumb folds over
## the top arm. Returns, in the rig's rest space: curl (finger -> joint turns), spread (finger -> its turn toward the
## others), pn_sk (the palm's normal, skeleton space), thumb_to (the thumb's fold), c (the bar's centre-line, index to
## little), top / bot (the bar's ends: the arms leave there, clear of the index's top and the little finger's underside),
## u (up the bar), n (the palm's side, where the mug stands), r (the bar's radius), pts (the hand's skin, for the mug's wall)
## and contact (finger -> each part's gap to the bar, m: the proof the fist is shut).
## The bones are carried here from their poses (no frame has drawn them yet: get_bone_global_pose would be stale).
func _fit_fist(S: String, kind: String, h0: Transform3D, palm: Vector3, thumb: Vector3) -> Dictionary:
	var hands: MeshInstance3D = null
	for mi in find_children("G_Skin_Hands", "MeshInstance3D", true, false):
		hands = mi
	if hands == null or hands.skin == null:
		return {}
	var arr := hands.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var nb := bo.size() / maxi(vs.size(), 1)
	var hb := _sk.find_bone(S + "Hand")
	var part := {hb: ["Palm", 0]}                  # bone -> [the part of the hand it moves, its joint]
	for f: String in FINGERS + ["Thumb"]:
		var js: Array[String] = THUMB if f == "Thumb" else JOINTS
		for j in 3:
			part[_sk.find_bone(S + f + js[j])] = [f, j]
	var bind_b := PackedInt32Array()
	var bind_x: Array[Transform3D] = []
	for i in hands.skin.get_bind_count():
		var nm := hands.skin.get_bind_name(i)
		bind_b.append(_sk.find_bone(nm) if nm != &"" else hands.skin.get_bind_bone(i))
		bind_x.append(hands.skin.get_bind_pose(i))
	var by := {"Palm": []}                         # part -> its vertices (by their heaviest bone)
	var seg := {}                                  # finger -> its vertices per joint [proximal, middle, tip]
	for f: String in FINGERS + ["Thumb"]:
		by[f] = []
		seg[f] = [[], [], []]
	for vi in vs.size():
		var top := 0
		var own := 0.0
		for j in nb:
			if we[vi * nb + j] > we[vi * nb + top]:
				top = j
			if part.has(bind_b[bo[vi * nb + j]]):
				own += we[vi * nb + j]
		var tb := bind_b[bo[vi * nb + top]]
		if own > 0.7 and part.has(tb):
			var pj: Array = part[tb]
			(by[pj[0]] as Array).append(vi)
			if pj[0] != "Palm":
				((seg[pj[0]] as Array)[pj[1]] as Array).append(vi)
	var skin := func(ids: Array) -> PackedVector3Array:
		var g := _hand_g(hb, h0)
		var out := PackedVector3Array()
		for vi: int in ids:
			var p := Vector3.ZERO
			for j in nb:
				var w := we[vi * nb + j]
				if w > 0.0:
					p += ((g.get(bind_b[bo[vi * nb + j]], h0) as Transform3D) * bind_x[bo[vi * nb + j]] * vs[vi]) * w
			out.append(_m * p)
		return out
	var joint := func(f: String, j: String) -> Vector3:
		return _m * ((_hand_g(hb, h0)[_sk.find_bone(S + f + j)] as Transform3D).origin)
	var fit := {"curl": {}, "spread": {}, "contact": {}, "r": HANDLE_R}
	var r := HANDLE_R
	var flat := [0.0, 0.0, 0.0]
	for f in FINGERS:
		_bend(S + f, JOINTS, palm, flat)
	# the hand's frame from its straight fingers: u up the knuckles (little to index), fd out along the fingers, pn the palm's side
	var ks: Array[Vector3] = []
	for f in FINGERS:
		ks.append(joint.call(f, "Proximal"))
	var u := (ks[0] - ks[3]).normalized()
	var o := (ks[0] + ks[1] + ks[2] + ks[3]) * 0.25
	var fd := Vector3.ZERO
	for i in 4:
		fd += (joint.call(FINGERS[i], "Distal") as Vector3) - ks[i]
	fd = fd.slide(u).normalized()
	var pn := u.cross(fd).normalized()
	var tip0: Vector3 = joint.call(FINGERS[1], "Distal")
	_bend(S + FINGERS[1], JOINTS, palm, [0.5, 0.0, 0.0])
	if ((joint.call(FINGERS[1], "Distal") as Vector3) - tip0).dot(pn) < 0.0:
		pn = -pn
	var pn_sk := (_inv.basis * pn).normalized()
	fit.pn_sk = pn_sk
	# the fingers brought together: each turned (about the palm's normal) to run along fd, as in a shut fist
	for i in 4:
		_bend(S + FINGERS[i], JOINTS, palm, flat)
		var d0: Vector3 = ((joint.call(FINGERS[i], "Intermediate") as Vector3) - ks[i]).slide(pn).normalized()
		var sp := clampf(atan2(d0.cross(fd).dot(pn), d0.dot(fd)), -0.3, 0.3)
		fit.spread[FINGERS[i]] = sp
		_bend(S + FINGERS[i], JOINTS, palm, flat, sp, pn_sk)
	var palm_pts: PackedVector3Array = skin.call(by["Palm"])
	# the skin's outline across each finger (its triangles cut through: the sparse vertices leave room the skin does not)
	var side_ids: Array = (by["Palm"] as Array).duplicate()
	for f in FINGERS:
		side_ids.append_array(by[f])
	var in_side := {}
	for vi: int in side_ids:
		in_side[vi] = true
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var tris := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if in_side.has(idx[t]) and in_side.has(idx[t + 1]) and in_side.has(idx[t + 2]):
			tris.append_array([idx[t], idx[t + 1], idx[t + 2]])
	var cuts := func(which: Array) -> Array:      # segment pairs (fd, pn: m from o) across the knuckle of each finger in `which`
		var sp: PackedVector3Array = skin.call(side_ids)
		var at := {}
		for i in side_ids.size():
			at[side_ids[i]] = sp[i]
		var outs := []
		for fi: int in which:
			var tf := (ks[fi] - o).dot(u)
			var out := PackedVector2Array()
			for t in range(0, tris.size(), 3):
				var e: Array[Vector3] = []
				for k in 3:
					var pa: Vector3 = at[tris[t + k]]
					var pb: Vector3 = at[tris[t + (k + 1) % 3]]
					var da := (pa - o).dot(u) - tf
					var db := (pb - o).dot(u) - tf
					if (da < 0.0) != (db < 0.0):
						e.append(pa.lerp(pb, da / (da - db)))
				if e.size() == 2:
					out.append(Vector2((e[0] - o).dot(fd), (e[0] - o).dot(pn)))
					out.append(Vector2((e[1] - o).dot(fd), (e[1] - o).dot(pn)))
			outs.append(out)
		return outs
	# the bar across the palm under the shut fingers' hooks, eased off the palm's side till no skin is in it
	var hl := (o - _m * h0.origin).length()
	var cb := o + (fd * BAR_AT.x + pn * BAR_AT.y) * hl
	for k in 40:
		var clear := true
		for p in palm_pts:
			if absf((p - cb).dot(u)) < 0.06 and (p - cb).slide(u).length() < r:
				clear = false
				break
		if clear:
			break
		cb += pn * 0.0005
	var palm_cells := {}                           # the palm's skin by 4 mm cells: a fingertip stops on it
	for p in palm_pts:
		palm_cells[Vector3i((p / 0.004).floor())] = true
	# each finger shut round the bar (a part meets it when its skin is on the bar's; a tip stops on the palm)
	var lim := [1.75, 1.95, 1.45]
	var hits := func(pts: PackedVector3Array, n_bar: int) -> bool:
		for i in pts.size():
			var q := pts[i] - cb
			if q.slide(u).length() < r + 0.0002:
				return true
			if i >= n_bar and palm_cells.has(Vector3i((pts[i] / 0.004).floor())):
				return true
		return false
	for f in FINGERS:
		# first all its joints together (as a hand shuts), till it meets the bar; then each joint on alone, middle, tip, knuckle,
		# till that part lies on the bar too
		var all_ids: Array = ((seg[f] as Array)[0] as Array) + ((seg[f] as Array)[1] as Array) + ((seg[f] as Array)[2] as Array)
		var n0 := ((seg[f] as Array)[0] as Array).size()
		var sc := 0.3
		var stp := 0.05
		while sc < 1.5:
			var nx := sc + stp
			_bend(S + f, JOINTS, palm, [FIST[0] * nx, FIST[1] * nx, FIST[2] * nx], float(fit.spread[f]), pn_sk)
			if bool(hits.call(skin.call(all_ids), n0)):
				if stp > 0.011:
					stp = 0.01
					continue
				break
			sc = nx
		var cur := [FIST[0] * sc, FIST[1] * sc, FIST[2] * sc]
		for j: int in [1, 2, 0]:
			var ids: Array = []
			for jj in range(j, 3):
				ids.append_array((seg[f] as Array)[jj])
			var n_bar := n0 if j == 0 else 0     # (a knuckle's own skin is on the palm already)
			var a := float(cur[j])
			var step := 0.05
			while a < float(lim[j]):
				cur[j] = minf(a + step, float(lim[j]))
				_bend(S + f, JOINTS, palm, cur, float(fit.spread[f]), pn_sk)
				if bool(hits.call(skin.call(ids), n_bar)):
					if step > 0.011:
						step = 0.01
						continue
					break
				a = cur[j]
			cur[j] = a
		# the ring and little fingers a little further round (up to 10 deg at the middle and tip joints), as long as no skin
		# goes into the bar or the tip into the palm: the knuckle row reads as one shut fist, not two loose fingers
		if f == "Ring" or f == "Little":
			var tip_ids: Array = (seg[f] as Array)[2]
			for k in 8:
				var nx := [cur[0], float(cur[1]) + 0.011, float(cur[2]) + 0.011]
				_bend(S + f, JOINTS, palm, nx, float(fit.spread[f]), pn_sk)
				var into := false
				for q in (skin.call(all_ids) as PackedVector3Array):
					into = into or (q - cb).slide(u).length() < r - 0.0002
				for q in (skin.call(tip_ids) as PackedVector3Array):
					into = into or palm_cells.has(Vector3i((q / 0.004).floor()))
				if into:
					break
				cur = nx
		# ...and turned in so the shut finger's tip joint lies over its own knuckle, a tenth of the way to the hand's middle:
		# the knuckles' fan otherwise splays the curled fingers apart (daylight between them). The bar runs along u: the
		# contacts stay.
		var fi := FINGERS.find(f)
		var want := (o - ks[fi]).dot(u) * 0.1
		var sp := float(fit.spread[f])
		for it in 6:
			_bend(S + f, JOINTS, palm, cur, sp, pn_sk)
			var d0 := ((joint.call(f, "Distal") as Vector3) - ks[fi]).dot(u) - want
			_bend(S + f, JOINTS, palm, cur, sp + 0.01, pn_sk)
			var d1 := ((joint.call(f, "Distal") as Vector3) - ks[fi]).dot(u) - want
			if absf(d1 - d0) < 1e-6:
				break
			sp = clampf(sp - d0 * 0.01 / (d1 - d0), -0.5, 0.5)
		fit.spread[f] = sp
		_bend(S + f, JOINTS, palm, cur, sp, pn_sk)
		fit.curl[f] = cur
	# the proof: each part's nearest skin to the bar (m, - = in it)
	for f in FINGERS:
		var gaps := []
		for j in 3:
			var g := INF
			for p in (skin.call((seg[f] as Array)[j]) as PackedVector3Array):
				g = minf(g, (p - cb).slide(u).length() - r)
			gaps.append(g)
		fit.contact[f] = gaps
	# ...and how far round the bar each finger and the palm close it (deg of 360 with skin within 4 mm of the bar: daylight is
	# what is missing)
	fit.wrap = {}
	var c2 := Vector2((cb - o).dot(fd), (cb - o).dot(pn))
	var outs4: Array = cuts.call([0, 1, 2, 3])
	for i in 4:
		var bins := {}
		var sg: PackedVector2Array = outs4[i]
		for k in range(0, sg.size(), 2):
			for t in 9:
				var q := sg[k].lerp(sg[k + 1], float(t) / 8.0)
				if q.distance_to(c2) < r + 0.004:
					bins[int(fposmod((q - c2).angle(), TAU) / TAU * 36.0)] = true
		fit.wrap[FINGERS[i]] = bins.size() * 10
	var cs := PackedVector3Array()
	for k in ks:
		cs.append(cb + u * (k - cb).dot(u))
	fit.c = cs
	fit.u = u
	fit.n = Vector3(pn.x, 0.0, pn.z).normalized()              # the mug stands off the palm's side, past the shut fingers
	fit.r = r
	# the bar's ends, just clear of the index finger's top and the little finger's underside (the arms run level to the mug)
	var hi := -INF
	for p in (skin.call(by["Index"]) as PackedVector3Array):
		hi = maxf(hi, p.y)
	var lo := INF
	for p in (skin.call(by["Little"]) as PackedVector3Array):
		lo = minf(lo, p.y)
	fit.top = cs[0] + u * ((hi + r + 0.0008 - cs[0].y) / u.y)
	fit.bot = cs[3] - u * ((cs[3].y - (lo - r - 0.0008)) / u.y)
	var all := PackedVector3Array()
	for k: String in FINGERS + ["Palm"]:
		all.append_array(skin.call(by[k]) as PackedVector3Array)
	fit.pts = all
	var line := DwarfRig.wad_line(fit)
	if kind == "mug":
		DwarfRig.place_mug(fit)
		line = DwarfRig.handle_line(fit.mc, Vector3.ZERO, fit)
	# the thumb folded over the top: of the folds that stay out of the bar, its arms, the mug and the fingers, the one that
	# brings the pad nearest the handle; failing a touch, the deepest such fold
	var u_sk := (_inv.basis * u).normalized()
	var cells := {}                                # the shut fingers' skin by 3 mm cells: a thumb may lie on them (an eighth of its pad), not sink in
	for f in FINGERS:
		for p in (skin.call(by[f]) as PackedVector3Array):
			cells[Vector3i((p / 0.003).floor())] = true
	var pad: Array = ((seg["Thumb"] as Array)[1] as Array) + ((seg["Thumb"] as Array)[2] as Array)
	var tos: Array[Vector3] = [thumb, (thumb + pn_sk).normalized(), pn_sk, (pn_sk - u_sk).normalized(), (thumb - u_sk).normalized()]
	var best := [INF, 0.0, thumb]                  # [gap, fold, axis]: the nearest; a touch (under 1 mm) goes to the deepest touch
	var deep := [-INF, thumb]
	for to in tos:
		var tt := -1.0                             # (from spread out: at rest the thumb lies where the top arm runs)
		while tt <= 2.4:
			_bend(S + "Thumb", THUMB, to, [THUMB_FIST[0] * tt, THUMB_FIST[1] * tt, THUMB_FIST[2] * tt])
			var tp: PackedVector3Array = skin.call(pad)
			var gap := INF
			var into := 0
			for p in tp:
				for i in line.size() - 1:
					gap = minf(gap, (p - Geometry3D.get_closest_point_to_segment(p, line[i], line[i + 1])).length() - r)
				into += 1 if cells.has(Vector3i((p / 0.003).floor())) else 0
			if gap >= -0.0003 and float(into) <= tp.size() * 0.125 and (kind != "mug" or DwarfRig.mug_clear(fit.mc, fit.hh, tp)):
				var touch := gap < 0.001
				if (touch and (float(best[0]) >= 0.001 or tt > float(best[1]))) or (not touch and gap < float(best[0])):
					best = [gap, tt, to]
				if tt > float(deep[0]):
					deep = [tt, to]
			tt += 0.05
	if float(best[0]) > 0.003 and float(deep[0]) > -INF:
		best = [best[0], deep[0], deep[1]]
	fit.thumb_to = best[2]
	fit.curl["Thumb"] = [THUMB_FIST[0] * float(best[1]), THUMB_FIST[1] * float(best[1]), THUMB_FIST[2] * float(best[1])]
	fit.thumb_gap = best[0]
	_bend(S + "Thumb", THUMB, fit.thumb_to, fit.curl["Thumb"])
	all.append_array(skin.call(by["Thumb"]) as PackedVector3Array)
	fit.pts = all
	return fit


## The hand's bones (`hb` and the finger chains under it) in the body's skeleton space, the hand at `h0`, under their poses.
func _hand_g(hb: int, h0: Transform3D) -> Dictionary:
	var g := {hb: h0}
	var stack := [hb]
	while not stack.is_empty():
		var b: int = stack.pop_back()
		for k in _sk.get_bone_children(b):
			g[k] = (g[b] as Transform3D) * Transform3D(Basis(_sk.get_bone_pose_rotation(k)), _sk.get_bone_pose_position(k))
			stack.append(k)
	return g


func _holder(side: int) -> BoneAttachment3D:
	if _grip[side] == null:
		var at := BoneAttachment3D.new()
		at.name = "GripR" if side == 0 else "GripL"
		_sk.add_child(at)
		at.bone_name = "RightHand" if side == 0 else "LeftHand"
		_grip[side] = at
	return _grip[side]


## The tool of `side` alone, as the rig builds it in the fist (villager_rig.gd _tool), or null for an empty hand.
static func _tool_mesh(rig: Variant, side: int) -> ArrayMesh:
	var kind := String((rig.cfg as Dictionary).get("r" if side == 0 else "l", ""))
	var fz: Variant = rig.get("fist")
	var key := "%s|%d|%s|%.3f|%s|%s|%s" % [kind, side, rig.body, float(rig.k), rig.seated, rig.fit, (fz[side] as Dictionary).get("top", "") if fz is Array else ""]
	if kind != "" and not _tools.has(key):
		var mb: Variant = VMesh.new(1)
		rig._tool(mb, side, kind, Color(0.7, 0.55, 0.45))
		mb.bake_ao()
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, mb.arrays(), [], {}, DwarfLook.material_outdoor(), "tool")
		_tools[key] = im.get_mesh()
	return _tools.get(key)


## The rig's glow part (lantern glass, candle flame, hot iron; null: none) goes on the hand that carries it.
func carry_glow(glow: Node3D, side: int, rest: Transform3D) -> void:
	if glow == null:
		return
	if glow.get_parent() != null:
		glow.get_parent().remove_child(glow)
	_holder(side).add_child(glow)
	glow.transform = _grip_x[side] * rest


## The one clip of the folk's library they use, cleaned as aaa_clips.gd cleans a set (that cleaned all 35 and kept them the whole night).
static func _walk_anim() -> Animation:
	var ps := load(String(AaaClips.Folk.LIBRARY[&"folk"])) as PackedScene
	if ps == null:
		return null
	var inst := ps.instantiate()
	var ap := inst.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var a: Animation = ap.get_animation(&"folk_walk") if ap.has_animation(&"folk_walk") else null
	if a != null:
		AaaClips._keep_proportions(a)
		AaaClips._despike(a)
		a.loop_mode = Animation.LOOP_LINEAR
		AaaClips._close_loop(a)
	inst.free()
	return a


static func _walk_clip() -> Dictionary:
	if _stride.is_empty():
		var a := _walk_anim()
		if a == null:
			_stride = {"anim": null}
			return _stride
		var by_bone := {}
		var pos := -1
		for t in a.get_track_count():
			var bone := String(a.track_get_path(t).get_concatenated_subnames())
			if a.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				by_bone[bone] = t
			elif a.track_get_type(t) == Animation.TYPE_POSITION_3D and bone == "Hips":
				pos = t
		var track := PackedInt32Array()
		for row: Array in CHAIN:
			track.append(int(by_bone.get(String(row[0]), -1)))
		var ref := Vector3.ZERO
		if pos >= 0:
			for i in 16:
				ref += a.position_track_interpolate(pos, a.length * float(i) / 16.0) / 16.0
		var info := AaaClips.clip_info(&"folk", &"walk")
		_stride = {"anim": a, "track": track, "pos": pos, "ref": ref, "length": a.length,
			"metres": float(info.get(&"speed", 1.0)) * a.length / AaaClips.reference_hips(&"folk")}
	return _stride


## The rig's pose onto the body (the rig's skeleton has just updated).
func _carry() -> void:
	if not _rig.visible:
		return
	var cam := _rig.get_viewport().get_camera_3d() if _rig.is_inside_tree() else null
	if cam != null:
		# (the range as it stands: FadeGuard draws the pieces' 60 m out to 72-96)
		var end := shown[0].visibility_range_end if not shown.is_empty() else 0.0
		var far := minf(end + shown[0].visibility_range_end_margin + 2.0, CARRY_FAR) if end > 0.0 else CARRY_FAR
		if cam.global_position.distance_squared_to(_rig.global_position) > far * far:
			return
	for b in _g.size():
		var q := _vsk.get_bone_global_pose(b).basis.get_rotation_quaternion()
		_g[b] = Quaternion(-q.x, q.y, -q.z, q.w)             # (the body stands turned half round under the rig)
	var toes := float(_rig.get(&"toes"))
	var now := Time.get_ticks_msec()
	var dt := minf(0.1, float(now - _ms) * 0.001)
	_ms = now
	_w = move_toward(_w, float(_rig.get(&"walk")), dt * 4.0)
	var w := _w
	var clip: Dictionary = _walk_clip() if w > 0.001 else {}
	var anim: Animation = clip.get("anim")
	var t := 0.0
	var hips_y := (_inv * _vsk.get_bone_global_pose(DwarfRig.B_SPINE).origin)
	if anim == null:
		w = 0.0
	elif _rig.is_inside_tree():
		var p := _rig.global_position
		var step := Vector2(p.x - _at.x, p.z - _at.z).length() if _at != Vector3.INF else 0.0
		_at = p
		if step < 1.0:
			_dist += step
		var stride := float(clip.metres) * hips_y.y * _world       # the ground one cycle covers on these legs
		t = fposmod(_dist / maxf(stride, 0.05), 1.0) * float(clip.length)
	var track: PackedInt32Array = clip.get("track", PackedInt32Array())
	for i in CHAIN.size():
		var row: Array = CHAIN[i]
		var par := int(row[1])
		var vb := int(row[2])
		var kind := int(row[3])
		var b := _bone[i]
		var av: Quaternion
		if vb < 0:
			av = _av[par] * _rest[i]
		elif i == NECK:
			av = _g[DwarfRig.B_CHEST].slerp(_g[DwarfRig.B_HEAD], 0.5) * _pre[i]
		else:
			av = _g[vb] * _pre[i]
			if toes != 0.0 and (i == FOOT_R or i == FOOT_L):
				av = Quaternion(Vector3.RIGHT, toes) * av          # (a seated dwarf's soles do not reach the floor: the feet point)
		_av[i] = av
		var local := ((_av[par] if par >= 0 else _root).inverse() * av).normalized()
		if kind == LIDS:
			var ql := _vsk.get_bone_pose_rotation(DwarfRig.B_LID)
			local = _lid_head * Quaternion(Vector3.LEFT, 2.0 * atan2(ql.x, ql.w) * LID) * _grest(b)
		elif w > 0.001:
			var paf := _af[par] if par >= 0 else _root
			var swing: bool = kind == LEG or kind == TORSO or (kind == ARM_R and bool(_free[0])) or (kind == ARM_L and bool(_free[1]))
			if swing and track[i] >= 0:
				var qc := anim.rotation_track_interpolate(track[i], t)
				# the back keeps the rig's own lean (an old stoop) under the stride; a limb is the stride's
				local = local.slerp((qc * _rest[i].inverse() * local) if kind == TORSO else qc, w)
			elif not swing:
				local = (paf.inverse() * av).normalized()        # held to the rig's turn, whatever the back does
			_af[i] = paf * local
		if b >= 0:
			_sk.set_bone_pose_rotation(b, local)
	var hp := hips_y
	if w > 0.001 and int(clip.pos) >= 0:
		var ref: Vector3 = clip.ref
		hp += (anim.position_track_interpolate(int(clip.pos), t) - ref) * (_hips_rest.y / maxf(ref.y, 0.01)) * w
		hp.y -= _rig.position.y / _world * w                    # (the rig's own gait drop is the stride's to make)
	_sk.set_bone_pose_position(_bone[0], _root_inv * hp)
