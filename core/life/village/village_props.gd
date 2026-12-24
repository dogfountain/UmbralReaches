extends RefCounted
## Hearthward's working props and the restorations (village system; no class_name). Built with
## OssKit and the lore materials (LoreKit.ensure_mats) so they sit in the village's own stone, beam
## and slate; small organic meshes (stumps, logs, wheels, mounds) go through GenCache.
##   lamps        posts with an iron bracket and a lantern; glass + halo per lamp take an instance
##                uniform `lit`, which the lamplighter's round raises (no light per lamp)
##   cart         the ash-wife's handcart: ash bins, oil jars, a rope coil, a lamp on a pole (1 light)
##   hermit       Wyck's camp in the Thornwood: fire pit (flames, 1 light), lean-to, log seat, bird graves
##   sexton       Abel's open grave beside the Kindlers' Yard: pit, spoil heap, a lantern on a stake (1 light)
##   block        Col's chopping block and split logs
##   forge        a flare light on Edda's forge that the hammer pulses (1 light)
##   restorations the Wrights' and Reeds' cottages with their shutters back and their windows lit (cottage_<id>_lit.glb in the shut
##                one's place) and smoke, the Reeds' new slates and a ladder, the
##                well's boards (until it is reopened) and its new rope and bucket, the Harrows' new
##                rafters, then their thatch
## Restoration overlays have no collision (they can appear while someone walks past).

