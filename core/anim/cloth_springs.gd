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

const ClothCollide := preload("res://core/anim/cloth_collide.gd")
const RobeCover := preload("res://core/anim/robe_cover.gd")
const ClothBody := preload("res://core/anim/cloth_body.gd")
const RobeSim := preload("res://core/anim/robe_sim.gd")
const BACK_WEIGHT := 1.45                   ## the robe's back chains' gravity against the family's (the model faces +z)

const FAMILIES := {
	# family: [stiffness, drag, gravity, radius, damping at the root, at the end, colliders]
	# (28 Nov: the cloak 0.9 / 0.78 and the sleeves 0.7 / 0.65 hung nearly still in a gale beside the skirt's new billow: freer)
	"robe": [0.6, 0.7, 2.2, 0.04, 1.0, 0.25, ["Hips", "Spine", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "ground"]],
	"cloak": [0.7, 0.6, 2.4, 0.04, 1.0, 0.25, ["Hips", "Spine", "Chest", "LeftUpperArm", "RightUpperArm", "ground"]],
	"hood": [1.6, 0.85, 2.4, 0.03, 1.0, 0.7, ["Chest", "Head", "ground"]],     # (stiff, damped to the tip: it flicked up into a bulge at the crown at a sprint and on landings; ClothBody also limits its turn)
	"sleeveL": [0.6, 0.5, 1.8, 0.025, 1.0, 0.3, ["Chest", "Spine", "LeftUpperArm"]],
	"sleeveR": [0.6, 0.5, 1.8, 0.025, 1.0, 0.3, ["Chest", "Spine", "RightUpperArm"]],
	"belt": [0.6, 0.6, 2.6, 0.02, 1.0, 0.5, ["Hips", "Spine", "LeftUpperLeg", "RightUpperLeg"]],
	"lantern": [0.15, 0.35, 6.0, 0.03, 1.0, 1.0, ["Hips", "LeftUpperLeg", "LeftLowerLeg", "ground"]],     # (the ground: down on a knee it is set on it, not through it)
	# the Hollow One (core/enemy/shade.gd, a six-metre body: attach with size 3.3): its mantle, robe, hood tail and prayer strips
	"mantle": [0.5, 0.5, 2.6, 0.035, 1.0, 0.25, ["Hips", "Spine", "Chest", "ground"]],
	"shroud": [0.55, 0.55, 2.6, 0.03, 1.0, 0.3, ["Hips", "Spine", "ground"]],
	"liripipe": [0.35, 0.45, 3.2, 0.02, 1.0, 0.4, ["Chest", "UpperChest", "Head", "ground"]],
	"strip": [0.3, 0.4, 3.4, 0.012, 1.0, 0.5, ["Chest", "Spine", "Hips"]],
}
## Which chains each level of detail keeps: family -> step (a chain k is kept when k % step == 0; 99 keeps only chain 0). The dropped chains stay at
## their rest pose, so the hem panels between the kept ones simply hang: at 20-30 m nobody sees the difference, and the simulation costs a third
## (lod 1: 17 of 21 chains on the wanderer, lod 2: 9).
const LOD_STEP: Array[Dictionary] = [{}, {"robe": 2, "cloak": 2, "belt": 99}, {"robe": 4, "cloak": 3, "belt": 99}]


## Rebuild the cloth for another level of detail (frees the old simulator and collider modifier first; nothing accumulates).
static func set_lod(sk: Skeleton3D, lod: int) -> SpringBoneSimulator3D:
	for nm in ["Cloth", "ClothCollide", "RobeCover", "ClothBody"]:
		var old := sk.get_node_or_null(nm)
		if old != null:
			sk.remove_child(old)
			old.free()
	return attach(sk, 1.0, lod)


