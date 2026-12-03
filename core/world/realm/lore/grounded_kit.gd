extends OssKit
## (No class_name: const GroundedKit := preload("res://core/world/realm/lore/grounded_kit.gd").)
## An OssKit whose standing boxes reach the ground. LoreKit's builders set a box down at the height of one ground sample
## (a post, a stone course, a wall block, a headstone's base); on a slope its downhill side stood over the land with a gap under it
## (the grounding check's HANG). A box that is meant to stand on the land - its base within SEAT of the highest ground under
## it, upright, thick enough to be a block - is drawn (and collided) taller by the drop to the lowest ground under it, as a mason
## carries a footing down to the rock on the low side. A box that is stacked on another piece, or hangs (a lintel, a rail), has
## its base well over the ground and is left as it is.

const SEAT := 0.25            ## a base this near over the highest ground under it, or lower, is a base on the ground
const MIN_GAP := 0.05         ## the low side must be this far down before a footing is added
const MAX_DROP := 1.3         ## the deepest footing carried down (a cliff or a pit under a block is not the block's to fill)
const MAX_SPAN := 6.0         ## a box longer than this (a bridge deck, a long beam) spans the ground, it does not stand on it
const STEP := 0.6             ## ground samples this far apart over a box's base

const GroundSeat := preload("res://core/world/realm/ground_seat.gd")
const StoneProps := preload("res://core/world/realm/lore/stone_props.gd")

static var _block_mats := {}

var ground := Callable()      ## x, z -> y (GroundSeat.fast_fn()); empty: boxes are drawn as asked
var blocks := false           ## stone and wood boxes are drawn as the worn block / plank models (ss_block_*.glb, ss_plank_*.glb, scaled to the box, world-triplanar) over their kept colliders
var _bx: Array = []           ## [centre, size, basis, key] of the boxes drawn as blocks, placed at commit


## A kit for a builder that sets its boxes in WORLD coordinates (the kit's node sits at the origin): on the build's ground.
static func make() -> OssKit:
	var k: OssKit = (load("res://core/world/realm/lore/grounded_kit.gd") as GDScript).new()
	k.set("ground", GroundSeat.fast_fn())
	return k


