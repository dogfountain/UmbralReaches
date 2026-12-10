extends RefCounted
## A shared-library body stands on the ground whatever its Root bone's offset. The importer scales the library's pelvis keys by the
## skeleton's motion_scale (the pelvis's height in the SKELETON's frame), but a key lands in the pelvis's LOCAL frame, one Root
## bone up: a model whose Root bone sits 0.121 m below the floor mark (the Gaunt, whose legs are half as long again as the
## library's) had its pelvis dropped 0.12 m too far by every clip, its soles 0.11 m under the floor in idle and walk (10 Dec
## critic round 2, S1-3); the Spitter's Root sits 0.023 m above and it floated. The pelvis's local position is shifted by the
## Root's offset, so the key means what the library meant: a share of the body's own pelvis height above the floor.
## No class_name (project rule): const AaaStance := preload("res://core/enemy/aaa_stance.gd")

const AaaClips := preload("res://core/enemy/aaa_clips.gd")


## The pelvis bone and its Root offset in `sk`, or {} when `archetype` is not one of the shared library's (the wanderer's and the
## folk's clips are baked on their own skeletons and already fit).
static func fit(sk: Skeleton3D, archetype: StringName) -> Dictionary:
	if not AaaClips.Data.CLIPS.has(archetype) or AaaClips.Own.CLIPS.has(archetype):
		return {}
	var hips := sk.find_bone("Hips")
	if hips < 0:
		return {}
	return {"bone": hips, "off": sk.get_bone_rest(hips).origin - sk.get_bone_global_rest(hips).origin}


## After the clip has posed the skeleton: the pelvis's position moved by the Root's offset.
static func plant(sk: Skeleton3D, st: Dictionary) -> void:
	sk.set_bone_pose_position(st.bone, sk.get_bone_pose_position(st.bone) + (st.off as Vector3))
