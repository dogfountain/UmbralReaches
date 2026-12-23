extends RefCounted
## Small things the tasks put in the world (story; no class_name): Edda's tongs, name-slates, the
## Keg's mugs and chalk circles, Father Harrow's lantern, Joram's staff. The tongs, slate, mug, lantern
## and staff are models (art/models/props/quest_*.glb, tools/blender/quest_props.py; 30 Nov: the camera
## frames them in their tasks, and as OssKit boxes a mug was eight flat staves), in the kit's prop sets, and so are the
## kinds of MODELS; the rest are OssKit boxes in the kit's materials (iron, wood, slate, stone, plaster, glow, dark).
## No collision, faded out past `FAR`. Everything is built around the holder's origin.
## Load by path: const QuestProps := preload("res://core/story/quest_props.gd")

const FAR := 45.0
const BellMesh := preload("res://core/story/bell_mesh.gd")
const StoneProps := preload("res://core/world/realm/lore/stone_props.gd")

## kind -> [model under art/models/props, its size there, how far it is let into the ground]: what stands as it was modelled.
const MODELS := {
	"jar": ["quest_jar", 1.0, 0.0], "weight": ["quest_weight", 1.0, 0.0], "nail": ["quest_nail", 1.0, 0.0], "tags": ["quest_tags", 1.0, 0.0],
	"token": ["quest_token", 1.0, 0.0], "key": ["quest_key", 1.0, 0.0], "gauge": ["quest_gauge", 1.0, 0.0], "halter": ["quest_halter", 1.0, 0.0],
	"haft": ["quest_haft", 1.0, 0.0], "axe": ["quest_axe", 1.0, 0.0], "rope": ["quest_rope", 1.0, 0.0], "salt": ["quest_salt", 1.0, 0.0],
	"boots": ["quest_boots", 1.0, 0.0], "shoe": ["quest_shoe", 1.0, 0.0], "peg": ["quest_peg", 1.0, 0.0], "keg": ["quest_keg", 1.0, 0.0],
	"board": ["quest_board", 1.0, 0.0], "cup": ["quest_mug", 1.0, 0.0], "lantern_cold": ["quest_lantern", 1.0, 0.0],
	"letter": ["prop_letter", 1.0, 0.0], "basket": ["sig_eel_basket", 0.7, 0.0], "stool": ["prop_stool", 1.0, 0.0], "sack": ["sack_open", 1.0, 0.0],
	"post": ["lore_fence_post", 1.1, 0.0], "cairn_up": ["lore_cairn_stack", 2.1, 0.02], "headstone": ["lore_headstone_rough", 0.9, 0.0],
	"tablet": ["lore_tablet_leaning", 1.3, 0.0], "step": ["lore_flag_a", 1.0, 0.0], "door_stone": ["carved_block", 0.8, -0.38],
	"rubble": ["lore_rubble_c_m", 1.0, 0.16], "pebble": ["lore_rubble_c_m", 0.22, 0.04],
}
## What a thing becomes when it has been seen to: a lamp lit, a cairn raised.
const DONE := {"lantern": "lantern_lit", "lantern_cold": "lantern_lit", "cairn": "cairn_up"}
## The finds too big to carry off: read, raised or knelt at, and still there after.
const STAYS := ["cairn", "cairn_up", "mark", "headstone", "tablet", "waystone", "post", "ward"]
## How each of the Founder's bells hangs, as its task says: on a post, in the oak's fork, stood in its casting pit, dug half out of the ash
## (the others: a timber frame).
const HANGS := {"bell_spire": "post", "bell_moor": "post", "bell_mere": "post", "bell_holds": "fork", "bell_foundry": "pit", "bell_orchard": "ash"}


