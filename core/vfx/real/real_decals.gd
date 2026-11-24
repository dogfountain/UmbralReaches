class_name RealDecals
extends RefCounted
## The procedural textures of the real-FX kit, generated once in code (no Blender, no import): the shared noise the smoke, haze
## and decals sample, and the scorch / crack / frost decal images. Built by RealFx.warm() behind the loading cover (a few
## milliseconds each); built lazily if a skill runs before the warm. Dropped by RealFx.release().
##
## noise():   128x128 seamless RGBA, four independent fbm channels (smoke body, detail, warp, haze).
## scorch / crack / frost: a pair per kind and element, `albedo` (the element's dark colour, alpha = coverage) and `glow` (the
##   emission: black where cold).
##   Cracks are rays with a drifting walk, tapering widths and two levels of branches: the break of stone under an impact.

const SIZE := 128

static var _noise: ImageTexture
static var _sets := {}                    ## "kind|key" -> [albedo ImageTexture, glow ImageTexture]
static var _masks := {}                   ## kind -> [coverage Image, glow Image]


static func release() -> void:
	_noise = null
	_sets.clear()
	_masks.clear()


static func noise() -> ImageTexture:
	if _noise != null:
		return _noise
	var chans: Array[Image] = []
	for i in 4:
		var f := FastNoiseLite.new()
		f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		f.seed = 1301 + i * 977
		f.frequency = 0.035
		f.fractal_type = FastNoiseLite.FRACTAL_FBM
		f.fractal_octaves = 4
		chans.append(f.get_seamless_image(SIZE, SIZE, false, false, 0.15, true))
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			img.set_pixel(x, y, Color(chans[0].get_pixel(x, y).r, chans[1].get_pixel(x, y).r, chans[2].get_pixel(x, y).r, chans[3].get_pixel(x, y).r))
	img.generate_mipmaps()
	_noise = ImageTexture.create_from_image(img)
	return _noise


## [albedo, glow] textures of a decal kind (&"scorch", &"crack" or &"frost") tinted for an element: the albedo is `albedo`'s
## colour with the kind's coverage as alpha, the glow is `glow`'s hue (normalised: the decal's emission_energy carries the HDR
## power). Masks are made once a kind; a tinted pair is cached by `key` (the element, or a custom colour's text).
static func textures(kind: StringName, key: String, albedo: Color, glow: Color) -> Array:
	var ck := "%s|%s" % [kind, key]
	if _sets.has(ck):
		return _sets[ck]
	if _sets.size() > 24:                 # bounded: the custom colours' pairs go first (the elements' are warmed at load and kept)
		for k: String in _sets.keys():
			if k.get_slice("|", 1).begins_with("c"):
				_sets.erase(k)
		if _sets.size() > 24:
			_sets.clear()
	var m := _mask(kind)
	var ma: Image = m[0]
	var mg: Image = m[1]
	var mx := maxf(glow.r, maxf(glow.g, maxf(glow.b, 0.001)))
	var gc := Color(glow.r / mx, glow.g / mx, glow.b / mx)
	var alb := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var glw := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var a := ma.get_pixel(x, y).a
			alb.set_pixel(x, y, Color(albedo.r, albedo.g, albedo.b, a))
			var g := mg.get_pixel(x, y).r
			glw.set_pixel(x, y, Color(gc.r * g, gc.g * g, gc.b * g, 1.0))
	var pair := [ImageTexture.create_from_image(alb), ImageTexture.create_from_image(glw)]
	_sets[ck] = pair
	return pair


## The coverage and glow masks of a kind: [Image (alpha), Image (red)].
static func _mask(kind: StringName) -> Array:
	if _masks.has(kind):
		return _masks[kind]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7001 + String(kind).hash() % 1000
	var alb := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var glw := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	alb.fill(Color(0, 0, 0, 0))
	glw.fill(Color(0, 0, 0, 1))
	match kind:
		&"crack":
			_blotch(alb, glw, rng, 0.55, 0.0, 0.0)
			_rays(alb, glw, rng, 11, 0.9, 2.4)
		&"frost":
			_blotch(alb, glw, rng, 0.8, 0.0, 0.0)
			_rays(alb, glw, rng, 22, 0.8, 1.2)
		_:
			_blotch(alb, glw, rng, 1.0, 1.0, 0.6)
	_masks[kind] = [alb, glw]
	return _masks[kind]