const LK := preload("res://core/world/realm/lore/lore_kit.gd")
const LA := preload("res://core/world/realm/lore/lore_assets.gd")
const GenCache := preload("res://core/world/realm/gen_cache.gd")
const DwarfMeshG := preload("res://core/npc/dwarf_mesh.gd")
const DwarfLookG := preload("res://core/npc/dwarf_look.gd")
const SELF := "res://core/life/village/village_props.gd"
const W2 := preload("res://core/world/props_w2/w2_models.gd")
const WestKit := preload("res://core/world/realm/west_marches_kit.gd")
const Pilot := preload("res://core/world/realm/scale_pilot.gd")
const Cottage := preload("res://core/world/realm/lore/cottage.gd")
const PropSolids := preload("res://core/world/realm/prop_solids.gd")
const FarDetail := preload("res://core/world/far_detail.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const GLASS := preload("res://core/life/village/lamp_glass.gdshader")
const HALO := preload("res://core/life/village/lamp_halo.gdshader")
const LANTERN_H := 2.35            ## lantern centre over the ground
const H := 2.6                     ## cottage eaves (cottage.gd)

## The cottages as hearthward.gd builds them: site, centre, w, d, yaw, roof.
const COTTAGES := {
	"south": {"site": "hw_south", "c": Vector2(-15.0, 64.0), "w": 6.0, "d": 4.8, "face": Vector2(-10.0, 55.0), "add": 0.0, "roof": "thatch"},
	"reed": {"site": "hw_reed", "c": Vector2(22.0, 42.0), "w": 6.4, "d": 5.0, "yaw": 0.0, "roof": "slate"},
	"harrow": {"site": "hw_harrow", "c": Vector2(-19.0, 13.0), "w": 6.2, "d": 4.8, "face": Vector2(0.0, 33.0), "add": 0.2, "roof": "slate"},
}

static var _glass_mat: ShaderMaterial
static var _halo_mat: ShaderMaterial
static var _pool := {}


## Drop the engine resources held in static vars (called when the night is torn down): statics
## outlive the renderer at quit ("RID allocations leaked at exit"). Rebuilt on next use.
static func release() -> void:
	_glass_mat = null
	_halo_mat = null
	_pool.clear()


static func _mesh(key: String, fn: Callable) -> ArrayMesh:
	if _pool.has(key):
		return _pool[key]
	var full := "village_prop|" + key
	var m := GenCache.load_mesh(full, SELF)
	if m == null:
		m = fn.call()
		GenCache.save_mesh(full, SELF, m)
	_pool[key] = m
	return m


static func ground(space: PhysicsDirectSpaceState3D, x: float, z: float) -> float:
	return RealmLayout.ground(space, x, z)


## `open`: a fire under the sky (a camp's, an outpost's): its flicker takes the wind's gusts and gutters in rain.
static func light(parent: Node3D, n: String, at: Vector3, col: Color, e: float, r: float, open := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.name = n
	l.light_color = col
	var f := LightPolicy.illum(&"village")      # the one brightness table (LightPolicy.ILLUM)
	l.light_energy = e * f.x
	l.omni_range = r * f.y
	l.shadow_enabled = false
	l.set_meta(&"light_class", &"realm")
	l.distance_fade_enabled = true
	l.distance_fade_begin = 40.0
	l.distance_fade_length = 10.0
	parent.add_child(l)
	l.global_position = at
	Interiors.Flicker.auto(l, open)              # fires and lamps flicker, a cold light breathes (they stood dead still)
	return l


static func _commit(k: OssKit, parent: Node3D, body := "Body", far := 70.0) -> void:
	k.commit(parent, body)
	for c in parent.get_children():
		if c is GeometryInstance3D:
			var g := c as GeometryInstance3D
			g.visibility_range_end = far
			g.visibility_range_end_margin = 8.0


## A modelled prop (art/models/props/<file>, tools/blender/village_props_models.py and kit_arch_props.py, 1 Dec: the model check's
## family 2) at a world transform, faded with the rest of its place at `far`.
## `solid`: its drawn faces stop the wanderer (on PROPS, as the realm's other props).
static func _glb(h: Node3D, file: String, xf: Transform3D, far := 70.0, solid := false) -> void:
	var root := WestKit.place(h, "props/" + file, xf, {})
	if root == null:
		return
	for n in root.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).visibility_range_end = far
		if solid:
			PropSolids.trimesh(n as MeshInstance3D, "Solid", h, Layers.PROPS)


## A camp's fire ring, log seat or chopping round, felt as a plain low shape: under the walking network's knee (VillageNav.CLEAR_LO), so
## the people whose places are at them still walk there.
static func _low_solid(h: Node3D, at: Transform3D, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "Solid"
	body.collision_layer = Layers.PROPS
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = PropSolids.shape(size)
	body.add_child(cs)
	h.add_child(body)
	body.global_transform = at.translated_local(Vector3.UP * size.y * 0.5)


## The fire ring and the log beside it, as every camp has them.
static func _fire_and_log(h: Node3D, space: PhysicsDirectSpaceState3D, fire: Transform3D, log_at: Transform3D) -> void:
	_glb(h, "camp_firepit.glb", fire)
	_low_solid(h, fire, Vector3(1.1, 0.28, 1.1))
	log_seat(h, space, log_at)


## `at` (standing on the ground) leaned to the slope `r` metres round it: level, a long thing's downhill end hung in the air.
static func lying(space: PhysicsDirectSpaceState3D, at: Transform3D, r: float) -> Transform3D:
	var o := at.origin
	var up := Vector3(ground(space, o.x - r, o.z) - ground(space, o.x + r, o.z), r * 2.0, ground(space, o.x, o.z - r) - ground(space, o.x, o.z + r)).normalized()
	return Transform3D(Basis(Quaternion(Vector3.UP, up)) * at.basis, o)


static func log_seat(h: Node3D, space: PhysicsDirectSpaceState3D, level: Transform3D) -> void:
	var at := lying(space, level, 0.6)
	_glb(h, "log_seat.glb", at)
	_low_solid(h, at.translated_local(Vector3(0.05, 0.0, 0.0)), Vector3(0.52, 0.28, 1.5))


static func holder(parent: Node, n: String) -> Node3D:
	var h := Node3D.new()
	h.name = n
	parent.add_child(h)
	return h


# --- lamps ------------------------------------------------------------------------------------------

## Lamp posts; each lantern hangs on a bracket toward its lighting spot. Returns {id: {pos, glass, halo}}.
static func lamps(parent: Node, space: PhysicsDirectSpaceState3D, defs: Array, spots: Dictionary) -> Dictionary:
	LK.ensure_mats()
	if _glass_mat == null:
		_glass_mat = ShaderMaterial.new()
		_glass_mat.shader = GLASS
		_halo_mat = ShaderMaterial.new()
		_halo_mat.shader = HALO
	var h := holder(parent, "Lamps")
	var out := {}
	var glass_mesh := CylinderMesh.new()
	glass_mesh.top_radius = 0.075
	glass_mesh.bottom_radius = 0.085
	glass_mesh.height = 0.22
	glass_mesh.radial_segments = 6
	glass_mesh.rings = 1
	var halo_mesh := QuadMesh.new()
	halo_mesh.size = Vector2(0.9, 0.9)
	var i := 0
	for d: Dictionary in defs:
		var p: Vector2 = d.post
		var gy := ground(space, p.x, p.y)
		var spot: Vector2 = spots.get(String(d.spot), p + Vector2(1, 0))
		var to := (spot - p).normalized() if spot.distance_to(p) > 0.1 else Vector2(1, 0)
		var b := Basis(Vector3.UP, atan2(-to.x, -to.y))
		var base := Vector3(p.x, gy, p.y)
		# easy models: the post is a Blender model (tools/blender/easy/lamps.py), its bracket reaching -Z; two variants
		W2.place(h, "village_lamps.glb", Transform3D(b, base), {"name": "LampPost_" + String(d.id), "keep": "LampPost_" + ("A" if i % 2 == 0 else "B"), "lod": [30.0, 95.0], "far": 95.0})
		var arm := Vector3(to.x, 0, to.y) * 0.5
		var lc := base + Vector3.UP * LANTERN_H + arm
		# r36: the lantern hangs from the arm's hook (0.25 above its centre) and swings in the wind
		var hook := lc + Vector3.UP * 0.25
		var sw := Sway.hang(h, hook, atan2(-to.x, -to.y), 0.035, 2.1 + 0.25 * float(i % 3), 1.0)
		var lo := Vector3.DOWN * 0.25                        # the lantern's centre in the hook's space
		W2.place(sw, "village_lamps.glb", sw.global_transform * Transform3D(Basis.IDENTITY, lo), {"name": "Cage", "keep": "LampLantern_" + ("A" if i % 2 == 0 else "B"), "lod": [25.0, 90.0], "far": 90.0})
		var g := MeshInstance3D.new()
		g.name = "Glass_" + String(d.id)
		g.mesh = glass_mesh
		g.material_override = _glass_mat
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.visibility_range_end = 90.0
		g.visibility_range_end_margin = 20.0
		g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		g.set_meta(&"sig_kind", Reg.Kind.WINDOW)              # (lit, it is a far card past that: set_lit)
		g.set_meta(&"sig_gain", 0.35)
		sw.add_child(g)
		g.position = lo
		g.set_instance_shader_parameter("seed", float(i) * 0.37)
		var hl := MeshInstance3D.new()
		hl.name = "Halo_" + String(d.id)
		hl.mesh = halo_mesh
		hl.material_override = _halo_mat
		hl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hl.visibility_range_end = 90.0
		hl.visibility_range_end_margin = 20.0
		hl.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		sw.add_child(hl)
		hl.position = lo
		hl.set_instance_shader_parameter("seed", float(i) * 0.37)
		out[String(d.id)] = {"pos": lc, "glass": g, "halo": hl, "lit": 0.0, "want": 0.0, "fuel": 0.0}
		i += 1
	return out


static func set_lit(lamp: Dictionary, v: float) -> void:
	(lamp.glass as GeometryInstance3D).set_instance_shader_parameter("lit", v)
	(lamp.halo as GeometryInstance3D).set_instance_shader_parameter("lit", v)
	var on := v > 0.01
	(lamp.halo as Node3D).visible = on
	if on != bool(lamp.get("sig", false)):
		lamp["sig"] = on
		var g := lamp.glass as Node3D
		if on:
			g.add_to_group(&"night_signal")               # its card from afar (light_signatures.gd _discover, by this key)
		Reg.set_on("sig_%d" % hash(g.get_path()), on)


static func _coil() -> ArrayMesh:
	return _mesh("rope_coil", func() -> ArrayMesh:
		var cm := CreatureMesh.new(24)
		var pts := PackedVector3Array()
		var rr := PackedFloat32Array()
		for q in 40:
			var a := float(q) * 0.5
			pts.append(Vector3(cos(a) * 0.14, float(q) * 0.0025, sin(a) * 0.14))
			rr.append(0.018)
		cm.tube(pts, rr, 6, Color(0.66, 0.56, 0.4), 0.0, 0.05)
		return cm.commit())


# --- the ash-wife's cart --------------------------------------------------------------------------

static func cart(parent: Node, space: PhysicsDirectSpaceState3D, at: Vector2, yaw: float) -> Dictionary:
	LK.ensure_mats()
	var h := holder(parent, "AshCart")
	var k := OssKit.new()
	k.keep_lanes = false
	var gy := ground(space, at.x, at.y)
	var b := Basis(Vector3.UP, yaw)
	var o := Vector3(at.x, gy, at.y)
	var bed := o + Vector3.UP * 0.72
	# the cart is modelled (ash_cart.glb: boarded bed, shafts, spoked wheels with tyres, bins of ash, oil jars, a rope, the lamp pole); the
	# lamp keeps its glass
	_glb(h, "ash_cart.glb", Transform3D(b, o), 70.0, true)
	var lamp := bed + b * Vector3(-0.48, 1.36, 0.42)
	k.box("glow", lamp, Vector3(0.1, 0.15, 0.1), b, false, 0.8)
	_commit(k, h, "CartBody")
	var l := light(h, "CartLamp", lamp + Vector3.UP * 0.05, Color(1.0, 0.6, 0.3), 0.6, 4.0)
	return {"anchor": bed + Vector3.UP * 0.12, "light": l}


# --- Wyck's camp --------------------------------------------------------------------------------

static func hermit(parent: Node, space: PhysicsDirectSpaceState3D, c: Vector2) -> Dictionary:
	LK.ensure_mats()
	var h := holder(parent, "HermitCamp")
	var k := OssKit.new()
	k.keep_lanes = false
	var f := Vector3(c.x, ground(space, c.x, c.y), c.y)
	# fire pit: a ring of stones, crossed logs (camp_firepit.glb), embers
	var seat := f + Vector3(1.5, 0, 0.3)                       # the log, east of the fire
	seat.y = ground(space, seat.x, seat.z)
	_fire_and_log(h, space, Transform3D(Basis.IDENTITY, f), Transform3D(Basis(Vector3.UP, 0.15), seat))
	k.box("lore_ember", f + Vector3.UP * 0.04, Vector3(0.4, 0.04, 0.4), Basis(Vector3.UP, 0.3), false, 0.7)
	k.box("lore_char", f + Vector3.UP * 0.02, Vector3(0.7, 0.03, 0.7), Basis(Vector3.UP, 0.8), false, 0.5)
	# lean-to: two forked posts, a ridge pole, branches and a hide
	var lt := f + Vector3(-1.6, 0, -1.5)
	lt.y = ground(space, lt.x, lt.z)
	var lb := Basis(Vector3.UP, 0.6)
	_glb(h, "lean_to_frame.glb", Transform3D(lb, lt), 70.0, true)
	# the hide over it: a two-sided sagging skin with ragged edges in the NPC hide material (it was a
	# one-sided quad of dark cloth that rendered black from the camp side)
	var hide_m := _mesh("lean_hide", func() -> ArrayMesh:
		var mb: Variant = DwarfMeshG.new(35)
		var grid: Array[Vector3] = []
		var cols := 12
		var rows := 9
		var top := Vector3(0, 1.38, 0.38)
		var bot := Vector3(0, 0.06, -0.86)
		var dn := Vector3(0, -0.68, 0.73)
		for r in rows + 1:
			var v := float(r) / float(rows)
			for ci in cols + 1:
				var u := float(ci) / float(cols) * 2.0 - 1.0
				var p := top.lerp(bot, v) + Vector3(u * (1.04 + 0.05 * sin(v * 9.0 + u * 3.0)), 0, 0)
				p += dn * (0.09 * sin(PI * v) * (1.0 - 0.45 * u * u) + 0.012 * sin(u * 17.0 + v * 5.0))
				if r == rows:
					p += Vector3(0, 0.03 * sin(u * 11.0), 0)
				grid.append(p)
		mb.sheet(grid, cols, rows, Color(0.64, 0.5, 0.36), DwarfMeshG.MAT_LEATHER, 0.01, Vector3(0, 0.7, -0.7))
		return mb.commit_static())
	var hide := MeshInstance3D.new()
	hide.name = "Hide"
	hide.mesh = hide_m
	hide.material_override = DwarfLookG.material()
	hide.visibility_range_end = 70.0
	h.add_child(hide)
	hide.global_transform = Transform3D(lb, lt)
	PropSolids.trimesh(hide, "Solid", h, Layers.PROPS)
	# bird graves: small mounds, a feather stuck in each
	var g := f + Vector3(-2.2, 0, 1.6)
	g.y = ground(space, g.x, g.z)
	var mound := _mesh("bird_mound", func() -> ArrayMesh:
		var cm := CreatureMesh.new(34)
		cm.blob(Vector3.ZERO, Vector3(0.16, 0.06, 0.11), Basis.IDENTITY, Color(0.5, 0.42, 0.34), 0.0, 0.3, 0.0, 5, 9)
		return cm.commit())
	for m in 3:
		var mp := g + Vector3(0.38 * float(m) - 0.38, 0.0, 0.15 * float(m % 2))
		mp.y = ground(space, mp.x, mp.z)
		LK.organic(k, "lore_soil", mound, Transform3D(Basis(Vector3.UP, float(m)), mp))
		k.box("lore_paper", mp + Vector3(0.0, 0.14, 0.0), Vector3(0.012, 0.18, 0.04), Basis(Vector3.BACK, 0.2 * float(m - 1)), false, 0.7)
	_commit(k, h, "CampBody")
	var flame := Vfx.emitter(Color(1.0, 0.55, 0.2), {"count": 18, "life": 0.7, "speed": Vector2(0.3, 0.9), "size": 0.16, "gravity": 1.4, "radius": 0.14, "spread": 12.0, "dir": Vector3.UP, "scale_var": 0.5})
	if flame:
		flame.name = "Flames"
		h.add_child(flame)
		flame.global_position = f + Vector3.UP * 0.12
		flame.emitting = true
	var smoke := Vfx.emitter(Color(0.3, 0.3, 0.33, 0.3), {"count": 8, "life": 4.0, "speed": Vector2(0.2, 0.45), "size": 0.45, "gravity": -0.1, "radius": 0.1, "additive": false, "spread": 14.0})
	if smoke:
		smoke.name = "Smoke"
		h.add_child(smoke)
		smoke.global_position = f + Vector3.UP * 0.7
		smoke.emitting = true
	# 0.9 m up, over the flames: at 0.55 m and 0.72 the light only grazed the dark ground (it lit the log, not the
	# camp), so neither the camp's warmth nor the fire shadow (light_director.gd) showed. ~70 % of a lit brazier.
	var l := light(h, "CampFire", f + Vector3.UP * 0.9, Color(1.0, 0.52, 0.2), 3.0, 9.0, true)
	l.set_meta(&"fire", true)                    # (light_director.gd: the nearest fire casts a shadow)
	_ward(l)
	return {"fire": f, "seat": seat, "grave": g, "light": l}


## A camp fire is light the gloom will not cross: ordinary foes slink off it (not a rest, not a checkpoint: LightGrid's "mirror"
## kind), so the giver is not stood in the middle of a fight.
static func _ward(l: OmniLight3D) -> void:
	LightGrid.register(l, 5.5, LightGrid.MIRROR)
	l.tree_exiting.connect(func() -> void: LightGrid.unregister(l))


# --- r34: the outposts (a giver's fire in each new region) ------------------------------------------

## A small camp at `c`: the hermit's fire pit and log seat (same cached meshes), a lantern on a
## stake, and the region's dressing (`style`): turf stacked at the Holds, a squared block to dress
## at the quarry (returns "block"), a windbreak of moor stones, a cracked mould at the Founder's
## Pits, a grafting trestle in the orchard, candles on a stone at the Waiting Field, an upturned
## punt at the mere. One merged body, one omni (the fire), faded at 70 m like the hermit's.
static func outpost(parent: Node, space: PhysicsDirectSpaceState3D, c: Vector2, style: String) -> Dictionary:
	LK.ensure_mats()
	var h := holder(parent, "Outpost_" + style)
	var k := OssKit.new()
	k.keep_lanes = false
	var f := Vector3(c.x, ground(space, c.x, c.y), c.y)
	var seat := f + Vector3(1.5, 0, 0.3)
	seat.y = ground(space, seat.x, seat.z)
	_fire_and_log(h, space, Transform3D(Basis(Vector3.UP, 0.2), f), Transform3D(Basis(Vector3.UP, 0.15), seat))
	k.box("lore_ember", f + Vector3.UP * 0.04, Vector3(0.38, 0.04, 0.38), Basis(Vector3.UP, 0.3), false, 0.7)
	k.box("lore_char", f + Vector3.UP * 0.02, Vector3(0.7, 0.03, 0.7), Basis(Vector3.UP, 0.8), false, 0.5)
	# a lantern on a stake behind the fire (unlit glass at the Lanternless Moor)
	var st := f + Vector3(-1.1, 0, -1.2)
	st.y = ground(space, st.x, st.z)
	_glb(h, "stake_lantern.glb", Transform3D(Basis.IDENTITY, st), 70.0, true)
	k.box("glow" if style != "moor" else "dark", st + Vector3(0.0, 1.35, 0.0), Vector3(0.11, 0.17, 0.11), Basis.IDENTITY, false, 0.8)
	var out := {"fire": f, "seat": seat}
	var g := func(x: float, z: float) -> Vector3: return Vector3(f.x + x, ground(space, f.x + x, f.z + z), f.z + z)
	match style:
		"holds":
			# cut turves stacked to dry, grass side down (the Rooted's way)
			var tb: Vector3 = g.call(-2.3, -0.4)
			_glb(h, "turf_stack.glb", Transform3D(Basis.IDENTITY, tb), 70.0, true)
		"quarry":
			# a squared block on two skids, to be dressed (Jory works it: the "block" anchor)
			var bk: Vector3 = g.call(-1.9, 3.05)
			_glb(h, "quarry_block.glb", Transform3D(Basis.IDENTITY, bk), 70.0, true)
			out["block"] = bk + Vector3.UP * 0.62
		"moor":
			# a windbreak of moor stones on the windward side
			# (its arc lies with the slope under it: set level at the fire's height, the downhill stones hung 0.3 m over the grass)
			var wa: Vector3 = g.call(-1.6, 0.0)
			var wn: Vector3 = (Vector3(g.call(-0.9, 1.25)) - wa).cross(Vector3(g.call(-0.9, -1.25)) - wa).normalized()
			wn = wn if wn.y > 0.0 else -wn
			var wy := wa.y + (wn.x * (wa.x - f.x) + wn.z * (wa.z - f.z)) / wn.y
			_glb(h, "moor_windbreak.glb", Transform3D(Basis(Quaternion(Vector3.UP, wn)), Vector3(f.x, wy - 0.04, f.z)), 70.0, true)
		"foundry":
			# a cracked bell mould on its side, and a pig of cold bronze
			var mp: Vector3 = g.call(-2.2, 0.6)
			_glb(h, "bell_mould.glb", Transform3D(Basis.IDENTITY, mp), 70.0, true)
		"orchard":
			# a grafting trestle: a plank on two crossed legs, a knife, a bundle of scions
			var tp: Vector3 = g.call(-2.2, 0.5)
			var tb2 := Basis(Vector3.UP, 0.5)
			_glb(h, "graft_trestle.glb", Transform3D(tb2, tp), 70.0, true)
		"necropolis":
			# candles on a fallen headstone, all set facing the mountain
			var hp: Vector3 = g.call(-2.0, 0.3)
			_glb(h, "fallen_headstone.glb", Transform3D(Basis.IDENTITY, hp), 70.0, true)
			for i in 4:
				k.box("glow", hp + Vector3(-0.18 + 0.12 * float(i), 0.34, -0.2 + 0.1 * float(i % 2)), Vector3(0.02, 0.03, 0.02), Basis.IDENTITY, false, 1.0)
		"mere":
			# an upturned punt drawn up out of the wet, and a mooring post
			var bp: Vector3 = g.call(-2.6, 0.2)
			var bb := Basis(Vector3.UP, 0.4)
			_glb(h, "punt.glb", Transform3D(Basis.IDENTITY, bp), 70.0, true)
			_glb(h, "mooring_post.glb", Transform3D(Basis.IDENTITY, g.call(-0.6, 2.4)), 70.0, true)
		# --- south marches ---
		"downs":
			# a hurdle leaned on two stakes, a feed-sack and a coil of rope: a shepherd's camp
			var dp: Vector3 = g.call(-2.2, 0.4)
			var db := Basis(Vector3.UP, 0.3)
			_glb(h, "downs_camp.glb", Transform3D(Basis.IDENTITY, dp), 70.0, true)
	_commit(k, h, "OutpostBody")
	var flame := Vfx.emitter(Color(1.0, 0.55, 0.2), {"count": 16, "life": 0.7, "speed": Vector2(0.3, 0.9), "size": 0.15, "gravity": 1.4, "radius": 0.13, "spread": 12.0, "dir": Vector3.UP, "scale_var": 0.5})
	if flame:
		flame.name = "Flames"
		h.add_child(flame)
		flame.global_position = f + Vector3.UP * 0.12
		flame.visibility_range_end = 70.0
		flame.emitting = true
	var smoke := Vfx.emitter(Color(0.3, 0.3, 0.33, 0.3), {"count": 6, "life": 3.5, "speed": Vector2(0.2, 0.45), "size": 0.42, "gravity": -0.1, "radius": 0.1, "additive": false, "spread": 14.0})
	if smoke:
		smoke.name = "Smoke"
		h.add_child(smoke)
		smoke.global_position = f + Vector3.UP * 0.7
		smoke.visibility_range_end = 70.0
		smoke.emitting = true
	var l := light(h, "OutpostFire", f + Vector3.UP * 0.9, Color(1.0, 0.52, 0.2), 3.0, 9.0, true)   # (as CampFire)
	l.set_meta(&"fire", true)                    # (light_director.gd: the nearest fire casts a shadow)
	_ward(l)
	out["light"] = l
	return out


# --- Abel's grave -------------------------------------------------------------------------------

static func sexton(parent: Node, space: PhysicsDirectSpaceState3D, pit: Vector2, yaw: float) -> Dictionary:
	LK.ensure_mats()
	var h := holder(parent, "SextonDig")
	var k := OssKit.new()
	k.keep_lanes = false
	var gy := ground(space, pit.x, pit.y)
	var b := Basis(Vector3.UP, yaw)
	var o := Vector3(pit.x, gy, pit.y)
	k.box("dark", o + Vector3.UP * 0.015, Vector3(0.85, 0.02, 1.85), b, false, 0.12)
	for s: float in [-1.0, 1.0]:
		k.box("lore_soil", o + b * Vector3(s * 0.5, 0.05, 0), Vector3(0.18, 0.12, 2.05), b * Basis(Vector3.FORWARD, s * 0.25), false, 0.6)
		k.box("lore_soil", o + b * Vector3(0, 0.05, s * 1.0), Vector3(1.0, 0.12, 0.18), b * Basis(Vector3.RIGHT, -s * 0.25), false, 0.6)
	var spoil := _mesh("spoil_heap", func() -> ArrayMesh:
		var cm := CreatureMesh.new(41)
		cm.blob(Vector3.ZERO, Vector3(0.55, 0.32, 0.95), Basis.IDENTITY, Color(0.46, 0.38, 0.3), 0.0, 0.22, 0.0, 7, 12)
		cm.blob(Vector3(0.2, 0.1, 0.4), Vector3(0.3, 0.22, 0.35), Basis.IDENTITY, Color(0.42, 0.35, 0.28), 0.0, 0.25, 0.0, 6, 10)
		return cm.commit())
	var heap_at := o + b * Vector3(1.3, -0.08, 0.1)
	LK.organic(k, "lore_soil", spoil, Transform3D(b, heap_at))
	# a lantern on a stake at the head of the grave
	var st := o + b * Vector3(-0.75, 0, -1.2)
	st.y = ground(space, st.x, st.z)
	_glb(h, "stake_lantern_s.glb", Transform3D(b, st), 70.0, true)
	k.box("glow", st + Vector3(0.0, 1.08, 0.0), Vector3(0.1, 0.16, 0.1), b, false, 0.8)
	_commit(k, h, "DigBody")
	var l := light(h, "GraveLantern", st + Vector3(0, 1.15, 0), Color(1.0, 0.58, 0.28), 0.45, 4.4)
	return {"pit": o, "heap": heap_at + Vector3.UP * 0.3, "light": l}


# --- the chopping blocks: Col's, and one for whoever else splits wood ----------------------------------------------

## `y`: the floor there when it is not the land (Reedholm's boards).
static func block(parent: Node, space: PhysicsDirectSpaceState3D, at: Vector2, y := NAN) -> Vector3:
	LK.ensure_mats()
	var h := holder(parent, "ChopBlock")
	var k := OssKit.new()
	k.keep_lanes = false
	var p := Vector3(at.x, ground(space, at.x, at.y) if is_nan(y) else y, at.y)
	_glb(h, "chop_block.glb", Transform3D(Basis(Vector3.UP, 0.6), p))          # an elm round, a hatchet in it (1 Dec, modelled)
	_low_solid(h, Transform3D(Basis.IDENTITY, p), Vector3(0.68, 0.3, 0.68))      # (0.5 stood in the walk past the smokehouse)
	for i in 6:
		var a := float(i) * 1.1
		var q := p + Vector3(cos(a) * (0.55 + 0.1 * float(i % 2)), 0.05, sin(a) * 0.5 + 0.35)
		q.y = (ground(space, q.x, q.z) if is_nan(y) else y) + 0.03
		_glb(h, "split_log.glb", Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.BACK, 0.3 * float(i % 3)), q))
	_commit(k, h, "BlockBody")
	return p + Vector3.UP * 0.5


