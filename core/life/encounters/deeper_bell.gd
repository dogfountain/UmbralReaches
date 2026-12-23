extends Interactable
const BossThemes := preload("res://core/life/wildlife/boss_themes.gd")
## Encounters: the Bell of the Deeper Night. It stands silent until the Ascended Warden falls (the
## sky stops turning; "somewhere above the Crowns, a bell rings once"). Then [E] reads what ringing
## it means; [E] again within a few seconds rings it: the Deeper Night (NG+) begins -- the three
## who hold the valley rise again, the hollowed come back harder, the elites return Umbral.
## A black frame and a cracked iron bell stood in it mouth up, one merged mesh; a cold glint in its mouth while it waits.

var director: Node
var _armed_until := 0.0
var _glow: MeshInstance3D

static var _mesh: ArrayMesh
static var _mat: StandardMaterial3D
static var _glow_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group(Groups.INTERACTABLE)
	set_meta("site", "enc_bell")
	var mi := MeshInstance3D.new()
	mi.name = "Bell"
	mi.mesh = _build_mesh()
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.55
		_mat.metallic = 0.35
	mi.material_override = _mat
	add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	for sx: float in [-0.95, 0.95]:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.22, 2.9, 0.22)
		cs.shape = bs
		cs.position = Vector3(sx, 1.45, 0)
		body.add_child(cs)
	add_child(body)
	_glow = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.5, 0.5)
	_glow.mesh = q
	if _glow_mat == null:
		_glow_mat = StandardMaterial3D.new()
		_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_glow_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_glow_mat.albedo_texture = Vfx.dot()
		_glow_mat.albedo_color = Color(0.5, 0.8, 1.6)
	_glow.material_override = _glow_mat
	_glow.position = Vector3(0, 1.85, 0)
	_glow.visibility_range_end = 40.0
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glow)


func awake() -> bool:
	return Travel.bosses_slain.has("ascended_warden")


## The last mug is the keeper's to pour first: the bell rings only once he has been told.
func told() -> bool:
	var fl: Variant = Travel.story.get("flags", {})
	return fl is Dictionary and bool((fl as Dictionary).get("ending_told", false))


func can_interact() -> bool:
	return director != null


func interact_text() -> String:
	var key := Interactable.prompt_key()
	if not awake():
		return "[%s]  Touch the silent bell" % key
	if told() and Time.get_ticks_msec() * 0.001 < _armed_until:
		return "[%s]  Ring it: begin the Deeper Night" % key
	return "[%s]  The bell of the Deeper Night" % key


func interact_feel() -> StringName:
	return &"cast"


func interact(_by: Node) -> void:
	if director == null:
		return
	if not awake() or not told():
		_armed_until = 0.0
		director.call("bell_note", self, awake())
		return
	var now := Time.get_ticks_msec() * 0.001
	if now < _armed_until:
		_armed_until = 0.0
		# its own strike (the ending's great bell, cracked and mouth-up): not the ward chime
		var a := AudioStreamPlayer.new()
		a.name = "DeeperBell"
		a.stream = BossThemes.great_bell()
		a.pitch_scale = 0.82
		a.volume_db = -2.0
		a.bus = &"Music" if AudioServer.get_bus_index("Music") >= 0 else &"Master"
		a.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(a)
		a.finished.connect(a.queue_free)
		a.play()
		director.call("begin_deeper_night", true)
		return
	_armed_until = now + 8.0
	director.call("bell_note", self, true)


func _process(_d: float) -> void:
	if _glow:
		_glow.visible = awake()


## The bell's wall from the crown (hung mouth up, so its foot) to the lip: [height, radius], outside and then back down inside.
const OUTER := [[0.0, 0.0], [0.0, 0.08], [0.06, 0.14], [0.15, 0.19], [0.28, 0.23], [0.5, 0.255], [0.68, 0.3], [0.86, 0.39], [0.98, 0.46], [1.06, 0.475]]
const INNER := [[1.06, 0.475], [1.06, 0.4], [0.94, 0.36], [0.75, 0.27], [0.5, 0.205], [0.28, 0.15], [0.17, 0.0]]
const CROWN_Y := 0.74


