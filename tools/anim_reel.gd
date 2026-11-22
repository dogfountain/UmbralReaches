extends Node3D
## The wanderer's animations as one captioned reel: idle, walk, sprint, start/stop, turning, jump,
## roll, backstep, vault, every cast, the staff arts and a hit. Locomotion really travels (the camera
## follows), so foot slide and stiffness show. Record with Godot's movie writer:
##   godot --path . --resolution 1280x720 --fixed-fps 30 --write-movie /tmp/reel/reel.avi res://tools/anim_reel.tscn
## then ffmpeg it to mp4. Quits at the end of the list.

## [caption, seconds, kind, arg, camera offset (rig faces -Z), look height]
const CLIPS := [
	["Idle", 5.0, "idle", 0.0, Vector3(0.0, 1.3, -3.6), 1.0],
	["Idle (three-quarter)", 3.0, "idle", 0.0, Vector3(-2.5, 1.3, -2.6), 1.0],
	["Walk (side)", 4.0, "move", 4.5, Vector3(-4.2, 1.1, 0.0), 0.95],
	["Walk (three-quarter)", 3.5, "move", 4.5, Vector3(-2.6, 1.3, -3.0), 0.95],
	["Walk (behind)", 3.0, "move", 4.5, Vector3(0.8, 1.7, 4.0), 1.0],
	["Sprint (side)", 3.5, "move", 7.5, Vector3(-4.6, 1.1, 0.0), 0.95],
	["Sprint (three-quarter)", 3.0, "move", 7.5, Vector3(-2.8, 1.3, -3.2), 0.95],
	["Start, walk, stop", 5.0, "ramp", 4.5, Vector3(-3.4, 1.2, -2.0), 0.95],
	["Turning on the spot", 3.5, "turn", 2.4, Vector3(-2.6, 1.3, -2.8), 1.0],
	["Jump", 3.2, "jump", 0.0, Vector3(-4.0, 1.2, -1.0), 1.1],
	["Roll", 2.2, "move_kind", 0.0, Vector3(-4.0, 1.1, -0.5), 0.8],
	["Backstep", 2.0, "move_kind", 0.0, Vector3(-3.6, 1.1, -1.2), 0.9],
	["Vault", 2.4, "move_kind", 0.0, Vector3(-3.8, 1.2, -0.6), 0.9],
	["Bolt", 2.0, "cast", 0.0, Vector3(-2.4, 1.3, -2.8), 1.1],
	["Lance (charge, throw)", 3.2, "lance", 0.0, Vector3(-2.4, 1.3, -2.8), 1.1],
	["Nova", 2.4, "cast", 0.0, Vector3(-2.6, 1.3, -3.0), 1.1],
	["Ward", 2.4, "cast", 0.0, Vector3(-2.4, 1.3, -2.8), 1.1],
	["Rift step", 2.0, "cast", 0.0, Vector3(-2.6, 1.3, -2.8), 1.1],
	["Tether", 2.2, "cast", 0.0, Vector3(-2.4, 1.3, -2.8), 1.1],
	["Well", 2.4, "cast", 0.0, Vector3(-2.4, 1.3, -2.8), 1.1],
	["Familiar", 2.2, "cast", 0.0, Vector3(-2.4, 1.3, -2.8), 1.1],
	["Greet", 2.0, "cast", 0.0, Vector3(-1.6, 1.4, -3.0), 1.2],
	["Staff strike 1", 1.6, "cast", 0.0, Vector3(-2.6, 1.3, -2.6), 1.0],
	["Staff strike 2", 1.6, "cast", 0.0, Vector3(-2.6, 1.3, -2.6), 1.0],
	["Staff strike 3", 1.8, "cast", 0.0, Vector3(-2.6, 1.3, -2.6), 1.0],
	["Heavy strike", 2.0, "cast", 0.0, Vector3(-2.6, 1.3, -2.6), 1.0],
	["Parry", 1.8, "cast", 0.0, Vector3(-2.6, 1.3, -2.6), 1.0],
	["Hit reaction", 2.0, "hurt", 0.0, Vector3(-2.4, 1.3, -2.8), 1.1],
]
const CAST_KIND := {"Bolt": &"bolt", "Nova": &"nova", "Ward": &"ward", "Rift step": &"step", "Tether": &"tether",
	"Well": &"well", "Familiar": &"familiar", "Greet": &"greet", "Staff strike 1": &"strike_a",
	"Staff strike 2": &"strike_b", "Staff strike 3": &"strike_c", "Heavy strike": &"heavy", "Parry": &"parry"}
const MOVE_KIND := {"Roll": [&"roll", 0.7], "Backstep": [&"hop", 0.45], "Vault": [&"vault", 0.8]}
const LEAD := 0.5          # seconds of idle before an action fires

