extends Node3D
## Headless check of an AAA boss's spring cloth: build it, play idle (or --clip=<name>) for a few seconds, and print how far
## each Cloth_ chain's end has swung from where the clip alone puts it (a chain that flips or is shoved into the body shows
## as a large angle). Never writes the save.
##   godot --headless --path . res://zz/boss_aaa_springs.tscn -- --kind=bone_abbot [--clip=walk]
const Studio := preload("res://zz/combat_studio.gd")
var kind := "bone_abbot"
var clip := ""
var cur: Enemy
var t := 0.0
var sk: Skeleton3D
var sb: SpringBoneSimulator3D


func _ready() -> void:
	Travel._busy = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kind="):
			kind = a.trim_prefix("--kind=")
		elif a.begins_with("--clip="):
			clip = a.trim_prefix("--clip=")
	if not Studio.KINDS.has(kind):
		push_error("boss_aaa_springs: no kind %s" % kind)
		get_tree().quit(1)
		return
	cur = (load(Studio.KINDS[kind]) as GDScript).new() as Enemy
	add_child(cur)
	cur.sleep()
	for n in cur.find_children("*", "Skeleton3D", true, false):
		sk = n as Skeleton3D
		sk.process_mode = Node.PROCESS_MODE_ALWAYS
	for n in cur.find_children("*", "SpringBoneSimulator3D", true, false):
		sb = n as SpringBoneSimulator3D
	print("SPRINGS kind=%s chains=%d" % [kind, sb.setting_count if sb else 0])
	if clip != "":
		cur._rig.call("boss_move", StringName(clip), 0.0)


func _process(d: float) -> void:
	t += d
	var v := Vector3.ZERO
	if clip == "walk":
		v = -cur.global_basis.z * cur.walk_speed * 0.5
	cur._rig.animate(v, true, d)
	if sb == null or cur == null:
		print("SPRINGS none")
		get_tree().quit(1 if cur == null else 0)
		return
	if t < 3.0:
		return
	var worst := []
	for k in sb.setting_count:
		var end := sk.find_bone(sb.get_end_bone_name(k))
		var root := sk.find_bone(sb.get_root_bone_name(k))
		if end < 0 or root < 0:
			continue
		var posed := sk.get_bone_global_pose(end).origin - sk.get_bone_global_pose(root).origin
		var rest := sk.get_bone_global_rest(end).origin - sk.get_bone_global_rest(root).origin
		var ang := rad_to_deg(posed.angle_to(sk.get_bone_global_pose(sk.get_bone_parent(root)).basis * (sk.get_bone_global_rest(sk.get_bone_parent(root)).basis.inverse() * rest)))
		worst.append([ang, sb.get_root_bone_name(k)])
	worst.sort()
	worst.reverse()
	for w in worst.slice(0, 8):
		print("SPRINGS %6.1f deg  %s" % [w[0], w[1]])
	get_tree().quit()
