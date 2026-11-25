extends RefCounted
## Secondary motion for a modelled body: spring chains on the cloth bones of a UmbralHumanoid model, simulated by a
## SpringBoneSimulator3D (the clips leave those bones at rest; the simulation swings them with the body, a turn drags
## the hem, a stop throws the cloak forward, the lantern's chain swings on its own).
##
## Bone naming (tools/blender/aaa: extra bones come AFTER the profile's): "Cloth_<family>_<k>_<seg>", chain k of a family,
## segments 0.. from the root down ("Cloth_robe_3_0", "Cloth_robe_3_1", "Cloth_robe_3_2"). A chain is found by its root
## (segment 0) and runs to the last consecutive segment. Families set the feel (FAMILIES: stiffness, drag, gravity,
## radius, and which colliders the chain meets); unknown families use the "robe" row.
## Simulated about the hips (CENTER_FROM_BONE), not the world: a lunge or a roll does not fling the hem up.
## No class_name (project rule): const ClothSprings := preload("res://core/anim/cloth_springs.gd")

const FAMILIES := {
	# family: [stiffness, drag, gravity, radius, damping at the root, at the end, colliders]
	"robe": [0.85, 0.7, 2.2, 0.04, 1.0, 0.3, ["Hips", "Spine", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "ground"]],
	"cloak": [0.9, 0.78, 2.4, 0.04, 1.0, 0.25, ["Hips", "Spine", "Chest", "LeftUpperArm", "RightUpperArm", "ground"]],
	"hood": [0.8, 0.7, 1.6, 0.03, 1.0, 0.35, ["Chest", "Head", "ground"]],
	"sleeveL": [0.7, 0.65, 1.8, 0.025, 1.0, 0.3, ["Chest", "Spine", "LeftUpperArm"]],
	"sleeveR": [0.7, 0.65, 1.8, 0.025, 1.0, 0.3, ["Chest", "Spine", "RightUpperArm"]],
	"belt": [0.6, 0.6, 2.6, 0.02, 1.0, 0.5, ["Hips", "Spine", "LeftUpperLeg", "RightUpperLeg"]],
	"lantern": [0.15, 0.35, 6.0, 0.03, 1.0, 1.0, ["Hips", "LeftUpperLeg", "LeftLowerLeg"]],
	# the Hollow One (core/enemy/shade.gd, a six-metre body: attach with size 3.3): its mantle, robe, hood tail and prayer strips
	"mantle": [0.5, 0.5, 2.6, 0.035, 1.0, 0.25, ["Hips", "Spine", "Chest", "ground"]],
	"shroud": [0.55, 0.55, 2.6, 0.03, 1.0, 0.3, ["Hips", "Spine", "ground"]],
	"liripipe": [0.35, 0.45, 3.2, 0.02, 1.0, 0.4, ["Chest", "UpperChest", "Head", "ground"]],
	"strip": [0.3, 0.4, 3.4, 0.012, 1.0, 0.5, ["Chest", "Spine", "Hips"]],
}
## [bone, radius, length (0: a sphere), offset along the bone]: the body the cloth must stay outside of (rig units)
const COLLIDERS := [
	["Hips", 0.13, 0.0, 0.08], ["Spine", 0.12, 0.16, 0.08], ["Chest", 0.14, 0.2, 0.1],
	["LeftUpperLeg", 0.12, 0.34, 0.2], ["RightUpperLeg", 0.12, 0.34, 0.2],
	["LeftLowerLeg", 0.09, 0.34, 0.2], ["RightLowerLeg", 0.09, 0.34, 0.2],
	["LeftUpperArm", 0.08, 0.24, 0.14], ["RightUpperArm", 0.08, 0.24, 0.14], ["Head", 0.11, 0.0, 0.1],
]


