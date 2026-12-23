extends Node3D
## Shelter at the wanderer (core/weather/shelter.gd), world-free:
##   godot --headless --path . res://zz/shelter_test.tscn
## A box roof (world layer), a stall's awning (props), a solid crate and a lone tree's crown; the real Weather node in a storm, the camera
## kept OUT under open sky. Checks the shelter value (open ~0, under the roof ~1, at its edge between, under the awning ~1, under the
## crown partial), that the falling rain's density (Weather.outdoor) and the hail's open sky follow it with the camera outside, that the
## rain is heard on the roof, and the ground's shelter map (no cover under the roof, none kept off beside a solid crate, a crown's share).
## Ends SHELTER PASS / SHELTER FAIL n.

const Shelter := preload("res://core/weather/shelter.gd")
const WxTrees := preload("res://core/weather/weather_trees.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const Flora := preload("res://core/world/realm/realm_flora.gd")
const RL := preload("res://core/world/realm/realm_land.gd")
const WEATHER := "res://core/life/wildlife/weather.gd"

var fails := 0
var gy := 0.0
var pl: CharacterBody3D
var cam: Camera3D
var wx: Node
var sh: Node


func check(ok: bool, msg: String) -> void:
	print("SHELTER ", "ok   " if ok else "FAIL ", msg)
	if not ok:
		fails += 1


func _ready() -> void:
	gy = RL.height_at(0.0, 0.0)
	var saved: Array = Flora.trees
	Flora.trees = [[Vector3(-30.0, _g(-30.0), 0.0), "fake_oak", 0.4, 9.0]]
	pl = CharacterBody3D.new()
	pl.collision_layer = Layers.PLAYER
	var cs := CollisionShape3D.new()
	cs.shape = CapsuleShape3D.new()
	pl.add_child(cs)
	pl.add_to_group(Groups.PLAYER)
	add_child(pl)
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	_box(Vector3(0, gy + 3.5, 0), Vector3(6, 0.3, 6), Layers.WORLD)        # a porch roof, x and z -3..3
	_box(Vector3(20, _g(20.0) + 2.4, 0), Vector3(3, 0.05, 2), Layers.PROPS)      # a stall's awning
	_box(Vector3(-15, _g(-15.0) + 0.9, 0), Vector3(2, 1.8, 2), Layers.PROPS)      # a crate, solid to the ground
	wx = (load(WEATHER) as GDScript).new()
	add_child(wx)
	wx.setup(self, 7)
	wx.force("storm", true)
	sh = wx.get("shelter")
	var tr: Node = WxTrees.new()
	add_child(tr)
	tr.step(0.0)                                                            # the grid over the one fake tree
	sh.set("trees", tr)
	(sh.get("_kr") as Dictionary)["fake_oak"] = [3.5, 0.4]                  # its crown 3.5 m (no glb loaded)

	await _at(Vector3(40, _g(40.0), 0), 1.2)
	check(WxState.cover < 0.05, "in the open nothing is over him (%.2f)" % WxState.cover)
	check(float(wx.get("outdoor")) > 0.9, "the rain falls in full round him (%.2f)" % float(wx.get("outdoor")))

	await _at(Vector3(0, _g(0.0), 0), 3.2)
	check(WxState.cover > 0.95 and float(sh.get("roof")) > 0.95, "under the roof he is sheltered (%.2f)" % WxState.cover)
	check(float(wx.get("outdoor")) < 0.05, "he is out of the rain (felt and heard) under it (%.2f)" % float(wx.get("outdoor")))
	check(WxState.open_sky < 0.5, "no hail finds him there")
	check(float(wx.get("sky")) > 0.9, "the drops are still drawn past the eave, the camera under open sky (%.2f)" % float(wx.get("sky")))
	check(float(sh.call("catch_at", 0.0, _g(0.0) + 0.5, 0.0)) > 0.99 and float(sh.call("catch_at", 10.0, _g(10.0) + 0.5, 0.0)) < 0.01,
		"a drop or a splash under the roof is caught, one beside it is not")
	check(String(wx.get("surface")) == "roof" and float((wx.get("rain_mix") as Dictionary).get("rain_roof", 0.0)) > 0.3,
		"he hears the rain on the roof (%s %s)" % [wx.get("surface"), str(wx.get("rain_mix"))])
	var c := _map(0.0, 0.0)
	check(c.a > 0.99 and c.b > gy + 0.5 and c.b < gy + 3.4, "the ground under the roof takes no snow or wet (catch %.2f below %.2f)" % [c.a, c.b - gy])
	check(_map(-15.0, 0.0).a < 0.01, "a solid crate is not a roof over the ground (%.2f)" % _map(-15.0, 0.0).a)
	check(_map(10.0, 0.0).a < 0.01, "the open ground beside keeps its cover")

	await _at(Vector3(3.1, _g(3.1), 0), 1.2)
	check(WxState.cover > 0.1 and WxState.cover < 0.9, "at the roof's edge between (%.2f)" % WxState.cover)

	await _at(Vector3(20, _g(20.0), 0), 1.2)
	check(WxState.cover > 0.95, "under the stall's awning (props) sheltered (%.2f)" % WxState.cover)

	await _at(Vector3(-30, _g(-30.0), 0), 1.2)
	check(WxState.cover > 0.45 and WxState.cover < 0.75 and float(sh.get("roof")) < 0.05, "under a lone crown partly (%.2f)" % WxState.cover)
	check(String(wx.get("surface")) != "roof", "a crown is not a roof to the ear (%s)" % wx.get("surface"))
	check(float(wx.get("outdoor")) > 0.25 and float(wx.get("outdoor")) < 0.55, "the rain thinned under it (%.2f)" % float(wx.get("outdoor")))
	var k := _map(-30.0, 0.0).a
	check(k > 0.4 and k < 0.8, "the ground under the crown keeps part of its cover off (%.2f)" % k)

	Shelter.stall_bodies(self, [Transform3D(Basis.IDENTITY, Vector3(60, _g(60.0), 0))])       # the shared market stall: counter, back, awning
	await _at(Vector3(60, _g(60.0), -0.36), 1.2)
	check(WxState.cover > 0.9, "behind a market stall's counter, under its awning (%.2f)" % WxState.cover)
	await _at(Vector3(60, _g(60.0), 2.2), 1.2)
	check(WxState.cover < 0.1, "out in front of the stall, open (%.2f)" % WxState.cover)

	# a drawn roof its own collision leaves out (Hearthward's gate, 1 Dec): its faces over 2.1 m become a trimesh the rays find
	check(Shelter.roofed("res://art/models/props/village_gate.glb") and not Shelter.roofed("crate.glb"), "Hearthward's gate is on the roofed list")
	var gb := Vector3(80, _g(80.0), 0)
	var top := BoxMesh.new()
	top.size = Vector3(6, 0.2, 4)
	var seat := BoxMesh.new()
	seat.size = Vector3(1, 0.5, 2)
	var faces := PackedVector3Array()
	Shelter.roof_faces(top, Transform3D(Basis.IDENTITY, gb + Vector3(0, 3.8, 0)), faces, gb.y)
	Shelter.roof_faces(seat, Transform3D(Basis.IDENTITY, gb + Vector3(2, 0.25, 0)), faces, gb.y)
	check(faces.size() == 12, "the roof's top and underside are kept, its sides and the low seat are not (%d)" % faces.size())
	var slab := BoxMesh.new()
	slab.size = Vector3(2, 0.2, 2)
	var soup := PackedVector3Array()
	for y: float in [5.0, 6.0, 9.0]:                # an upper floor, a beam 0.9 m over it, a roof over both
		soup.append_array(Transform3D(Basis.IDENTITY, Vector3(0, y, 0)) * slab.get_faces())
	var kept: PackedVector3Array = Shelter._roofs_in(soup)
	var ys := []
	for i in range(0, kept.size(), 3):
		ys.append(snappedf(kept[i].y, 0.1))
	ys.sort()
	check(ys == [4.9, 4.9, 8.9, 8.9, 9.1, 9.1], "no lid in the upper floor's walk: the roof and the floor's underside are kept, the floor and the beam are not (%s)" % [ys])
	Shelter.roof_body(self, faces)
	pl.global_position = gb
	cam.global_position = gb + Vector3(0, 2.0, 1.0)
	await get_tree().create_timer(1.5).timeout
	check(WxState.cover > 0.95, "under the drawn roof's own faces sheltered (%.2f)" % WxState.cover)
	check(float(wx.get("sky")) < 0.1, "the camera under it too: its own up-ray sees the props roof (%.2f)" % float(wx.get("sky")))

	check(int(sh.get("rays")) > 0, "rays cast: %d" % int(sh.get("rays")))
	Flora.trees = saved
	print("SHELTER %s" % ("PASS" if fails == 0 else "FAIL %d" % fails))
	get_tree().quit(fails)


func _g(x: float) -> float:
	return RL.height_at(x, 0.0)


func _box(at: Vector3, size: Vector3, layer: int) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = layer
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	cs.shape = s
	b.add_child(cs)
	add_child(b)
	b.global_position = at


## Stand him at p (the camera 8 m off along +z, out under the sky) and let the weather run for s seconds.
func _at(p: Vector3, s: float) -> void:
	pl.global_position = p
	cam.global_position = p + Vector3(0, 2.0, 8.0)
	await get_tree().create_timer(s).timeout


func _map(x: float, z: float) -> Color:
	var cx := floori(x / 1.25)
	var cz := floori(z / 1.25)
	var c: Color = (sh.get("_img") as Image).get_pixel(posmod(cx, Shelter.N), posmod(cz, Shelter.N))
	return Color(0, 0, 0, 0) if absf(c.r - cx) > 0.5 or absf(c.g - cz) > 0.5 else Color(c.r, c.g, c.b, c.a)