func box(key: String, c: Vector3, size: Vector3, b := Basis.IDENTITY, solid := true, shade := 1.0) -> void:
	var grow := 0.0
	if size.x > 0.12 and size.y > 0.12 and size.z > 0.12 and key != "glow" and key != "coals":
		# every block DRAWN a few millimetres larger by its own hash: two blocks that met flush (a wall and its quoin, a course on a
		# course) no longer lay faces in one plane for the depth buffer to shimmer between. The collision keeps the size asked: grown
		# too, a Singing Stone took the ground under Perrin's kneeling spot (village_test, 22 Nov)
		grow = 0.003 + 0.006 * float(absi(hash(Vector3i((c * 50.0).round()))) % 1000) / 1000.0
	if ground.is_valid() and size.y > 0.05 and size.x < MAX_SPAN and size.z < MAX_SPAN and b.y.y > 0.95 and key != "glow" and key != "coals" and not key.begins_with("flame"):
		var ex := b.x.normalized()
		var ey := b.y.normalized()
		var ez := b.z.normalized()
		var h := size.abs() * 0.5
		var ybot := c.y - absf(ex.y) * h.x - absf(ey.y) * h.y - absf(ez.y) * h.z
		var gmin := INF
		var gmax := -INF
		var nx := clampi(ceili(h.x * 2.0 / STEP), 1, 8)
		var nz := clampi(ceili(h.z * 2.0 / STEP), 1, 8)
		for i in nx + 1:
			for j in nz + 1:
				var q := c + ex * (h.x * (2.0 * float(i) / float(nx) - 1.0)) + ez * (h.z * (2.0 * float(j) / float(nz) - 1.0))
				var y: float = ground.call(q.x, q.z)
				gmin = minf(gmin, y)
				gmax = maxf(gmax, y)
		# and it must stand OUT of the land: a capstone or a roof slab in a mound (its top under the land's surface) is not a block on
		# the ground; carried down it filled the barrow's passage and the hidden stair behind the spill (secrets_test, 22 Nov)
		var ytop := c.y + absf(ex.y) * h.x + absf(ey.y) * h.y + absf(ez.y) * h.z
		if ybot - gmax <= SEAT and ytop > gmax + 0.1 and ybot - gmin > MIN_GAP and ybot - gmin <= MAX_DROP:
			var drop := ybot - gmin + 0.04
			c -= ey * (drop * 0.5)
			size.y += drop
	elif ground.is_valid() and size.y > 0.05 and size.x < MAX_SPAN and size.z < MAX_SPAN and b.y.y <= 0.95 and b.y.y > 0.3 and not _slender(key):
		_skirt_tilted(key, c, size, b, shade)
	var fam := _family(key) if blocks and visual else ""
	# (30 Nov, the tour's TOUR-8: the shed by Hearthward's gate) a wood PANEL (thin, under 0.25 m, and its middle side over 0.6 m: a
	# wall of boards, a door, a floor) is no plank: drawn as one, the model's split, tapered ends became a ragged top with a black gap
	# under the roof
	var thin := minf(size.x, minf(size.y, size.z))
	if fam == "wood" and thin < 0.25 and size.x + size.y + size.z - maxf(size.x, maxf(size.y, size.z)) - thin > 0.6:
		fam = ""
	# (1 Dec, the tour: the Almonry's walls and gables read as giant rounded jars with streaked faces) a stone box over 2.4 m on a side is
	# a wall run or a slab, not a block: the 1 m worn block stretched to it swelled its rounded edges to a barrel's and smeared its grain
	# (tour part C 237: the chapel's buttress blocks, 0.75-0.9 x 1.8-2.4 m, were still jars) nor one over 0.6 m stretched over 1.8 times its thinnest side (its sill and plinth courses: black capsules)
	var longest := maxf(size.x, maxf(size.y, size.z))
	if fam == "stone" and (longest > 2.4 or (longest > 0.6 and longest > 1.8 * minf(size.x, minf(size.y, size.z)))):
		fam = ""
	if fam != "" and minf(size.x, minf(size.y, size.z)) > (0.14 if fam == "stone" else 0.07):
		_bx.append([c, size + Vector3.ONE * grow, b, key, fam])         # (drawn the grown size: two blocks that meet flush never share a face plane)
		visual = false
		super.box(key, c, size, b, solid, shade)
		visual = true
		return
	if grow > 0.0 and solid and visual:
		visual = false
		super.box(key, c, size, b, true, shade)                          # the collision (and the solids list) at the size asked
		visual = true
		super.box(key, c, size + Vector3.ONE * grow, b, false, shade)    # the drawn block, grown
	else:
		super.box(key, c, size + Vector3.ONE * grow, b, solid, shade)


## The unit model's scale and turn for a box of `size`: a plank (ss_plank_*: lofted along its own y, split and tapered at y +-0.5,
## tools/blender/secret_sites.py plank()) is turned so its length runs along the box's longest side, the split ends at a beam's
## ends (30 Nov: a horizontal beam had them on its top and bottom faces); a block is scaled as it stands.
static func _along(fam: String, size: Vector3) -> Basis:
	if fam != "wood" or (size.y >= size.x and size.y >= size.z):
		return Basis.from_scale(size)
	if size.x >= size.z:
		# model y -> the box's x (model x -> its -y): det +1
		return Basis(Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)) * Basis.from_scale(Vector3(size.y, size.x, size.z))
	# model y -> the box's -z (model z -> its y): det +1
	return Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)) * Basis.from_scale(Vector3(size.x, size.z, size.y))


## Which model family draws a box of this material: dressed / rough stone, or timber (the lore kit's own keys included); "" stays a box.
static func _family(key: String) -> String:
	if key == "stone" or key == "lore_tstone" or key == "lore_moss" or key == "lore_ashlar" or key == "lore_rock" or key == "lore_rubble" or key == "ruin_big":
		return "stone"
	if key == "wood" or key == "lore_beam" or key == "lamp_wood" or key == "wood_big":
		return "wood"
	return ""