## Wire the chains of `sk`. Returns the simulator, or null when the model has no cloth bones. `size` scales the chains'
## radii and the body colliders for a body bigger than the 1.8 m humanoid the rows were tuned on (the Shade: 3.3).
static func attach(sk: Skeleton3D, size := 1.0) -> SpringBoneSimulator3D:
	var chains: Array = []                      # [root bone, end bone, family row]
	for i in sk.get_bone_count():
		var nm := sk.get_bone_name(i)
		if not nm.begins_with("Cloth_") or not nm.ends_with("_0"):
			continue
		var stem := nm.substr(0, nm.length() - 1)             # "Cloth_robe_3_"
		var fam := nm.get_slice("_", 1)
		var last := 0
		while sk.find_bone("%s%d" % [stem, last + 1]) >= 0:
			last += 1
		chains.append([nm, "%s%d" % [stem, last], FAMILIES.get(fam, FAMILIES["robe"])])
	if chains.is_empty():
		return null
	var sb := SpringBoneSimulator3D.new()
	sb.name = "Cloth"
	sk.add_child(sb)
	sb.setting_count = chains.size()
	var hips := sk.find_bone("Hips") >= 0
	for k in chains.size():
		var ch: Array = chains[k]
		var fam: Array = ch[2]
		sb.set_root_bone_name(k, ch[0])
		sb.set_end_bone_name(k, ch[1])
		sb.set_extend_end_bone(k, true)
		sb.set_end_bone_direction(k, SpringBoneSimulator3D.BONE_DIRECTION_FROM_PARENT)
		sb.set_end_bone_length(k, sk.get_bone_rest(sk.find_bone(ch[1])).origin.length())
		sb.set_radius(k, float(fam[3]) * size)
		sb.set_stiffness(k, fam[0])
		sb.set_stiffness_damping_curve(k, _ramp(fam[4], fam[5]))
		sb.set_drag(k, fam[1])
		sb.set_gravity(k, fam[2])
		if hips:
			sb.set_center_from(k, SpringBoneSimulator3D.CENTER_FROM_BONE)
			sb.set_center_bone_name(k, "Hips")
	for c: Array in COLLIDERS:
		if sk.find_bone(c[0]) < 0:
			continue
		var col: SpringBoneCollision3D
		var cr := float(c[1]) * size
		if float(c[2]) > 0.0:
			var cap := SpringBoneCollisionCapsule3D.new()
			cap.set_radius(cr)
			cap.set_height(float(c[2]) * size + 2.0 * cr)
			col = cap
		else:
			var sp := SpringBoneCollisionSphere3D.new()
			sp.set_radius(cr)
			col = sp
		col.name = c[0]
		sb.add_child(col)
		col.set_bone_name(c[0])
		col.set_position_offset(Vector3(0.0, float(c[3]) * size, 0.0))
	var ground := SpringBoneCollisionPlane3D.new()
	ground.name = "ground"
	sb.add_child(ground)
	ground.position.y = -0.03
	for k in chains.size():
		var want: Array = (chains[k][2] as Array)[6]
		var paths: Array[NodePath] = []
		for nm: String in want:
			if sb.has_node(nm):
				paths.append(sb.get_path_to(sb.get_node(nm)))
		sb.set_enable_all_child_collisions(k, false)
		sb.set_collision_count(k, paths.size())
		for i in paths.size():
			sb.set_collision_path(k, i, paths[i])
	return sb


static func _ramp(a: float, b: float) -> Curve:
	var c := Curve.new()
	c.max_value = maxf(1.0, maxf(a, b))
	c.add_point(Vector2(0.0, a))
	c.add_point(Vector2(1.0, b))
	return c


## The weather's wind on the chains (WxState.dir / strength / turbulence: the eased values the wind shader globals carry), plus
## the body's own motion: the cloth streams downwind and trails behind a moving body. Call each frame with the simulator
## from attach; `k` scales the push for the body's size, `vel` is the body's world velocity (m/s), `t` a running clock.
static func blow(sb: SpringBoneSimulator3D, wind_dir: Vector2, strength: float, turbulence: float, vel: Vector3, t: float, k := 1.0) -> void:
	if sb == null:
		return
	var gust := 0.75 + 0.25 * sin(t * 0.9) + 0.15 * turbulence * sin(t * 3.7 + 1.3)
	var w := Vector3(wind_dir.x, 0.0, wind_dir.y) * strength * gust * 2.4 * k
	sb.external_force = w - vel * 0.22 * k