## Wire the chains of `sk`. Returns the simulator, or null when the model has no cloth bones. `size` scales the chains'
## radii and the body colliders for a body bigger than the 1.8 m humanoid the rows were tuned on (the Shade: 3.3); `lod` thins
## the chains (set_lod).
static func attach(sk: Skeleton3D, size := 1.0, lod: int = 0) -> SpringBoneSimulator3D:
	var chains: Array = []                      # [root bone, end bone, family row]
	# a skeleton whose owner asked for the robe as real cloth (meta "robe_sim": the coat's mesh name, core/player/wanderer_look.gd):
	# its robe chains are left at rest on the hips and core/anim/robe_sim.gd draws the skirt instead (no RobeCover)
	var robe_sim: bool = sk.has_meta(&"robe_sim")
	for i in sk.get_bone_count():
		var nm := sk.get_bone_name(i)
		if not nm.begins_with("Cloth_") or not nm.ends_with("_0"):
			continue
		var stem := nm.substr(0, nm.length() - 1)             # "Cloth_robe_3_"
		var fam := nm.get_slice("_", 1)
		if robe_sim and fam == "robe":
			continue
		var step: int = (LOD_STEP[clampi(lod, 0, LOD_STEP.size() - 1)] as Dictionary).get(fam, 1)
		if int(nm.get_slice("_", 2)) % step != 0:
			continue
		var last := 0
		while sk.find_bone("%s%d" % [stem, last + 1]) >= 0:
			last += 1
		if last == 0:                       # a one-bone chain has nothing to swing (the Anchoress's lantern): the ramp sampled 0/0 and the engine warned "Offset is non-finite"
			continue
		chains.append([nm, "%s%d" % [stem, last], FAMILIES.get(fam, FAMILIES["robe"])])
	if chains.is_empty():
		return null
	var sb := SpringBoneSimulator3D.new()
	sb.name = "Cloth"
	sk.add_child(sb)
	sb.setting_count = chains.size()
	var g0 := PackedFloat32Array()              # each chain's own gravity and drag (weather() scales them for a soaked cloth)
	var d0 := PackedFloat32Array()
	var hb := sk.find_bone("Hips")
	for ch in chains:
		var g := float((ch[2] as Array)[2])
		# the robe's back hangs heavier (Luke, 25 Nov: the boot peeked under the back hem at push-off): its hem stays down over a
		# heel instead of flaring off it in every walk; the front and sides keep the family's weight
		if String(ch[0]).begins_with("Cloth_robe") and hb >= 0:
			var r0 := sk.get_bone_global_rest(sk.find_bone(ch[0])).origin - sk.get_bone_global_rest(hb).origin
			g *= lerpf(1.0, BACK_WEIGHT, smoothstep(0.2, 0.9, -r0.z / maxf(Vector2(r0.x, r0.z).length(), 0.001)))
		g0.append(g)
		d0.append(float((ch[2] as Array)[1]))
	sb.set_meta(&"g0", g0)
	sb.set_meta(&"d0", d0)
	sb.set_meta(&"soak", 0.0)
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
		sb.set_gravity(k, g0[k])
		if hips:
			sb.set_center_from(k, SpringBoneSimulator3D.CENTER_FROM_BONE)
			sb.set_center_bone_name(k, "Hips")
	# every collider, the floor included, is soft (core/anim/cloth_collide.gd, sized to this skeleton): the engine's hard projection popped
	var soft: Array = []
	for k in chains.size():
		var want: Array = (chains[k][2] as Array)[6]
		sb.set_enable_all_child_collisions(k, false)
		sb.set_collision_count(k, 0)
		var names: Array = []
		var bi := sk.find_bone(chains[k][0])
		var last := sk.find_bone(chains[k][1])
		while bi >= 0:
			names.append(sk.get_bone_name(bi))
			if bi == last:
				break
			bi = _next(sk, bi)
		soft.append([names, float((chains[k][2] as Array)[3]) * 0.6 * size, want])
	var cc := ClothCollide.new()
	cc.name = "ClothCollide"
	sk.add_child(cc)                              # after the simulator: it runs after it
	cc.setup(sk, ClothCollide.body_colliders(sk), soft)
	if robe_sim:
		# the skirt as cloth (core/anim/robe_sim.gd): built once per skeleton, kept through level-of-detail switches (set_lod
		# frees the springs' nodes, not this: its particles would snap back to the cut)
		if sk.get_node_or_null(^"RobeSim") == null:
			var rs := RobeSim.new()
			var coats: Array = []
			var coat := String(sk.get_meta(&"robe_sim"))
			for suffix in ["", "_LOD1", "_LOD2"]:
				var mi := sk.get_node_or_null(NodePath(coat + suffix)) as MeshInstance3D
				if mi != null:
					coats.append(mi)
			rs.name = "RobeSim"
			if rs.setup(sk, coats, sk.get_meta(&"cloth_push_mats", [])):
				sk.add_child(rs)
			else:
				rs.free()
	else:
		var rc := RobeCover.new()        # a long robe kept over the legs, after both (core/anim/robe_cover.gd)
		if rc.setup(sk):
			rc.name = "RobeCover"
			sk.add_child(rc)
		else:
			rc.free()
	# last: the body made solid to the cloth, per drawn vertex on the GPU (core/anim/cloth_body.gd; only where the model's owner
	# gave it pushable materials: the wanderer's, core/player/wanderer_look.gd)
	var body := ClothBody.new()
	if body.setup(sk):
		body.name = "ClothBody"
		sk.add_child(body)
	else:
		body.free()
	return sb


