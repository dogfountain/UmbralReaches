class_name SpitOrb
extends Area3D
## Spitter projectile. Slow on purpose (read it, sidestep it, shadowstep through it, or shoot it
## down). Teal so it survives the grade: grade.gdshader protects the 155-200 deg band, and violet
## is the player's colour, warm is safe light.

const Blows := preload("res://core/world/reactive/blows.gd")
const SPEED := 9.0
const LIFE := 3.4
const SAG := 1.2              ## m/s² of droop so long shots arc a little
const TEAL := Color(0.25, 1.7, 1.15)

static var _looks := {}        ## colour -> its [core, shell, flare] meshes
static var _shape: SphereShape3D

var velocity := Vector3.ZERO
var gloom := 10.0
var at_ward := false          ## spat at an escort walker / defend ward: it wounds the WardTarget it reaches
var dim := false              ## a volley's side orbs: a quiet light, none in the fog
var tint := TEAL              ## the colour it burns in (a boss's volley wears the boss's: BossKit.HOLY)
var _age := 0.0
var _dead := false
var _skipped := false         ## it entered you while you were evading: it wounds when the roll ends, once
var _light: OmniLight3D
var _body: Node3D


static func launch(host: Node, from: Vector3, dir: Vector3, gloom_amount: float, dim := false, tint := TEAL) -> SpitOrb:
	if host == null:
		return null
	var orb := SpitOrb.new()
	orb.gloom = gloom_amount
	orb.dim = dim
	orb.tint = tint
	orb.velocity = dir.normalized() * SPEED
	host.add_child(orb)
	orb.global_position = from
	return orb


func _ready() -> void:
	add_to_group(Groups.ENEMY_SHOT)
	collision_layer = Layers.HURTBOX            # player bolts and Nova can find and pop it
	collision_mask = Layers.WORLD | Layers.PLAYER | Layers.PROPS
	monitoring = true
	monitorable = true
	var look := _look(tint)
	var cs := CollisionShape3D.new()
	cs.shape = _shape
	add_child(cs)
	_body = Node3D.new()
	add_child(_body)
	for m: Mesh in look:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body.add_child(mi)
	_light = Vfx.carry(self, tint, 1.3, 3.2, dim)
	body_entered.connect(_on_body)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	_age += delta
	if _age >= LIFE:
		pop()
		return
	velocity.y -= SAG * delta
	if _skipped:
		for b in get_overlapping_bodies():
			if b is Player and not (b as Player).is_evading():
				_on_body(b)
				return
	if at_ward and _hit_ward():
		return
	var from := global_position
	var to := from + velocity * delta
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD | Layers.PLAYER | Layers.PROPS)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)    # a hitch cannot carry it through a body
	if not hit.is_empty():
		global_position = hit.position
		_on_body(hit.collider as Node)
		if _dead:
			return
		to = global_position + velocity * delta * 0.02
	global_position = to
	Blows.crossing(from, to, 0.45)
	var w := 1.0 + sin(_age * 22.0) * 0.12
	_body.scale = Vector3(w, 2.0 - w, w)


func _on_body(b: Node) -> void:
	if _dead or b is Enemy:
		return
	if b is Player:
		var p := b as Player
		if p.is_evading():
			_skipped = true
			return                   # stepped through it
		p.take_wound(gloom, global_position - velocity.normalized() * 3.0)
	pop()


## A WardTarget within a body's reach of the orb takes it (the orb is spent).
func _hit_ward() -> bool:
	for n: Node in get_tree().get_nodes_in_group(Groups.WARD_TARGET):
		var w := n as WardTarget
		if w == null or not w.threat_alive():
			continue
		var d := w.global_position - global_position
		if absf(d.y + 1.0) < 1.6 and Vector2(d.x, d.z).length() < 0.8:
			w.threat_hit(gloom * WardTarget.SPIT, self)
			pop()
			return true
	return false


## Anything with take_hit can be shot down: a bolt's proximity fuse finds it on the HURTBOX layer.
func take_hit(_dmg: float, _from: Node = null) -> void:
	pop()


func pop() -> void:
	if _dead:
		return
	_dead = true
	set_deferred("monitoring", false)
	Vfx.burst(global_position, tint, {"count": 22, "life": 0.45, "speed": Vector2(1.5, 4.0), "size": 0.045, "gravity": -7.0, "trail": 0.06})
	Vfx.burst(global_position, Color(tint.r * 0.14, tint.g * 0.14, tint.b * 0.14, 0.7), {"count": 8, "life": 0.6, "speed": Vector2(0.3, 1.0), "size": 0.25, "gravity": -1.0, "additive": false})
	remove_from_group(Groups.ENEMY_SHOT)
	Vfx.light(global_position, tint, 1.8, 3.5, 0.2, 1)         # the burst, in the orb's own colour
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_body, "scale", Vector3.ONE * 2.4, 0.16).set_ease(Tween.EASE_OUT)
	_light.set_process(false)
	tw.tween_property(_light, "light_energy", 0.0, 0.2)
	tw.chain().tween_callback(queue_free)


static func _look(col: Color) -> Array:
	if _shape == null:
		_shape = SphereShape3D.new()
		_shape.radius = 0.24
	if _looks.has(col):
		return _looks[col]
	var core := SphereMesh.new()
	core.radius = 0.12
	core.height = 0.24
	core.radial_segments = 10
	core.rings = 6
	core.material = ProcMesh.glow_mat(col)
	var shell := SphereMesh.new()
	shell.radius = 0.22
	shell.height = 0.44
	shell.radial_segments = 10
	shell.rings = 6
	var skin := ProcMesh.glow_mat(Color(col.r * 0.36, col.g * 0.36, col.b * 0.36, 0.4))
	skin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shell.material = skin
	var flare := QuadMesh.new()
	flare.size = Vector2(0.7, 0.7)
	var fmat := ShaderMaterial.new()
	fmat.shader = preload("res://world/flare.gdshader")
	fmat.set_shader_parameter("color", Color(col.r * 1.13, col.g * 1.13, col.b * 1.13))
	flare.material = fmat
	_looks[col] = [core, shell, flare]
	return _looks[col]