# --- the forge's flare --------------------------------------------------------------------------

static func forge_flare(parent: Node, at: Vector3) -> OmniLight3D:
	# a coal-orange, not red: red-shifted light on skin falls under the grade's warm band (magenta)
	var l := light(parent as Node3D, "ForgeFlare", at, Color(1.0, 0.7, 0.42), 0.0, 5.0)
	l.visible = false
	return l


# --- the cottages -----------------------------------------------------------------------------------

static func site_y(n: String, fallback := 0.0) -> float:
	for s in WorldLanes.sites:
		if String(s.name) == n:
			return float(s.floor_y)
	return fallback


static func cottage_xf(id: String) -> Transform3D:
	var c: Dictionary = COTTAGES[id]
	var ctr: Vector2 = Pilot.hw_at(String(c.site), c.c)
	var yaw := float(c.get("yaw", 0.0))
	if c.has("face"):
		var d: Vector2 = (c.face as Vector2) - (c.c as Vector2)         # the yaw is the old plan's (hearthward.gd turns the house the same way)
		yaw = atan2(-d.x, -d.y) + float(c.get("add", 0.0))
	# at the scale pilot's size (scale_pilot.gd HW): a point in the cottage's own metres comes out where the model is; a direction wants .basis.orthonormalized()
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * Pilot.hw_scale(String(c.site))), Vector3(ctr.x, site_y(String(c.site)), ctr.y))