## The next bone down a chain: the bone whose name continues the chain's numbering ("Cloth_robe_3_0" -> "Cloth_robe_3_1").
static func _next(sk: Skeleton3D, bi: int) -> int:
	var nm := sk.get_bone_name(bi)
	var stem := nm.substr(0, nm.rfind("_") + 1)
	return sk.find_bone("%s%d" % [stem, int(nm.substr(nm.rfind("_") + 1)) + 1])


static func _ramp(a: float, b: float) -> Curve:
	var c := Curve.new()
	c.max_value = maxf(1.0, maxf(a, b))
	c.add_point(Vector2(0.0, a))
	c.add_point(Vector2(1.0, b))
	return c


## The weather on the chains, for a body that composes its own push (WandererClips): `force` is the world push (wind, gusts,
## flutter, the body's own travel and changes of speed), turned into the skeleton's space; `soak` (0..1) makes soaked cloth
## heavier and slower (gravity up to x1.7, drag up): it hangs, clings and stops fluttering. Gravity and drag are rewritten only
## when the soak has moved.
static func weather(sb: SpringBoneSimulator3D, force: Vector3, soak: float) -> void:
	if sb == null:
		return
	var sk := sb.get_skeleton()
	sb.external_force = sk.global_basis.orthonormalized().inverse() * force if sk != null else force
	if not sb.has_meta(&"g0") or absf(float(sb.get_meta(&"soak", 0.0)) - soak) < 0.01:
		return
	sb.set_meta(&"soak", soak)
	var g0: PackedFloat32Array = sb.get_meta(&"g0")
	var d0: PackedFloat32Array = sb.get_meta(&"d0")
	for k in mini(sb.setting_count, g0.size()):
		sb.set_gravity(k, g0[k] * (1.0 + 0.7 * soak))
		sb.set_drag(k, minf(d0[k] + 0.18 * soak, 0.95))


## The weather's wind on the chains (WxState.dir / strength / turbulence: the eased values the wind shader globals carry), plus
## the body's own motion: the cloth streams downwind and trails behind a moving body. Call each frame with the simulator
## from attach; `k` scales the push for the body's size, `vel` is the body's world velocity (m/s), `t` a running clock, `acc`
## the body's world acceleration (m/s2): the chains are simulated about the hips, so a stop does not swing them on by itself;
## the push against the change of speed does (a stop throws the hem and the lantern forward, a start trails them).
## `drag` is how much of the body's speed the chains feel as a head wind. The simulator takes the force in the skeleton's own
## space (a model turned round in its rig had its hem pushed forward by a walk): it is turned there from the world.
static func blow(sb: SpringBoneSimulator3D, wind_dir: Vector2, strength: float, turbulence: float, vel: Vector3, t: float, k := 1.0,
		acc := Vector3.ZERO, drag := 0.22) -> void:
	if sb == null:
		return
	var gust := 0.75 + 0.25 * sin(t * 0.9) + 0.15 * turbulence * sin(t * 3.7 + 1.3)
	var w := Vector3(wind_dir.x, 0.0, wind_dir.y) * strength * gust * 2.4 * k
	var f := w - vel * drag * k - acc * 0.03 * k
	var sk := sb.get_skeleton()
	sb.external_force = sk.global_basis.orthonormalized().inverse() * f if sk != null else f