## A holder named `n` under `parent` at `xf`, with the mesh for `kind` ("tongs", "slate", "mug",
## "mug_full", "lantern", "lantern_lit", "slabs", "staff", "place"; r33: "coal", "loaf", "clapper"; and MODELS).
static func make(parent: Node, n: String, kind: String, xf: Transform3D) -> Node3D:
	var h := Node3D.new()
	h.name = n
	parent.add_child(h)
	h.global_transform = xf
	var k := OssKit.new()
	k.keep_lanes = false
	if MODELS.has(kind):
		var m: Array = MODELS[kind]
		_model(h, String(m[0]), Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * float(m[1])), Vector3.DOWN * float(m[2])))
		_far(h)
		return h
	match kind:
		"tongs":
			_model(h, "quest_tongs", Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO))          # (the jaws to -Z, as the box tongs lay)
		"slate":
			_model(h, "quest_slate", Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO))          # (the chalked face to -Z)
		"mug":
			_chalk(k, Vector3.ZERO, 0.38)
			# on its side, mouth toward the green (the model stands on its base: turned about its middle, 0.065 up)
			var b := Basis(Vector3.FORWARD, PI * 0.5) * Basis(Vector3.UP, 0.4)
			_model(h, "quest_mug", Transform3D(b, Vector3(0.0, 0.048, 0.0)) * Transform3D(Basis.IDENTITY, Vector3(0.0, -0.065, 0.0)))
		"mug_full":
			_chalk(k, Vector3.ZERO, 0.32)
			_model(h, "quest_mug", Transform3D.IDENTITY)
			k.box("dark", Vector3(0, 0.118, 0), Vector3(0.062, 0.004, 0.062), Basis.IDENTITY, false, 1.0)      # the ale
		"lantern":
			# dropped on its side (the model's foot at its origin, 0.17 below its middle)
			_model(h, "quest_lantern", Transform3D(Basis(Vector3.FORWARD, 1.35), Vector3(0, 0.1, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, -0.17, 0)))
		"lantern_lit":
			_model(h, "quest_lantern", Transform3D.IDENTITY, true)
		"slabs":
			for i in 3:
				var o := Vector3(float(i - 1) * 0.62, 0.0, 0.08 * float(i % 2))
				var bs := Basis(Vector3.UP, 0.08 * float(i - 1)) * Basis(Vector3.RIGHT, -0.06 + 0.04 * float(i))
				# new-cut stone, pale against the old ones; the name cut in two dark lines, a third short
				k.box("stone", o + bs * Vector3(0, 0.3, 0), Vector3(0.42, 0.6, 0.12), bs, false, 1.0)
				k.box("stone", o + bs * Vector3(0, 0.63, 0), Vector3(0.3, 0.06, 0.1), bs, false, 0.9)
				k.box("dark", o + bs * Vector3(0, 0.44, -0.061), Vector3(0.24, 0.022, 0.006), bs, false, 1.0)
				k.box("dark", o + bs * Vector3(0, 0.38, -0.061), Vector3(0.2, 0.018, 0.006), bs, false, 1.0)
				k.box("dark", o + bs * Vector3(-0.04, 0.32, -0.061), Vector3(0.11, 0.018, 0.006), bs, false, 1.0)
		"staff":
			# the staff leaning as it was left, his satchel at its foot on the ground (its own node: not leaned)
			_model(h, "quest_staff", Transform3D(Basis(Vector3.RIGHT, -0.22) * Basis(Vector3.FORWARD, 0.06), Vector3.ZERO), false, "Satchel")
		"waystone":
			# a pilgrims' waystone: weathered pillar, a worn cap, XLI cut on the face toward the road,
			# a little cairn of offering pebbles at its foot
			var lean := Basis(Vector3.FORWARD, 0.05) * Basis(Vector3.RIGHT, -0.04)
			k.box("stone", lean * Vector3(0, 0.5, 0), Vector3(0.36, 1.0, 0.26), lean, false, 0.82)
			k.box("stone", lean * Vector3(0, 1.04, 0), Vector3(0.42, 0.1, 0.32), lean, false, 0.7)
			k.box("stone", Vector3(0, 0.06, 0), Vector3(0.56, 0.12, 0.44), Basis(Vector3.UP, 0.1), false, 0.6)
			var face := lean * Vector3(0, 0.0, -0.132)
			var cut := func(c: Vector3, sz: Vector3, rot: float) -> void:
				k.box("dark", lean * c + face, sz, lean * Basis(Vector3.FORWARD, rot), false, 1.0)
			# X
			cut.call(Vector3(-0.1, 0.78, 0), Vector3(0.016, 0.16, 0.008), 0.5)
			cut.call(Vector3(-0.1, 0.78, 0), Vector3(0.016, 0.16, 0.008), -0.5)
			# L
			cut.call(Vector3(0.0, 0.78, 0), Vector3(0.016, 0.15, 0.008), 0.0)
			cut.call(Vector3(0.035, 0.71, 0), Vector3(0.07, 0.016, 0.008), 0.0)
			# I
			cut.call(Vector3(0.11, 0.78, 0), Vector3(0.016, 0.15, 0.008), 0.0)
			for i in 6:
				var a := float(i) * 1.05
				k.box("stone", Vector3(cos(a) * 0.12 + 0.05, 0.14 + 0.03 * float(i % 2), -0.3 + sin(a) * 0.08), Vector3(0.07, 0.05, 0.06), Basis(Vector3.UP, a), false, 0.75)
		"coal":
			# r33: a live coal in a shallow iron dish with a ring handle
			k.box("iron", Vector3(0, 0.03, 0), Vector3(0.26, 0.04, 0.26), Basis(Vector3.UP, 0.4), false, 0.55)
			k.box("iron", Vector3(0.17, 0.04, 0), Vector3(0.12, 0.02, 0.03), Basis(Vector3.UP, 0.4), false, 0.5)
			for i in 4:
				var a := float(i) * 1.6
				k.box("coals", Vector3(cos(a) * 0.05, 0.07, sin(a) * 0.05), Vector3(0.07, 0.05, 0.06), Basis(Vector3.UP, a), false, 0.9)
		"loaf_circle":
			# One Loaf's outcome: the loaf by the green's fire, inside a chalk circle
			_chalk(k, Vector3.ZERO, 0.36)
			k.box("plaster", Vector3(0, 0.07, 0), Vector3(0.24, 0.1, 0.16), Basis(Vector3.UP, 0.2), false, 0.62)
			k.box("dark", Vector3(0, 0.122, 0), Vector3(0.16, 0.006, 0.014), Basis(Vector3.UP, 0.2), false, 1.0)
			k.box("dark", Vector3(0, 0.122, 0), Vector3(0.014, 0.006, 0.11), Basis(Vector3.UP, 0.2), false, 1.0)
		"thorn":
			# What the Oaks Keep: a thorn buried face down, only the butt showing in a low mound
			k.box("stone", Vector3(0, 0.03, 0), Vector3(0.34, 0.06, 0.28), Basis(Vector3.UP, 0.5), false, 1.0)
			k.box("dark", Vector3(0.0, 0.08, 0.0), Vector3(0.05, 0.1, 0.05), Basis(Vector3.RIGHT, 0.12) * Basis(Vector3.UP, 0.5), false, 0.8)
		"loaf":
			# r33: the Almonry's last loaf on a board, a cross cut in the crust
			k.box("wood", Vector3(0, 0.02, 0), Vector3(0.42, 0.04, 0.3), Basis(Vector3.UP, 0.2), false, 0.7)
			k.box("plaster", Vector3(0, 0.09, 0), Vector3(0.24, 0.1, 0.16), Basis(Vector3.UP, 0.2), false, 0.62)
			k.box("dark", Vector3(0, 0.142, 0), Vector3(0.16, 0.006, 0.014), Basis(Vector3.UP, 0.2), false, 1.0)
			k.box("dark", Vector3(0, 0.142, 0), Vector3(0.014, 0.006, 0.11), Basis(Vector3.UP, 0.2), false, 1.0)
		"clapper":
			# r33: a drowned bell's iron tongue lying in the reeds: a long shank, a heavy bulb
			var cb := Basis(Vector3.UP, 0.7) * Basis(Vector3.RIGHT, PI * 0.5)
			k.box("iron", cb * Vector3(0, 0.0, -0.06) + Vector3(0, 0.05, 0), Vector3(0.05, 0.62, 0.05), cb, false, 0.45)
			k.box("iron", cb * Vector3(0, -0.36, -0.06) + Vector3(0, 0.08, 0), Vector3(0.15, 0.17, 0.15), cb, false, 0.4)
			k.box("iron", cb * Vector3(0, 0.33, -0.06) + Vector3(0, 0.05, 0), Vector3(0.1, 0.05, 0.03), cb, false, 0.5)
		# r36 Act II: one of the Founder's bells, hung low on a timber frame (the pickup opens its
		# conversation: ring it, or carry the tongue)
		"bell", "bell_bare":
			var cast := MeshInstance3D.new()         # a cast bronze lathe mesh, its tongue inside unless it was carried away
			cast.name = "BellCast"
			cast.mesh = BellMesh.mesh(kind == "bell")
			cast.material_override = BellMesh.material()
			cast.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cast.visibility_range_end = FAR
			match String(HANGS.get(n.trim_prefix("Outcome_"), "")):
				"post":
					k.box("wood", Vector3(-0.62, 0.85, 0), Vector3(0.17, 1.9, 0.17), Basis(Vector3.FORWARD, 0.02), false, 0.6)
					k.box("wood", Vector3(-0.08, 1.52, 0), Vector3(1.25, 0.12, 0.13), Basis.IDENTITY, false, 0.65)
					k.box("wood", Vector3(-0.36, 1.27, 0), Vector3(0.09, 0.6, 0.09), Basis(Vector3.FORWARD, 0.8), false, 0.6)
				"fork":
					# two grown limbs leaning together, the bell in their crotch on a bark rope
					for sx: float in [-1.0, 1.0]:
						var lb := Basis(Vector3.FORWARD, -0.42 * sx) * Basis(Vector3.UP, 0.5 * sx)
						k.box("wood", Vector3(0.44 * sx, 0.86, 0.02 * sx), Vector3(0.17, 2.0, 0.15), lb, false, 0.5)
					k.box("wood", Vector3(0.02, 1.62, 0), Vector3(0.24, 0.2, 0.2), Basis(Vector3.UP, 0.4), false, 0.45)
				"pit", "ash":
					# mouth down on the ground, or tipped and sunk to the waist: nothing to swing from
					var sunk := String(HANGS[n.trim_prefix("Outcome_")]) == "ash"
					h.add_child(cast)
					cast.transform = Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(0.0, 0.42, 0.2)) if sunk else Transform3D(Basis.IDENTITY, Vector3(0.0, 0.86, 0.0))
					for i in 7 if sunk else 0:                 # the spoil thrown up round it
						var a := TAU * float(i) / 7.0
						k.box("dark", Vector3(cos(a) * 0.52, 0.03, sin(a) * 0.52), Vector3(0.42, 0.2, 0.3), Basis(Vector3.UP, -a + 0.4) * Basis(Vector3.FORWARD, 0.3), false, 0.55)
					k.commit(h, "Body")
					_far(h)
					return h
				_:
					for sx: float in [-0.62, 0.62]:
						k.box("wood", Vector3(sx, 0.75, 0), Vector3(0.12, 1.5, 0.12), Basis.IDENTITY, false, 0.7)
					k.box("wood", Vector3(0, 1.52, 0), Vector3(1.5, 0.12, 0.14), Basis.IDENTITY, false, 0.7)
			# the bell, stepped from crown to lip; r36: it hangs from the beam (a headstock pin at
			# 1.46) and swings, barely in the wind, hard when it is rung (`ring_bell`)
			var hs := 1.46
			var sw := Sway.bell(h, h.global_transform * Vector3(0, hs, 0), h.global_basis.get_euler().y, 2.2)
			var kb := OssKit.new()
			kb.keep_lanes = false
			kb.box("iron", Vector3(0, 0.03, 0), Vector3(0.3, 0.07, 0.12), Basis.IDENTITY, false, 0.5)         # the headstock yoke
			sw.take(kb, FAR)
			sw.add_child(cast)
			for c in sw.get_children():
				if c is GeometryInstance3D:
					(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# r34: the new regions' finds
		"ward":
			# a Rooted ward-stone: a rounded grey stone, a spiral pecked in its face (pale cuts)
			var wb := Basis(Vector3.RIGHT, -0.2)
			k.box("stone", wb * Vector3(0, 0.11, 0), Vector3(0.36, 0.22, 0.28), wb, false, 0.72)
			k.box("stone", wb * Vector3(0, 0.2, 0), Vector3(0.28, 0.06, 0.22), wb, false, 0.66)
			for i in 6:
				var a := float(i) * 1.15
				var rr := 0.03 + 0.016 * float(i)
				k.box("plaster", wb * Vector3(cos(a) * rr, 0.13 + sin(a) * rr, -0.142), Vector3(0.04, 0.014, 0.004), wb * Basis(Vector3.BACK, a), false, 0.9)
		"mark":
			# a squared block left on the bench, a cutter's mark on its end
			k.box("stone", Vector3(0, 0.22, 0), Vector3(0.9, 0.44, 0.52), Basis(Vector3.UP, 0.1), false, 0.9)
			k.box("stone", Vector3(0.06, 0.45, 0.02), Vector3(0.7, 0.02, 0.4), Basis(Vector3.UP, 0.1), false, 0.8)
			var mb := Basis(Vector3.UP, 0.1)
			k.box("dark", mb * Vector3(-0.451, 0.26, 0.0), Vector3(0.006, 0.16, 0.02), mb, false, 1.0)
			k.box("dark", mb * Vector3(-0.451, 0.32, 0.05), Vector3(0.006, 0.02, 0.1), mb, false, 1.0)
			k.box("dark", mb * Vector3(-0.451, 0.22, -0.06), Vector3(0.006, 0.02, 0.08), mb, false, 1.0)
		"cairn":
			# a cairn knocked down: a spread of flat moor stones, one still standing on another
			for i in 7:
				var a := float(i) * 0.9
				var rr := 0.15 + 0.12 * float(i % 3)
				k.box("stone", Vector3(cos(a) * rr, 0.05, sin(a) * rr), Vector3(0.22, 0.1, 0.16), Basis(Vector3.UP, a * 1.7) * Basis(Vector3.RIGHT, 0.15 * float(i % 2)), false, 0.65 + 0.05 * float(i % 3))
			k.box("stone", Vector3(0.02, 0.15, 0.0), Vector3(0.2, 0.1, 0.15), Basis(Vector3.UP, 0.4), false, 0.75)
		"mould":
			# a cheek of a bell mould: a curved shell of fired loam in an iron cage
			for i in 5:
				var a := -0.6 + 0.3 * float(i)
				var cb2 := Basis(Vector3.UP, a)
				k.box("plaster", cb2 * Vector3(0, 0.18, -0.32), Vector3(0.16, 0.36, 0.06), cb2 * Basis(Vector3.RIGHT, 0.12), false, 0.55)
			k.box("iron", Vector3(0, 0.37, -0.28), Vector3(0.62, 0.025, 0.08), Basis.IDENTITY, false, 0.5)
			k.box("iron", Vector3(0, 0.03, -0.3), Vector3(0.66, 0.025, 0.08), Basis.IDENTITY, false, 0.5)
		"bud":
			# a burned limb on the ash, one green eye at the cut
			k.box("dark", Vector3(0, 0.04, 0), Vector3(0.07, 0.07, 0.62), Basis(Vector3.UP, 0.5), false, 0.8)
			k.box("wood", Vector3(-0.14, 0.05, -0.23), Vector3(0.05, 0.05, 0.18), Basis(Vector3.UP, 1.2), false, 0.6)
			(load("res://core/world/realm/lore/lore_kit.gd") as GDScript).call("ensure_mats")
			k.box("lore_moss", Vector3(0.12, 0.1, 0.22), Vector3(0.05, 0.06, 0.05), Basis(Vector3.UP, 0.5), false, 1.0)
		"page":
			# a page of the roll under a stone, its corner lifting
			k.box("plaster", Vector3(0, 0.01, 0), Vector3(0.24, 0.006, 0.32), Basis(Vector3.UP, 0.3), false, 0.9)
			k.box("plaster", Vector3(0.09, 0.02, -0.13), Vector3(0.08, 0.004, 0.07), Basis(Vector3.UP, 0.3) * Basis(Vector3.RIGHT, 0.4), false, 0.95)
			for i in 4:
				k.box("dark", Vector3(-0.01, 0.0145, 0.08 - 0.05 * float(i)), Vector3(0.16, 0.002, 0.01), Basis(Vector3.UP, 0.3), false, 1.0)
			k.box("stone", Vector3(-0.06, 0.05, 0.1), Vector3(0.12, 0.08, 0.1), Basis(Vector3.UP, 0.9), false, 0.7)
		"book":
			# a shut book lying flat
			var bk := Basis(Vector3.UP, 0.35)
			k.box("dark", bk * Vector3(0, 0.008, 0), Vector3(0.24, 0.014, 0.32), bk, false, 0.9)
			k.box("plaster", bk * Vector3(0.004, 0.04, 0), Vector3(0.22, 0.05, 0.3), bk, false, 0.9)
			k.box("dark", bk * Vector3(0, 0.072, 0), Vector3(0.24, 0.014, 0.32), bk, false, 0.9)
			k.box("dark", bk * Vector3(-0.12, 0.04, 0), Vector3(0.012, 0.076, 0.32), bk, false, 0.85)
		"sods":
			# cut turf laid grass down, a spade's width each
			(load("res://core/world/realm/lore/lore_kit.gd") as GDScript).call("ensure_mats")
			for i in 9:
				var sb := Basis(Vector3.UP, 0.13 * sin(float(i) * 2.1))
				k.box("lore_moss" if i % 4 == 1 else "dark", Vector3(float(i % 3 - 1) * 0.36, 0.05, float(i / 3 - 1) * 0.32), Vector3(0.34, 0.09, 0.3), sb, false, 0.7 + 0.05 * float(i % 3))
		"graves":
			# a stone, and a smaller one beside it
			_model(h, "lore_headstone_rough", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.9), Vector3(-0.4, 0, 0)))
			_model(h, "lore_headstone_round", Transform3D(Basis(Vector3.UP, 0.15).scaled(Vector3.ONE * 0.65), Vector3(0.42, 0, 0.05)))
		# what some trail marks describe, lying where it was left
		"ingot":
			k.box("iron", Vector3(0, 0.06, 0), Vector3(0.36, 0.12, 0.16), Basis(Vector3.UP, 0.4), false, 0.6)
			k.box("iron", Vector3(0, 0.13, 0), Vector3(0.3, 0.03, 0.11), Basis(Vector3.UP, 0.4), false, 0.75)
		"rake":
			var rb := Basis(Vector3.UP, 0.5)
			k.box("wood", rb * Vector3(0, 0.03, 0), Vector3(0.05, 0.04, 1.5), rb, false, 0.7)
			k.box("wood", rb * Vector3(0, 0.035, -0.75), Vector3(0.55, 0.05, 0.07), rb, false, 0.65)
			for i in 7:
				k.box("wood", rb * Vector3(-0.24 + 0.08 * float(i), 0.085, -0.75), Vector3(0.025, 0.06, 0.025), rb, false, 0.6)
		"woodstack":
			# a cord of split billets, end-on, moss along the top
			(load("res://core/world/realm/lore/lore_kit.gd") as GDScript).call("ensure_mats")
			for i in 18:
				k.box("wood", Vector3(float(i % 6) * 0.17 - 0.43 + 0.04 * float(i / 6 % 2), 0.08 + 0.15 * float(i / 6), 0.015 * float(i % 3)),
					Vector3(0.16, 0.14, 0.6), Basis(Vector3.BACK, 0.12 * sin(float(i) * 2.3)), false, 0.55 + 0.06 * float(i % 4))
			k.box("lore_moss", Vector3(0.02, 0.47, 0), Vector3(0.9, 0.03, 0.55), Basis.IDENTITY, false, 1.0)
		"wheel":
			# a cart-wheel standing upright: rim in eight lengths, four spokes through, a hub
			for i in 8:
				var a := TAU * float(i) / 8.0
				k.box("wood", Vector3(cos(a) * 0.52, 0.55 + sin(a) * 0.52, 0), Vector3(0.09, 0.44, 0.09), Basis(Vector3.BACK, a), false, 0.6)
			for i in 4:
				k.box("wood", Vector3(0, 0.55, 0), Vector3(1.0, 0.05, 0.05), Basis(Vector3.BACK, PI * float(i) / 4.0), false, 0.7)
			k.box("iron", Vector3(0, 0.55, 0), Vector3(0.16, 0.16, 0.16), Basis(Vector3.BACK, PI * 0.25), false, 0.5)
		"place":
			pass
		_:
			push_error("QuestProps: no kind '%s'" % kind)
	if kind != "place":
		k.commit(h, "Body")
	_far(h)
	return h