## The tint a key's old material carried (the models are drawn in the family's one triplanar material, tinted).
static func _tint(key: String) -> Color:
	match key:
		"lore_moss": return Color(0.82, 1.0, 0.8)
		"lore_ashlar": return Color(1.1, 1.08, 1.05)
		"lamp_wood": return Color(1.25, 1.1, 1.0)
		"lore_beam": return Color(1.05, 1.0, 0.95)
	return Color.WHITE


## Materials of pieces that lean on purpose (beams, planks, cloth, paper): not given a footing.
static func _slender(key: String) -> bool:
	for w: String in ["beam", "wood", "paper", "rune", "cloth", "thatch", "char", "slate", "plaster", "iron", "glow", "coals", "flame", "leaf", "bone"]:
		if key.contains(w):
			return true
	return false


## A tilted block (a rubble stone, a leaning headstone, a fallen block) rests on its lowest corner; on a slope the uphill side stands
## clear of the ground. An upright block of its own footprint, carried down from just under the lowest corner to the lowest ground
## under the box, is the stone's buried foot.
func _skirt_tilted(key: String, c: Vector3, size: Vector3, b: Basis, shade: float) -> void:
	var h := size.abs() * 0.5
	var lowest := INF
	var gmin := INF
	var gmax := -INF
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var q := c + b.x * (h.x * sx) + b.y * (h.y * sy) + b.z * (h.z * sz)
				lowest = minf(lowest, q.y)
				if sy < 0.0:
					var y: float = ground.call(q.x, q.z)
					gmin = minf(gmin, y)
					gmax = maxf(gmax, y)
	if lowest - gmax > SEAT or lowest - gmin <= MIN_GAP or lowest - gmin > MAX_DROP:
		return
	var top := lowest + 0.12
	var bot := gmin - 0.04
	var yaw := atan2(b.x.z, b.x.x)
	var foot := Vector3(minf(size.x, size.z) * 0.6, top - bot, minf(size.x, size.z) * 0.6)
	super.box(key, Vector3(c.x, (top + bot) * 0.5, c.z), foot, Basis(Vector3.UP, -yaw), false, shade * 0.9)


## The kit's commit, then the stone boxes drawn as blocks: one MultiMesh per model variant, the unit block scaled to each box.
func commit(parent: Node3D, body_name := "Body") -> int:
	var n := super.commit(parent, body_name)
	if _bx.is_empty():
		return n
	var groups := {}                  # "family|tint" -> [[xf], [xf], [xf]] by model variant
	for it: Array in _bx:
		var bs: Basis = (it[2] as Basis).orthonormalized() * _along(String(it[4]), it[1] as Vector3)
		var gk := "%s|%s" % [it[4], (_tint(String(it[3]))).to_html(false)]
		if not groups.has(gk):
			groups[gk] = [[], [], []]
		((groups[gk] as Array)[absi(hash(Vector3i(((it[0] as Vector3) * 10.0).round()))) % 3] as Array).append(Transform3D(bs, it[0] as Vector3))
	_bx.clear()
	for gk: String in groups:
		var fam := gk.get_slice("|", 0)
		if not _block_mats.has(gk):
			var m := StoneProps.mat("hewn" if fam == "stone" else "timber").duplicate() as StandardMaterial3D
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3.ONE * (0.45 if fam == "stone" else 0.9)
			m.uv1_triplanar_sharpness = 4.0
			m.albedo_color = Color.html(gk.get_slice("|", 1))
			_block_mats[gk] = m
		for v in 3:
			var list: Array = (groups[gk] as Array)[v]
			if list.is_empty():
				continue
			var d := StoneProps.info("ss_%s_%s.glb" % ["block" if fam == "stone" else "plank", "abc"[v]])
			for part: Dictionary in (d.parts as Array):
				var mmi := OssKit.multimesh(part.mesh as Mesh, list, _block_mats[gk] as Material, false)
				mmi.name = "%s_%s" % ["Blocks" if fam == "stone" else "Planks", "abc"[v]]
				mmi.visibility_range_end = 120.0
				mmi.visibility_range_end_margin = 10.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				mmi.set_meta("site_owned", true)
				parent.add_child(mmi)
				n += 1
	return n