## The middle of a cottage's doorway (cottage_kit.py: 0.36 of the front from its -x end), on its floor.
static func cottage_door(id: String) -> Vector3:
	var c: Dictionary = COTTAGES[id]
	return cottage_xf(id) * Vector3(-float(c.w) * 0.14, 0.0, -float(c.d) * 0.5)


## A shuttered cottage with its people home: the same house with the shutters back, lit panes and the door unbarred (cottage_kit.py --lit)
## stands in the shut one's place (`shut`, whose collision stays), smoke at its chimney; each window throws a warm shaft on the yard
## (the glass alone was a flat card; the trail is what reads as light leaving the house).
static func windows(parent: Node, id: String, shut: Node3D) -> Node3D:
	LK.ensure_mats()
	var h := holder(parent, "Lit_" + id)
	var c: Dictionary = COTTAGES[id]
	var w := float(c.w)
	var d := float(c.d)
	var xf := cottage_xf(id)
	var turn := xf.basis.orthonormalized()
	var hw := w * 0.5
	var hd := d * 0.5
	var root := WestKit.place(h, "cottages/cottage_%s_lit.glb" % id, Transform3D(turn, xf.origin), {"scale": xf.basis.get_scale()})
	if root != null:
		for b in root.find_children("*", "StaticBody3D", true, false):
			b.free()
		for mi in root.find_children("WindowGlow", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = OssKit.mat("glow")
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var far_ps := WestKit.scene("cottages/cottage_%s_lit_far.glb" % id)
		if far_ps != null:                                 # (the far mesh as lore/cottage.gd hangs the shut one's)
			var far := far_ps.instantiate()
			for n in far.find_children("*", "MeshInstance3D", true, false):
				var fm := n as MeshInstance3D
				var parts := String(fm.name).split("__")
				var fmat: Material = OssKit.mat("glow") if parts.size() < 2 else WestKit.mat(parts[parts.size() - 1].get_slice(".", 0).get_slice("_", 0))
				FarDetail.register(root, fm.mesh, Transform3D.IDENTITY, Cottage.FAR_FROM, fmat, false)
			far.free()
			FarDetail.near_ends(root, Cottage.FAR_FROM, 8.0)
		if shut != null:
			shut.visible = false
	var warm := Color(1.0, 0.58, 0.24)
	var panes := [[Vector3(-hw + w * 0.72, 1.4, -hd), Vector3.FORWARD], [Vector3(hw - w * 0.3, 1.4, hd), Vector3.BACK],
		[Vector3(hw - w * 0.7, 1.4, hd), Vector3.BACK], [Vector3(-hw, 1.4, 0.0), Vector3.LEFT]]       # [centre on the outer face, outward]
	for i in panes.size():
		var out: Vector3 = turn * (panes[i][1] as Vector3)
		Interiors.shaft(h, "WindowTrail_%d" % i, xf * (panes[i][0] as Vector3) - out * 0.05, out + Vector3(0.0, -0.55, 0.0), warm, 0.55, 8.0, 14.0)
	var gable_h := H + d * 0.5 * 0.95
	var cht := gable_h + (1.5 if String(c.roof) != "slate" else 1.0)
	var s := Vfx.emitter(Color(0.32, 0.32, 0.36, 0.35), {"count": 10, "life": 4.5, "speed": Vector2(0.25, 0.5), "size": 0.55, "gravity": -0.12, "radius": 0.1, "additive": false, "spread": 12.0})
	if s:
		s.name = "ChimneySmoke"
		h.add_child(s)
		s.global_position = xf * Vector3(hw - 0.35, cht + 0.5, hd * 0.25)
		s.emitting = true
	return h


## New slates patched into the Reeds' roof, and the ladder still leaning on the front.
static func reed_roof(parent: Node, space: PhysicsDirectSpaceState3D) -> Node3D:
	LK.ensure_mats()
	var h := holder(parent, "ReedRoof")
	var k := OssKit.new()
	k.keep_lanes = false
	var c: Dictionary = COTTAGES.reed
	var w := float(c.w)
	var d := float(c.d)
	var hd := d * 0.5
	var xf := cottage_xf("reed")
	var ridge := H + hd * 0.95
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	for s: float in [-1.0, 1.0]:
		var eave := Vector3(0, H - 0.45 * (ridge - H) / hd, s * (hd + 0.45))
		var top := Vector3(0, ridge, 0)
		var dv := (top - eave).normalized()
		var out := Vector3(0, absf(dv.z), -dv.y * s).normalized()
		var rb := xf.basis.orthonormalized() * Basis(Vector3.RIGHT, out, Vector3.RIGHT.cross(out)).orthonormalized()
		for i in 9:
			var t := rng.randf_range(0.15, 0.85)
			var x := rng.randf_range(-w * 0.42, w * 0.42)
			var p := eave.lerp(top, t) + Vector3(x, 0, 0) + out * 0.09
			k.box("lore_tslate", xf * p, Vector3(0.42, 0.025, 0.3), rb * Basis(Vector3.UP, rng.randf_range(-0.05, 0.05)), false, rng.randf_range(1.05, 1.25))
	# ladder: two rails and rungs from the ground to the eave, on the front wall
	var foot := xf * Vector3(w * 0.15, 0, -hd - 0.95)
	foot.y = ground(space, foot.x, foot.z)
	var topp := xf * Vector3(w * 0.15, H + 0.1, -hd - 0.12)
	var dir := (topp - foot)
	var lb := Basis.looking_at(-dir.normalized(), Vector3.UP)              # (ladder.glb runs +z from its foot: 3.0 m, drawn to the eave)
	_glb(h, "ladder.glb", Transform3D(lb.scaled_local(Vector3(1.0, 1.0, dir.length() / 3.0)), foot), 120.0)
	_commit(k, h, "RoofBody", 120.0)
	return h


## The well: boards across its mouth while it is fouled; a new rope, a full bucket, water when it is
## drawn again. Returns {shut, open} (the director shows one). The modelled curb (hearthward_pieces.gd, 1.3 times the
## old code-built one) is the size the pilot gives it: every offset below goes out with it, and all of it lies on the curb's top.
const CURB_TOP := 1.07             ## hw_well.glb's curb over its site's floor (its ring runs from 0.7 to 1.25 m out)
static func well(parent: Node, space: PhysicsDirectSpaceState3D, c: Vector2) -> Dictionary:
	LK.ensure_mats()
	var y := site_y("hw_well", ground(space, c.x, c.y))
	var at := Vector3(c.x, y, c.y)
	var w := 1.3 if Pilot.on() else 1.0
	var shut := holder(parent, "WellShut")
	var k := OssKit.new()
	k.keep_lanes = false
	# (modelled: warped planks, battens, nails, a chalk cross; their undersides 0.717 over the model's zero, 2.17 m long: cut to go between
	# the roof's two posts)
	_glb(shut, "well_boards.glb", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.97), at + Vector3.UP * (CURB_TOP - 0.717 * 0.97)), 120.0)
	_commit(k, shut, "ShutBody")
	var opened := holder(parent, "WellOpen")
	var k2 := OssKit.new()
	k2.keep_lanes = false
	var bucket := _mesh("full_bucket", func() -> ArrayMesh:
		var cm := CreatureMesh.new(61)
		cm.tube(PackedVector3Array([Vector3(0, 0, 0), Vector3(0, 0.26, 0)]), PackedFloat32Array([0.12, 0.15]), 12, Color(0.62, 0.5, 0.4), 0.0, 0.02)
		return cm.commit())
	LK.organic(k2, "lore_beam", bucket, Transform3D(Basis.IDENTITY, at + Vector3(0.62, CURB_TOP, -0.76)))
	k2.box("dark", at + Vector3(0.62, CURB_TOP + 0.24, -0.76), Vector3(0.24, 0.01, 0.24), Basis(Vector3.UP, 0.785), false, 0.35)
	var coil := _coil()
	LK.organic(k2, "lore_beam", coil, Transform3D(Basis.IDENTITY, at + Vector3(-0.6, CURB_TOP, -0.78)))
	k2.box("lore_beam", at + Vector3(0.1 * w, 0.95 * w + 0.07, 0), Vector3(0.025, 0.75, 0.025), Basis.IDENTITY, false, 0.9)
	k2.box("lore_tslate", at + Vector3(0, 0.12, 0), Vector3(1.3, 0.01, 1.3) * w, Basis(Vector3.UP, 0.2), false, 0.5)
	_commit(k2, opened, "OpenBody")
	return {"shut": shut, "open": opened}