## A soot (or frost) blotch: fbm broken round a soft disc. `cover` its opacity, `glow` how much of its rim glows (a fresh burn).
static func _blotch(alb: Image, glw: Image, rng: RandomNumberGenerator, cover: float, glow: float, rim: float) -> void:
	var f := FastNoiseLite.new()
	f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	f.seed = rng.randi()
	f.frequency = 0.045
	f.fractal_type = FastNoiseLite.FRACTAL_FBM
	f.fractal_octaves = 4
	var half := float(SIZE) * 0.5
	for y in SIZE:
		for x in SIZE:
			var dx := (float(x) - half) / half
			var dy := (float(y) - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var n := f.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var edge := 1.0 - smoothstep(0.35 + 0.25 * n, 0.98, r)
			var a := clampf(edge * (0.55 + 0.6 * n), 0.0, 1.0) * cover
			if a <= 0.001:
				continue
			alb.set_pixel(x, y, Color(1, 1, 1, a))
			if glow > 0.0:
				var ring := exp(-pow((r - (0.55 + 0.2 * n)) * 5.0, 2.0)) * (0.4 + 0.8 * n)
				var g := clampf(ring * rim * glow + (1.0 - r) * 0.25 * glow * n, 0.0, 1.0)
				glw.set_pixel(x, y, Color(g, g, g, 1))


static func _rays(alb: Image, glw: Image, rng: RandomNumberGenerator, count: int, reach: float, width: float) -> void:
	var half := float(SIZE) * 0.5
	for i in count:
		var ang := TAU * float(i) / float(count) + rng.randf_range(-0.22, 0.22)
		_walk(alb, glw, rng, Vector2(half, half), ang, half * reach * rng.randf_range(0.6, 1.0), width, 2)


## One crack: a drifting walk that tapers, and may fork (depth levels of forks).
static func _walk(alb: Image, glw: Image, rng: RandomNumberGenerator, from: Vector2, ang: float, length: float, width: float, depth: int) -> void:
	var p := from
	var steps := int(length / 0.8)
	var half := float(SIZE) * 0.5
	for s in steps:
		var t := float(s) / float(maxi(steps, 1))
		ang += rng.randf_range(-0.12, 0.12)
		p += Vector2(cos(ang), sin(ang)) * 0.8
		var w := width * (1.0 - t * 0.75)
		var fall := 1.0 - smoothstep(0.7, 1.0, p.distance_to(Vector2(half, half)) / half)
		_dot(alb, glw, p, w, fall * (1.0 - t * 0.5))
		if depth > 0 and s > 6 and rng.randf() < 0.045:
			_walk(alb, glw, rng, p, ang + rng.randf_range(0.5, 1.0) * (1.0 if rng.randf() < 0.5 else -1.0), length * (1.0 - t) * 0.55, width * 0.6, depth - 1)


static func _dot(alb: Image, glw: Image, p: Vector2, w: float, k: float) -> void:
	var r := int(ceil(w)) + 1
	for oy in range(-r, r + 1):
		for ox in range(-r, r + 1):
			var x := int(p.x) + ox
			var y := int(p.y) + oy
			if x < 0 or y < 0 or x >= SIZE or y >= SIZE:
				continue
			var d := Vector2(float(ox), float(oy)).length()
			var v := clampf(1.0 - d / (w + 0.5), 0.0, 1.0) * k
			if v <= 0.0:
				continue
			var old := alb.get_pixel(x, y)
			alb.set_pixel(x, y, Color(1, 1, 1, maxf(old.a, v)))
			var og := glw.get_pixel(x, y).r
			var g := maxf(og, v * v)
			glw.set_pixel(x, y, Color(g, g, g, 1))
