extends Node
## Planted-foot slide of the walking bodies (the horse's is zz/horse_slide_test): each gait clip is stepped on its
## model, and the speed at which a planted foot passes back under the body is set against the ground speed the rig
## plays that gait at. Apart, the feet skate. World-free.
##   godot --headless --path . res://zz/foot_slide_test.tscn
const AaaClips := preload("res://core/enemy/aaa_clips.gd")
const BODIES := [["res://art/models/aaa/wretch.glb", &"shambler"], ["res://art/models/aaa/ossuant.glb", &"soldier"]]
const LIMIT := 0.25                  ## share of the gait's speed the planted foot may be out by
const DOWN := 0.03                   ## m over its lowest (reference body) at which a foot is down
const N := 120

var bad := 0


func _ready() -> void:
	for b: Array in BODIES:
		_body(String(b[0]), b[1])
	print("foot_slide_test: ", "FAIL %d" % bad if bad > 0 else "PASS")
	get_tree().quit(1 if bad > 0 else 0)


func _body(path: String, archetype: StringName) -> void:
	var model := (load(path) as PackedScene).instantiate() as Node3D
	add_child(model)
	var found := model.find_children("*", "Skeleton3D", true, false)
	var rows := AaaClips.gaits(archetype)
	if found.is_empty() or rows.is_empty():
		bad += 1
		print("SLIDE FAIL %s: no skeleton or no gaits" % path)
		return
	var sk := found[0] as Skeleton3D
	var feet := [sk.find_bone("LeftToes"), sk.find_bone("RightToes")]
	var hips := sk.find_bone("Hips")
	if feet.has(-1) or hips < 0:
		bad += 1
		print("SLIDE FAIL %s: no toe or hip bones" % path)
		return
	var k := maxf(sk.get_bone_global_rest(hips).origin.y, 0.3) / AaaClips.REFERENCE_HIPS      # as ClipRig._set_gaits
	var ap := AaaClips.install(model, archetype)
	for g: Array in rows:
		var nm: StringName = g[0]
		var want := float(g[1]) * k
		var got := _planted_speed(ap, sk, nm, feet, DOWN * k)
		var off := absf(got - want) / maxf(want, 0.01)
		var line := "%-8s %-7s plays at %.2f m/s, planted foot passes at %.2f (%.0f%% out)" % [archetype, nm, want, got, off * 100.0]
		if off > LIMIT:
			bad += 1
			line += " FAIL"
		print("SLIDE ", line)


## The mean flat speed of each foot over the samples in which it is down (at the toes: a sprinter never sets the heel down).
func _planted_speed(ap: AnimationPlayer, sk: Skeleton3D, clip: StringName, feet: Array, down: float) -> float:
	var dur := ap.get_animation(clip).length
	var at: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	ap.play(clip)
	for i in N:
		ap.seek(dur * float(i) / N, true)
		for f in 2:
			at[f].append((sk.global_transform * sk.get_bone_global_pose(int(feet[f]))).origin)
	var sum := 0.0
	var n := 0
	for f in 2:
		var low := INF
		for p in at[f]:
			low = minf(low, p.y)
		for i in N:
			var a := at[f][i]
			var b := at[f][(i + 1) % N]
			if a.y < low + down and b.y < low + down:
				sum += Vector2(b.x - a.x, b.z - a.z).length() / (dur / N)
				n += 1
	return sum / maxi(n, 1)
