class_name StaffFx
extends RefCounted
## The staff arts' visuals (core/player/staff_arts.gd: strikes, the finisher, the heavy, the guard and the parry), on the real-FX kit.
## UMBRAL for the staff (violet-black wood and void), LANTERN for the parry (the ward's warm light turning a blow aside).
##   SWING   a ribbon that follows the head's path: a dark smear (the motion blur, drawn as smoke not light), a violet middle and a
##           hot thin edge, facing the camera, tapering to nothing at the tail; embers shed from the arc, and on a finisher a pinch
##           of dust at the feet. Two pooled ribbons (one mesh, three materials each, rewritten per swing: nothing is made per swing)
##   HIT     per foe struck: a 2-frame flash, a starburst and a crescent cut across the blow, a few streaks thrown back along it
##           (bouncing on the floor); a finisher is half again as big and adds a light
##   SLAM    the finisher and the heavy: a flash, a ring of void run out over the ground to the blow's radius, dust, stones, and
##           on a heavy a crown of void thrown up, a crack that glows then dies, a light
##   PARRY   a Lantern flash with a long starburst and a crescent, a few pale-gold streaks off the blocked blow, a bright pulse
## Gameplay stays in staff_arts.gd; it only calls these where it called the old Vfx/CastFx lines.

const EL := &"umbral"
const POOL := 2

static var _ribbons: Array = []
static var _turn := 0


## A pooled swing ribbon: a MeshInstance3D over one ImmediateMesh, three surfaces (smear, body, edge).
class Ribbon extends MeshInstance3D:
	var im := ImmediateMesh.new()
	var mats: Array[StandardMaterial3D] = []
	var base: Array[Color] = [Color(0.06, 0.035, 0.1, 0.6), Color(0.9, 0.4, 1.9, 0.55), Color(2.6, 1.8, 4.2, 0.95)]
	var age := -1.0
	var life := 0.2

	func _init() -> void:
		name = "StaffRibbon"
		mesh = im
		top_level = true
		visible = false
		set_process(false)
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		extra_cull_margin = 4.0
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		for i in 3:
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.blend_mode = BaseMaterial3D.BLEND_MODE_MIX if i == 0 else BaseMaterial3D.BLEND_MODE_ADD
			m.vertex_color_use_as_albedo = true
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA       # a ribbon passing the lens is a fat bar
			m.distance_fade_min_distance = 0.5
			m.distance_fade_max_distance = 3.0
			m.albedo_color = base[i]
			mats.append(m)

	## widths: smear, body, edge (metres at the head); `cam` the camera's position for the facing.
	func play(pts: PackedVector3Array, widths: Vector3, secs: float, cam: Vector3) -> void:
		im.clear_surfaces()
		var n := pts.size()
		var ws := [widths.x, widths.y, widths.z]
		for pass_i in 3:
			im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, mats[pass_i])
			for i in n:
				var t := float(i) / float(n - 1)
				var tg := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
				var side := tg.cross((cam - pts[i]).normalized())
				side = side.normalized() if side.length_squared() > 0.0001 else Vector3.UP
				var w := float(ws[pass_i]) * 0.5 * pow(t, 0.8)
				var a := 0.08 + 0.92 * pow(t, 1.4)
				im.surface_set_color(Color(1.0, 1.0, 1.0, a))
				im.surface_add_vertex(pts[i] + side * w)
				im.surface_set_color(Color(1.0, 1.0, 1.0, a))
				im.surface_add_vertex(pts[i] - side * w)
			im.surface_end()
		life = secs
		age = 0.0
		for i in 3:
			mats[i].albedo_color = base[i]
		visible = true
		set_process(true)

	func _process(delta: float) -> void:
		if age < 0.0:
			return
		age += delta
		var u := age / life
		if u >= 1.0:
			age = -1.0
			visible = false
			set_process(false)
			return
		var k := pow(1.0 - u, 1.8)
		for i in 3:
			var c: Color = base[i]
			mats[i].albedo_color = Color(c.r, c.g, c.b, c.a * k)


static func _ribbon() -> Ribbon:
	for i in POOL:
		if i < _ribbons.size() and (not is_instance_valid(_ribbons[i]) or not (_ribbons[i] as Node).is_inside_tree()):
			_ribbons.clear()                                   # a torn-down night: rebuild the pool
			break
	if _ribbons.size() < POOL:
		var h := RealFx.host()
		if h == null:
			return null
		_ribbons.clear()
		for i in POOL:
			var r := Ribbon.new()
			h.add_child(r)
			_ribbons.append(r)
	_turn = (_turn + 1) % POOL
	return _ribbons[_turn] as Ribbon


## The loading screen's one call: build the ribbons and draw each once.
static func warm(at: Vector3, right: Vector3) -> void:
	var pts := PackedVector3Array([at, at + right * 0.3 + Vector3.UP * 0.2, at + right * 0.6 + Vector3.UP * 0.1, at + right * 0.9])
	for i in POOL:
		var r := _ribbon()
		if r != null:
			r.play(pts, Vector3(0.3, 0.14, 0.04), 0.1, at + Vector3(0.0, 1.5, 3.0))