## The Harrows' new frame: corner posts to the eaves, wall plates, rafter pairs, a ridge, scaffold.
## The house stands at the pilot's scale: points go through `xf`, and every beam's size is the old plan's times the same `s`.
static func harrow_frame(parent: Node, space: PhysicsDirectSpaceState3D) -> Node3D:
	LK.ensure_mats()
	var h := holder(parent, "HarrowFrame")
	var k := OssKit.new()
	k.keep_lanes = false
	var c: Dictionary = COTTAGES.harrow
	var w := float(c.w)
	var d := float(c.d)
	var hw := w * 0.5
	var hd := d * 0.5
	var xf := cottage_xf("harrow")
	var ridge := H + hd * 0.95
	var b := xf.basis.orthonormalized()
	var s := Pilot.hw_scale(String(c.site))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			k.box("lore_beam", xf * Vector3(sx * (hw - 0.25), H * 0.5, sz * (hd - 0.25)), Vector3(0.2, H, 0.2) * s, b, false, 0.8)
	for sz2: float in [-1.0, 1.0]:
		k.box("lore_beam", xf * Vector3(0, H + 0.08, sz2 * (hd - 0.25)), Vector3(w + 0.2, 0.16, 0.18) * s, b, false, 0.78)
	k.box("lore_beam", xf * Vector3(0, ridge, 0), Vector3(w + 0.5, 0.16, 0.16) * s, b, false, 0.8)
	var n := 6
	for i in n:
		var x := lerpf(-hw + 0.2, hw - 0.2, float(i) / float(n - 1))
		for sz3: float in [-1.0, 1.0]:
			var a := Vector3(x, H + 0.1, sz3 * (hd + 0.3))
			var t := Vector3(x, ridge, 0)
			var dv := t - a
			k.box("lore_beam", xf * ((a + t) * 0.5), Vector3(0.1, 0.12, dv.length()) * s, b * Basis.looking_at(dv.normalized(), Vector3.UP), false, 0.82)
	# scaffold along the front: two poles from the yard's ground up, a plank, a lashed brace
	for sx2: float in [-1.0, 1.0]:
		var top := xf * Vector3(sx2 * 1.6, 2.2, -hd - 0.8)
		var foot := ground(space, top.x, top.z) - 0.1
		k.box("lore_beam", Vector3(top.x, (top.y + foot) * 0.5, top.z), Vector3(0.12, top.y - foot, 0.12), b, false, 0.65)
	k.box("lore_beam", xf * Vector3(0, 1.45, -hd - 0.65), Vector3(3.6, 0.06, 0.4) * s, b, false, 0.7)
	k.box("lore_beam", xf * Vector3(0, 0.9, -hd - 0.82), Vector3(3.3, 0.07, 0.07) * s, b * Basis(Vector3.BACK, 0.35), false, 0.6)
	_commit(k, h, "FrameBody", 120.0)
	return h