static func _build_mesh() -> ArrayMesh:
	if _mesh:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var frame := Color(0.12, 0.1, 0.11)
	var iron := Color(0.24, 0.25, 0.3)
	var dark := Color(0.1, 0.1, 0.12)
	# two posts and a beam
	for sx: float in [-0.95, 0.95]:
		_bar(st, Vector3(sx, 0.0, 0.0), Vector3(sx, 2.9, 0.0), 0.13, 0.1, frame)
	_bar(st, Vector3(-1.15, 2.8, 0.0), Vector3(1.15, 2.8, 0.0), 0.1, 0.1, frame)
	# the stirrup it stands in, upside down: a strap at either side and a bar under the crown
	for sx: float in [-0.56, 0.56]:
		_bar(st, Vector3(sx, CROWN_Y - 0.05, 0.0), Vector3(sx, 2.75, 0.0), 0.035, 0.035, dark)
	_bar(st, Vector3(-0.59, CROWN_Y - 0.05, 0.0), Vector3(0.59, CROWN_Y - 0.05, 0.0), 0.05, 0.05, dark)
	# the bell, and the clapper lying against its wall
	var foot := Vector3(0.0, CROWN_Y, 0.0)
	_lathe(st, foot, OUTER, 22, iron)
	_lathe(st, foot, INNER, 22, iron * 0.55)
	_bar(st, foot + Vector3(0.0, 0.2, 0.0), foot + Vector3(-0.2, 0.86, 0.08), 0.02, 0.055, dark)
	var up := OUTER.duplicate()
	up.reverse()
	_crack(st, foot, up, -1.0)
	_crack(st, foot, INNER, 1.0)
	st.generate_normals()
	_mesh = st.commit()
	return _mesh


## A surface of revolution about +Y at `base`: profile [[height, radius], ...], its face to the right of the way it runs.
static func _lathe(st: SurfaceTool, base: Vector3, prof: Array, sides: int, col: Color) -> void:
	st.set_color(col)
	for i in prof.size() - 1:
		for s in sides:
			var a0 := TAU * float(s) / float(sides)
			var a1 := TAU * float(s + 1) / float(sides)
			_quad(st, base + _on(prof[i], a0), base + _on(prof[i], a1), base + _on(prof[i + 1], a1), base + _on(prof[i + 1], a0),
				_out(prof[i], prof[i + 1], (a0 + a1) * 0.5))


static func _on(p: Array, a: float) -> Vector3:
	return Vector3(cos(a) * float(p[1]), float(p[0]), sin(a) * float(p[1]))


## The way the wall between two points of the profile faces, at angle `a`: up the outside it is out, down the inside in at the axis.
static func _out(p: Array, q: Array, a: float) -> Vector3:
	var up := float(q[0]) - float(p[0])
	var wide := float(q[1]) - float(p[1])
	return Vector3(cos(a) * up, -wide, sin(a) * up)


## The crack: a dark, jagged line on the wall from the lip, closing as it goes. `pts`: the wall's profile from the lip.
static func _crack(st: SurfaceTool, base: Vector3, pts: Array, side: float) -> void:
	const JAG := [1.14, 1.2, 1.1, 1.19, 1.12, 1.17, 1.13]
	st.set_color(Color(0.015, 0.015, 0.02))
	var last := mini(JAG.size(), pts.size()) - 1
	for i in last:
		var w0 := 0.07 * (1.0 - float(i) / float(last))
		var w1 := 0.07 * (1.0 - float(i + 1) / float(last))
		var out := _out(pts[i], pts[i + 1], 1.15).normalized() * side
		var o := base + out * 0.006
		_quad(st, o + _on(pts[i], JAG[i] - w0), o + _on(pts[i], JAG[i] + w0), o + _on(pts[i + 1], JAG[i + 1] + w1), o + _on(pts[i + 1], JAG[i + 1] - w1), out)


## A round bar from `a` to `b`, six-sided.
static func _bar(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, col: Color) -> void:
	st.set_color(col)
	var d := (b - a).normalized()
	var u := d.cross(Vector3.FORWARD).normalized()
	var v := d.cross(u)
	for s in 6:
		var r0 := u * cos(TAU * float(s) / 6.0) + v * sin(TAU * float(s) / 6.0)
		var r1 := u * cos(TAU * float(s + 1) / 6.0) + v * sin(TAU * float(s + 1) / 6.0)
		_quad(st, a + r0 * ra, a + r1 * ra, b + r1 * rb, b + r0 * rb, r0 + r1)


## A quad wound so its front faces along `out` (Godot fronts wind clockwise).
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3) -> void:
	if ((b - a).cross(d - a) + (d - c).cross(b - c)).dot(out) > 0.0:
		st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
		st.add_vertex(a); st.add_vertex(d); st.add_vertex(c)
	else:
		st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
		st.add_vertex(a); st.add_vertex(c); st.add_vertex(d)