## The head's path through a blow (CharacterRig.staff_arc, oldest first). `fwd` the blow's direction, `feet` the wanderer's feet.
static func swing(pts: PackedVector3Array, finisher: bool, heavy: bool, fwd: Vector3, feet: Vector3) -> void:
	if pts.size() < 3:
		return
	var vp := (Engine.get_main_loop() as SceneTree).root.get_viewport() if Engine.get_main_loop() is SceneTree else null
	var cam := vp.get_camera_3d() if vp != null else null
	var r := _ribbon()
	if r != null and cam != null:
		var s := 1.0 + (0.5 if finisher else 0.0) + (0.4 if heavy else 0.0)
		r.play(pts, Vector3(0.36, 0.16, 0.045) * s, 0.3 if finisher else 0.22, cam.global_position)
	var mid := pts[pts.size() / 2]
	RealFx.embers(mid, EL, {"count": 0.3 if heavy else 0.15, "life": 0.9, "speed": Vector2(0.1, 0.5), "cone": 1.5, "lift": 0.3})
	RealFx.sparks(pts[pts.size() - 1], fwd, EL, {"count": 0.3 if finisher else 0.15, "cone": 0.6, "speed": Vector2(3.0, 8.0), "life": 0.25,
		"gravity": Vector3.ZERO, "streak": 0.045})
	if finisher:
		RealFx.dust(feet + fwd * 0.8, Vector3.UP, EL, 0.9, 0.15, {"life": 0.9})


## A foe struck. `fwd` the blow's direction, `floor_y` the floor under the foe (the streaks bounce on it).
static func hit(at: Vector3, fwd: Vector3, finisher: bool, floor_y: float) -> void:
	var k := 1.5 if finisher else 1.0
	RealFx.flash(at, EL, 0.5 if finisher else 0.3, 2, 0.5)
	RealFx.card(at, EL, &"star", 0.4 * k, 0.18, {"to": 1.1 * k, "erode": Vector2(0.02, 0.5), "tin": 0.0, "tout": 0.7, "solid": 0.0, "soft": 0.06})
	RealFx.card(at, EL, &"crescent", 0.5 * k, 0.2, {"to": 1.2 * k, "tin": 0.0, "tout": 0.7, "distort": 0.03, "edge": 0.16, "grow": 4.0, "soft": 0.06})
	RealFx.sparks(at, -fwd, EL, {"count": 0.2 if finisher else 0.1, "cone": 0.9, "speed": Vector2(2.0, 6.0), "life": 0.3, "ground": floor_y, "streak": 0.04})
	if finisher:
		RealFx.light(at, EL, 3.0, 4.0, 0.14, RealCurves.PULSE, {"pri": 2})


## The finisher or the heavy lands on the ground at `g` (the blow's radius `radius`).
static func slam(g: Vector3, radius: float, heavy: bool) -> void:
	var fy := RealFx.ground(g, g.y + 0.02)
	var f := Vector3(g.x, fy, g.z)
	RealFx.flash(f + Vector3.UP * 0.2, EL, radius * (0.2 if heavy else 0.12), 3 if heavy else 2, 0.6)
	RealFx.ring(f, Vector3.UP, EL, &"wisp", radius * 0.2, radius * 1.05, 0.4, {"body": 0.16, "width": 0.55, "tile": Vector2(5.0, 0.6), "tin": 0.0, "tout": 0.6,
		"distort": 0.1, "edge": 0.2})
	RealFx.dust(f, Vector3.UP, EL, radius, 0.5 if heavy else 0.25, {"life": 1.3})
	RealFx.debris(f + Vector3.UP * 0.1, Vector3.UP, EL, {"count": 0.6 if heavy else 0.3, "ground": fy, "life": 1.1})
	if heavy:
		RealFx.pillar(f, EL, &"fire", 0.4, 1.0, 0.7, 0.45, {"normal": RealFx.slope(f, radius), "size": radius * 0.25, "to": radius * 0.7, "body": 0.2, "tile": Vector2(5.0, 0.7), "scroll": Vector2(0.0, -1.6),
			"erode": Vector2(0.08, 0.5), "taper": 0.45, "fade": Vector3(0.04, 0.4, 0.0), "tin": 0.0, "tout": 0.6, "distort": 0.1, "edge": 0.16, "fresnel": 0.0})
		RealFx.decal(f, Vector3.UP, &"crack", minf(radius * 0.8, 2.0), 6.0, EL, 0.9)
		RealFx.light(f + Vector3.UP * 0.5, EL, 4.0, radius * 2.2, 0.3, RealCurves.PULSE, {"pri": 2})


## A perfect guard: the blow turned aside at `at` (chest height), `dir` the way the wanderer faces.
static func parry(at: Vector3, dir: Vector3) -> void:
	var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	var p := at + d * 0.5
	RealFx.flash(p, &"lantern", 0.5, 3, 0.9)
	RealFx.card(p, &"lantern", &"star", 0.8, 0.24, {"to": 2.4, "erode": Vector2(0.02, 0.5), "tin": 0.0, "tout": 0.7, "flash": 1.0})
	RealFx.card(p, &"lantern", &"crescent", 0.7, 0.26, {"to": 1.6, "tin": 0.0, "tout": 0.7, "distort": 0.03, "edge": 0.16, "grow": 4.0})
	RealFx.sparks(p, d, &"lantern", {"count": 0.25, "cone": 1.1, "speed": Vector2(3.0, 7.0), "life": 0.3, "gravity": Vector3(0.0, -9.0, 0.0), "streak": 0.045})
	RealFx.light(p, &"lantern", 4.0, 5.0, 0.2, RealCurves.PULSE, {"pri": 3})
