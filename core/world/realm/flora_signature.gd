extends RefCounted
## Each region's own flower (the world pass: "lavender everywhere" is over). The flowers' plants are one family of
## meshes and one purple texture; the colour of a place is a multiplier on that texture, so each region gets its
## own signature hue: the Lanternwood's cold blue bells, the Southwood's rust-orange, Fallowmere's poppies, the
## Reedmere's marsh gold, the Cairns' pale grey-white, the Nave's sick teal, the Kings' Barrows' ling pink, the
## Greyfell's snow-white, the Arches' broom yellow, Lastlight's warm cream; in the old valley the glade's moon-white,
## the moor's gorse gold, the holds' heather magenta, the fen's marsh blue. Anywhere else the plain purple stays.
## A per-cell colour (4 m cells, like the grass tint in RealmFlora._tc) blended over 20 m at a region's edge: computed
## once per Realm build (cached with the flora), nothing at runtime. No class_name: preload by path.

## [rect, multiplier] (the texture is a violet near (0.5, 0.3, 0.8): the multiplier is chosen for the result)
const TABLE := [
	[Rect2(-555.0, -91.5, 165.0, 177.0), Color(0.45, 1.25, 1.65)],        # the Lanternwood: cold blue bells
	[Rect2(138.0, 343.5, 255.0, 237.0), Color(1.75, 1.3, 0.38)],           # the Southwood: rust and amber
	[Rect2(-330.0, 343.5, 192.0, 237.0), Color(1.9, 0.38, 0.45)],         # Fallowmere: poppy red
	[Rect2(-555.0, 337.5, 225.0, 243.0), Color(1.9, 1.9, 0.45)],          # the Reedmere: marsh gold
	[Rect2(390.0, 334.5, 165.0, 246.0), Color(1.9, 1.9, 2.0)],            # the Thousand Cairns: pale grey-white
	[Rect2(390.0, 127.5, 165.0, 207.0), Color(0.4, 1.6, 1.35)],            # the Drowned Nave: sick teal
	[Rect2(-555.0, 85.5, 165.0, 252.0), Color(1.6, 0.62, 1.0)],           # the Kings' Barrows: ling pink
	[Rect2(-555.0, -241.5, 165.0, 150.0), Color(1.85, 1.9, 2.0)],         # the Greyfell: snow-white
	[Rect2(-138.0, 343.5, 276.0, 237.0), Color(1.7, 1.5, 0.28)],           # the Long Arches: broom yellow
	[Rect2(390.0, -76.5, 165.0, 204.0), Color(1.8, 1.5, 1.0)],            # Lastlight: warm cream
	[Rect2(-87.0, -19.5, 60.0, 60.0), Color(1.7, 1.8, 2.0)],               # the glade: moon-white
	[Rect2(186.0, -115.5, 46.5, 159.0), Color(1.9, 1.75, 0.4)],            # the moor: gorse gold
	[Rect2(-195.0, -34.5, 36, 36), Color(1.55, 0.5, 1.05)],            # the Rooted Holds: heather magenta
	[Rect2(78.0, -106.5, 84.0, 60.0), Color(0.7, 1.3, 1.9)],               # the barrow fen: marsh blue
]
const FEATHER := 20.0


static var _grid := PackedColorArray()
const X0 := -380.0
const Z0 := -160.0
const NX := 190
const NZ := 140


## The hue at (x, z): looked up in a 4 m grid built on first use (350k rect tests once, not one per flower).
static func flower_tint(x: float, z: float) -> Color:
	return preload("res://core/world/realm/flora_palette.gd").mul(2, x, z)      # by region id now (flora_palette.gd); the rect TABLE is retired


static func _old_flower_tint(x: float, z: float) -> Color:
	if _grid.is_empty():
		_grid.resize(NX * NZ)
		for j in NZ:
			for i in NX:
				_grid[j * NX + i] = _compute(X0 + float(i) * 4.0, Z0 + float(j) * 4.0)
	return _grid[clampi(roundi((z - Z0) / 4.0), 0, NZ - 1) * NX + clampi(roundi((x - X0) / 4.0), 0, NX - 1)]


static func _compute(x: float, z: float) -> Color:
	var col := Color(1.0, 1.0, 1.0)
	for e: Array in TABLE:
		var r: Rect2 = e[0]
		var dx := maxf(maxf(r.position.x - x, x - r.end.x), 0.0)
		var dz := maxf(maxf(r.position.y - z, z - r.end.y), 0.0)
		var w := 1.0 - smoothstep(0.0, FEATHER, sqrt(dx * dx + dz * dz))
		if w > 0.0:
			col = col.lerp(e[1] as Color, w)
	return col