static func _far(h: Node3D) -> void:
	for c in h.get_children():
		if c is GeometryInstance3D:
			var gi := c as GeometryInstance3D
			gi.visibility_range_end = FAR
			gi.visibility_range_end_margin = 6.0
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## r36: swing a bell prop (kind "bell") as if it had just been rung.
static func ring_bell(holder: Node, k := 1.0) -> void:
	if holder == null:
		return
	for c in holder.get_children():
		if c is Sway:
			(c as Sway).ring(k)


## A faint drift of motes over something a task wants found (one small emitter, warm).
static func glint(parent: Node3D, warm := true) -> GPUParticles3D:
	var col := Color(1.0, 0.78, 0.42, 0.7) if warm else Color(0.75, 0.82, 1.0, 0.6)
	var p := Vfx.emitter(col, {"count": 6, "life": 1.8, "speed": Vector2(0.04, 0.18), "size": 0.032, "gravity": -0.22, "radius": 0.22, "additive": true, "spread": 35.0, "dir": Vector3.UP})
	if p == null:
		return null
	p.name = "Glint"
	parent.add_child(p)
	p.position = Vector3(0, 0.15, 0)
	p.visibility_range_end = 30.0
	p.emitting = true
	return p


## The model art/models/props/<nm>.glb under `h` at `xf`: a MeshInstance3D a part `<Part>__<set>` in the
## kit's prop material for its set (StoneProps.mat), the lantern's glass lit (`lampglass`) or dark. Parts named `still` (a part
## prefix) stand at the holder's origin unturned (the staff's satchel stays on the ground while the staff leans).
static func _model(h: Node3D, nm: String, xf: Transform3D, lit := false, still := "") -> void:
	var ps := load("res://art/models/props/%s.glb" % nm) as PackedScene
	if ps == null:
		push_error("QuestProps: no %s.glb" % nm)
		return
	var root := ps.instantiate()
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var src := n as MeshInstance3D
		var nn := String(src.name)
		if not nn.contains("__") or src.mesh == null:
			continue
		var st := nn.get_slice("__", 1).get_slice(".", 0)
		if st == "lampglass" and not lit:
			st = "darkglass"
		var mi := MeshInstance3D.new()
		mi.name = nn.validate_node_name()
		mi.mesh = src.mesh
		mi.material_override = StoneProps.mat(st)
		h.add_child(mi)
		mi.transform = (Transform3D.IDENTITY if still != "" and nn.begins_with(still) else xf) * (src.transform as Transform3D)
	root.free()


static func _chalk(k: OssKit, at: Vector3, r: float) -> void:
	# a child's chalk circle: short thick strokes, not quite closed
	for i in 15:
		var a := TAU * float(i) / 16.0 + 0.2
		var b := Basis(Vector3.UP, -a)
		var p := at + Vector3(cos(a), 0.0, sin(a)) * (r + 0.015 * sin(float(i) * 2.3))
		k.box("plaster", p + Vector3.UP * 0.004, Vector3(0.03, 0.006, r * 0.42), b, false, 1.1)