## Thatch on the new frame, boarded gables, a lit window glow from the hearth inside.
static func harrow_roof(parent: Node) -> Node3D:
	LK.ensure_mats()
	var h := holder(parent, "HarrowRoof")
	var c: Dictionary = COTTAGES.harrow
	var w := float(c.w)
	var d := float(c.d)
	var hw := w * 0.5
	var hd := d * 0.5
	var xf := cottage_xf("harrow")
	var ridge := H + hd * 0.95
	var t: Dictionary = LA.thatch_roof(w, d, H, ridge, 77)
	for key: String in ["thatch", "under"]:
		var mi := MeshInstance3D.new()
		mi.name = "Thatch_" + key
		mi.mesh = t[key]
		mi.material_override = OssKit.mat("lore_thatch_uv")
		h.add_child(mi)
		mi.global_transform = xf
	var k := OssKit.new()
	k.keep_lanes = false
	for sx: float in [-1.0, 1.0]:
		var gx := sx * hw
		var o := xf.basis.orthonormalized() * Vector3(sx, 0, 0)
		k.quad("lore_beam", xf * Vector3(gx, H, -hd), xf * Vector3(gx, H, hd), xf * Vector3(gx, ridge, 0), xf * Vector3(gx, ridge, 0), o, false, 0.7)
		k.quad("lore_beam", xf * Vector3(gx - sx * 0.05, H, -hd), xf * Vector3(gx - sx * 0.05, H, hd), xf * Vector3(gx - sx * 0.05, ridge, 0), xf * Vector3(gx - sx * 0.05, ridge, 0), -o, false, 0.5)
	# the hearth inside glows through the broken walls
	k.box("lore_ember", xf * Vector3(hw - 0.9, 0.15, hd * 0.25), Vector3(0.5, 0.05, 0.6) * Pilot.hw_scale(String(c.site)), xf.basis.orthonormalized(), false, 0.9)
	_commit(k, h, "RoofBody", 120.0)
	var fl := Vfx.emitter(Color(1.0, 0.55, 0.2), {"count": 10, "life": 0.6, "speed": Vector2(0.2, 0.6), "size": 0.12, "gravity": 1.2, "radius": 0.15, "spread": 10.0})
	if fl:
		fl.name = "HearthFlames"
		h.add_child(fl)
		fl.global_position = xf * Vector3(hw - 0.9, 0.2, hd * 0.25)
		fl.emitting = true
	return h
