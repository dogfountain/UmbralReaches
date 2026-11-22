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

var ground := Callable()      ## x, z -> y (GroundSeat.fast_fn()); empty: boxes are drawn as asked


## A kit for a builder that sets its boxes in WORLD coordinates (the kit's node sits at the origin): on the build's ground.
static func make() -> OssKit:
	var k: OssKit = (load("res://core/world/realm/lore/grounded_kit.gd") as GDScript).new()
	k.set("ground", GroundSeat.fast_fn())
	return k


func box(key: String, c: Vector3, size: Vector3, b := Basis.IDENTITY, solid := true, shade := 1.0) -> void:
	if ground.is_valid() and size.y > 0.05 and size.x < MAX_SPAN and size.z < MAX_SPAN and b.y.y > 0.95 and key != "glow" and not key.begins_with("flame"):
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
		if ybot - gmax <= SEAT and ybot - gmin > MIN_GAP and ybot - gmin <= MAX_DROP:
			var drop := ybot - gmin + 0.04
			c -= ey * (drop * 0.5)
			size.y += drop
	super.box(key, c, size, b, solid, shade)
