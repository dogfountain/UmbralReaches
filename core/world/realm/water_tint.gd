extends RefCounted
## EACH REGION'S WATER (Luke, 24 Nov: "extremely vibrant but still dark fantasy"): one low-resolution colour map of the whole Realm
## (an 8 m cell a texel, RGB8, built once from RealmLayout.region_at when the fen water is laid) that realm_water.gdshader reads as a
## tint on its albedo and on the sky it mirrors: teal in the fen and the mere, sapphire by default, amethyst under the Thornwood,
## grave blue at the barrows, silver on the downs, ember-ash at the rift and the foundry. Deep colours; the water stays dark.
## No class_name: preload by path. Nothing per frame: the map is a shader uniform.

const CELL := 8.0

const BY_BIOME := {
	"fen": Color(0.0, 0.62, 0.55), "oldforest": Color(0.36, 0.16, 0.7), "ruin": Color(0.12, 0.24, 0.8), "ash": Color(0.42, 0.2, 0.2),
	"crag": Color(0.1, 0.4, 0.7), "glade": Color(0.0, 0.6, 0.6), "heath": Color(0.2, 0.36, 0.7), "meadow": Color(0.08, 0.34, 0.7),
}
const BY_REGION := {
	"fen": Color(0.0, 0.66, 0.5), "mere": Color(0.0, 0.58, 0.62), "reedmere": Color(0.05, 0.62, 0.45), "stillwater": Color(0.04, 0.24, 0.88),
	"barrows": Color(0.08, 0.22, 0.85), "ossuary": Color(0.40, 0.62, 0.80), "necropolis": Color(0.1, 0.22, 0.8), "nave": Color(0.0, 0.55, 0.7),
	"downs": Color(0.42, 0.56, 0.8), "cairns": Color(0.42, 0.56, 0.8), "plinth": Color(0.42, 0.56, 0.8),
	"thornwood": Color(0.38, 0.16, 0.72), "henge": Color(0.5, 0.16, 0.45), "rift": Color(0.46, 0.38, 0.36), "foundry": Color(0.52, 0.26, 0.14),
	"fallmtn": Color(0.0, 0.62, 0.66),       # the plunge pool's own hue (fall_water.gd tint_force): the river leaves the pool in it and eases to its own
}

static var _tex: ImageTexture
static var _rect := Vector4()


## Sets the map on the water material (a ShaderMaterial; anything else is ignored).
static func apply(mat: Material) -> void:
	if not (mat is ShaderMaterial):
		return
	if _tex == null:
		var b: Rect2 = RealmLayout.BOUNDS
		var nx := int(ceil(b.size.x / CELL))
		var nz := int(ceil(b.size.y / CELL))
		var img := Image.create(nx, nz, false, Image.FORMAT_RGB8)
		for j in nz:
			for i in nx:
				var r := RealmLayout.region_at(b.position.x + (float(i) + 0.5) * CELL, b.position.y + (float(j) + 0.5) * CELL)
				var c := Color(0.08, 0.3, 0.7)
				if not r.is_empty():
					c = BY_REGION.get(String(r.get("id", "")), BY_BIOME.get(String(r.get("biome", "")), c))
				img.set_pixel(i, j, c)
		_tex = ImageTexture.create_from_image(img)
		_rect = Vector4(b.position.x, b.position.y, float(nx) * CELL, float(nz) * CELL)
	(mat as ShaderMaterial).set_shader_parameter("tint_tex", _tex)
	(mat as ShaderMaterial).set_shader_parameter("tint_rect", _rect)