var rig: CharacterRig
var cam: Camera3D
var label: Label
var i := -1
var t := 0.0
var fired := false
var vy := 0.0
var air := false
var clock := 0.0                 ## seconds since the reel began (the log names each clip's start)


func _ready() -> void:
	Travel._busy = true                    # never write the save
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.26, 0.27, 0.3)
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.6, 0.65)
	e.ambient_light_energy = 0.55
	we.environment = e
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(-0.6, 0.7, 0)
	key.light_energy = 1.4
	key.light_color = Color(1, 0.98, 0.95)
	key.shadow_enabled = true
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(-0.3, -2.4, 0)
	fill.light_energy = 0.55
	add_child(fill)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	ground.mesh = pm
	# a plain dark floor with a faint 1 m grid: enough to read travel and foot slide, nothing to distract
	var im := Image.create(256, 256, true, Image.FORMAT_RGB8)
	im.fill(Color(0.16, 0.155, 0.15))
	for k in 256:
		for w in 3:
			im.set_pixel(k, w, Color(0.25, 0.24, 0.22))
			im.set_pixel(w, k, Color(0.25, 0.24, 0.22))
	im.generate_mipmaps()
	var gm := StandardMaterial3D.new()
	gm.albedo_texture = ImageTexture.create_from_image(im)
	gm.uv1_triplanar = true
	gm.uv1_scale = Vector3.ONE
	gm.roughness = 0.95
	gm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	ground.material_override = gm
	add_child(ground)
	rig = (load("res://core/player/character_rig.gd") as GDScript).new() as CharacterRig
	rig.name = "Wanderer"
	rig.driven = true
	add_child(rig)
	cam = Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	cam.current = true
	var cl := CanvasLayer.new()
	add_child(cl)
	label = Label.new()
	label.position = Vector2(36, 26)
	label.add_theme_font_size_override("font_size", 34)
	label.add_theme_color_override("font_color", Color(0.96, 0.92, 0.84))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("outline_size", 8)
	cl.add_child(label)
	_next()


func _next() -> void:
	i += 1
	if i >= CLIPS.size():
		print("ANIM REEL done")
		get_tree().quit()
		return
	print("ANIM REEL clip %.2f %s" % [clock, CLIPS[i][0]])
	t = 0.0
	fired = false
	air = false
	rig.rotation.y = 0.0
	rig.charge = 0.0
	label.text = "%s" % CLIPS[i][0]


func _physics_process(delta: float) -> void:
	if i >= CLIPS.size():
		return
	var c: Array = CLIPS[i]
	var kind: String = c[2]
	var arg: float = c[3]
	t += delta
	clock += delta
	var speed := 0.0
	var on_floor := true
	match kind:
		"move":
			speed = arg * smoothstep(0.0, 0.6, t)
		"ramp":
			speed = arg * smoothstep(0.6, 1.6, t) * (1.0 - smoothstep(3.2, 4.0, t))
		"turn":
			if t > LEAD:
				rig.rotation.y += arg * delta
		"jump":
			if not air and (absf(t - LEAD) < delta * 0.5 or absf(t - 1.9) < delta * 0.5):
				rig.jump_start()
				air = true
				vy = 5.2
			if air:
				vy -= 14.0 * delta
				rig.position.y += vy * delta
				on_floor = false
				if rig.position.y <= 0.0:
					rig.position.y = 0.0
					air = false
					on_floor = true
		"move_kind":
			if not fired and t >= LEAD:
				var m: Array = MOVE_KIND[c[0]]
				rig.play_move(m[0], m[1])
				fired = true
		"cast":
			if not fired and t >= LEAD:
				rig.cast()
				rig.cast_pose(CAST_KIND[c[0]])
				fired = true
		"lance":
			if t >= LEAD and t < LEAD + 1.2:
				rig.charge = clampf((t - LEAD) / 1.0, 0.0, 1.0)
			elif not fired and t >= LEAD + 1.2:
				rig.charge = 0.0
				rig.cast()
				rig.cast_pose(&"lance")
				fired = true
		"hurt":
			if not fired and t >= LEAD:
				rig.hurt_react(rig.global_position + Vector3(0.6, 1.0, -2.0), 25.0)
				fired = true
	var vel := Vector3(0, vy if not on_floor else 0.0, -speed)
	rig.position.z -= speed * delta
	rig.animate(vel, on_floor, delta)
	if t >= float(c[1]):
		_next()


func _process(_d: float) -> void:
	if i >= CLIPS.size():
		return
	var c: Array = CLIPS[i]
	var base := Vector3(rig.position.x, 0.0, rig.position.z)
	var off: Vector3 = c[4]
	if c[2] == "idle" and c[0] == "Idle":
		off = off.rotated(Vector3.UP, -t * 0.32)      # a slow walk round the idle
	cam.global_position = base + off
	cam.look_at(base + Vector3(0, float(c[5]), 0))
