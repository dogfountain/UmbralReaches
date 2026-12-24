extends RefCounted
## THE SORROW'S FLOW MAP (Luke, 24 Nov: water AAA, "today it mostly sits still"). One low-resolution RGBA8 map over the river's bounds,
## baked once when the fen water is laid (realm_land.gd _pools, next to water_tint.gd) and read by realm_water.gdshader:
##   R, G  the flow direction along the centreline (0.5 + 0.5 * x, z), smoothed over +-6 m of arc so bends turn gently
##   B     the speed, 0..3 x (a base 1.0 = ~1.2 m/s): faster at narrows (the measured width of the water against its median),
##         slower in the pool above a weir, a fast tumble at each weir's drop and for ~12 m below it (RIVER_STEPS)
##   A     the river's weight: 1 on the line, 0 beyond ~1.2 half-widths (the shader fades flow, foam streaks and eddies by it)
## Cell 3 m, bilinear. The bake is ~15k nearest-point reads (blocks far from the river are skipped by one coarse read) and the width
## probes read RealmLand.in_water (loaded by path), so it must run after the pool grid is set. No class_name: preload by path. Nothing per frame:
## everything else is shader maths. The tier (LightingQuality.water_q) is a uniform, refreshed when Settings changes.

const BASE_SHADER := "res://world/realm/realm_water.gdshader"          ## Low: no reflection of the scene
const SSR_SHADER := "res://world/realm/realm_water_ssr.gdshader"       ## Medium, High: the scene mirrored (screen-space)
const CELL := 3.0
const BLOCK := 12.0
const NEAR := 30.0                               ## m: a texel farther than this from the line stays empty
const SPEED_MAX := 3.0

static var _tex: ImageTexture
static var _rect := Vector4()
static var _ripples: NoiseTexture2D
static var _lace: NoiseTexture2D
static var _mats: Array = []
static var _hooked := false


## Sets the flow map, its rect and the water tier on a realm_water material (anything else is ignored).
static func apply(mat: Material) -> void:
	if not (mat is ShaderMaterial):
		return
	if _tex == null:
		_bake()
	var sm := mat as ShaderMaterial
	sm.set_shader_parameter("flow_tex", _tex)
	sm.set_shader_parameter("flow_rect", _rect)
	_tier(sm)
	_mats.append(weakref(sm))
	if not _hooked:
		_hooked = true
		Settings.changed.connect(_refresh)


## The water tier on a material (the fall's pool uses realm_water without the flow map).
static func apply_tier(mat: Material) -> void:
	if mat is ShaderMaterial:
		_tier(mat as ShaderMaterial)
		_mats.append(weakref(mat))
		if not _hooked:
			_hooked = true
			Settings.changed.connect(_refresh)


## The surface's two patterns (realm_water.gdshaderinc: rip(), lace()): the ripples' normal map and the foam's lace, tiling, with mipmaps.
## NoiseTexture2D makes them once on its own thread while the loading cover is up (~0.1 s and ~0.4 s there; nothing in play, 2.4 MB).
static func patterns() -> Array:
	if _ripples == null:
		var f := FastNoiseLite.new()
		f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		f.seed = 7
		f.frequency = 0.02
		f.fractal_octaves = 3
		f.fractal_gain = 0.38
		_ripples = _pattern(f)
		_ripples.as_normal_map = true
		_ripples.bump_strength = 12.0
		var g := FastNoiseLite.new()
		g.noise_type = FastNoiseLite.TYPE_CELLULAR
		g.seed = 3
		g.frequency = 0.035
		g.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
		g.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		g.fractal_octaves = 3
		g.fractal_gain = 0.6
		g.domain_warp_enabled = true
		g.domain_warp_amplitude = 14.0
		g.domain_warp_frequency = 0.03
		_lace = _pattern(g)
		_lace.invert = true
	return [_ripples, _lace]


static func _pattern(noise: FastNoiseLite) -> NoiseTexture2D:
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.seamless_blend_skirt = 0.15
	t.generate_mipmaps = true
	t.noise = noise
	return t


## Water under a roof (a cistern, a cave's pool, a drowned hall, the Ossuary's pit): the Realm's own water, its ripples slow, the room mirrored
## in it and its bed seen through it, with no sky, wind or rain on it. `tint` is its hue (its darkness is the shader's).
static func still(tint: Color, deep := Color(0.012, 0.03, 0.04)) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(BASE_SHADER) as Shader
	m.set_shader_parameter("indoors", 1.0)
	m.set_shader_parameter("tint_force", Vector4(tint.r, tint.g, tint.b, 1.0))
	m.set_shader_parameter("deep_color", deep)
	m.set_shader_parameter("sky_strength", 0.05)
	m.set_shader_parameter("far_sky", 0.0)
	m.set_shader_parameter("shore_foam", 0.35)
	m.set_shader_parameter("ripple", 0.09)
	m.set_shader_parameter("bio_gain", 0.0)
	apply_tier(m)
	return m


static func _tier(sm: ShaderMaterial) -> void:
	sm.render_priority = -1            # drawn before every other blended thing: the Realm's water is one sheet sorted by its middle, so by the Realm's middle it was
	                                   # laid over the mist, sparks and rain that stood farther off than that and in front of it
	# the scene's reflection (Medium and High) is its own variant of the shader: reading the screen costs a copy of it each frame
	# whether or not a branch uses it, so Low draws the shader that never asks (realm_water.gdshader). Parameters carry over.
	var want := SSR_SHADER if LightingQuality.water_q() >= 1 else BASE_SHADER
	var cur := sm.shader
	if cur != null and String(cur.resource_path) in [BASE_SHADER, SSR_SHADER] and String(cur.resource_path) != want:
		var keep := {}
		for u: Dictionary in cur.get_shader_uniform_list():
			keep[String(u.name)] = sm.get_shader_parameter(String(u.name))
		sm.shader = load(want) as Shader
		for k: String in keep:
			if keep[k] != null:
				sm.set_shader_parameter(k, keep[k])
	sm.set_shader_parameter("ripple_tex", patterns()[0])
	sm.set_shader_parameter("lace_tex", patterns()[1])
	sm.set_shader_parameter("water_q", LightingQuality.water_q())
	sm.set_shader_parameter("bio_on", 1.0 if LightingQuality.WATER_BIO[LightingQuality.tier()] else 0.0)


static func _refresh() -> void:
	var live: Array = []
	for w: WeakRef in _mats:
		var m := w.get_ref() as ShaderMaterial
		if m != null:
			_tier(m)
			live.append(w)
	_mats = live


static func _pt(s: float) -> Vector2:
	var ss: PackedFloat32Array = RealmLayout._rv_s
	var rv: PackedVector2Array = RealmLayout._rv
	s = clampf(s, 0.0, ss[ss.size() - 1])
	var lo := 0
	var hi := ss.size() - 1
	while lo < hi:
		var mid := (lo + hi) >> 1
		if ss[mid] < s:
			lo = mid + 1
		else:
			hi = mid
	var i := clampi(lo - 1, 0, ss.size() - 2)
	var f := clampf((s - ss[i]) / maxf(ss[i + 1] - ss[i], 0.0001), 0.0, 1.0)
	return rv[i].lerp(rv[i + 1], f)


## The water's width across the line at arc s (m), probed every 1.5 m out to 22 m each side by RealmLand.in_water.
static func _width(s: float) -> float:
	var c := _pt(s)
	var t := (_pt(s + 4.0) - _pt(s - 4.0)).normalized()
	var perp := Vector2(-t.y, t.x)
	var land: GDScript = load("res://core/world/realm/realm_land.gd")      # (by path: realm_land preloads this file)
	var w := 0.0
	for side: float in [-1.0, 1.0]:
		var k := 0.0
		while k < 22.0 and land.in_water(c.x + perp.x * side * k, c.y + perp.y * side * k):
			k += 1.5
		w += k
	return maxf(w, 3.0)


static func _bake() -> void:
	RealmLayout.prepare()
	var pts: Array = RealmLayout.RIVER.pts
	var x0 := -590.0
	var x1 := -230.0
	var z0 := 1e9
	var z1 := -1e9
	for p: Vector2 in pts:
		z0 = minf(z0, p.y)
		z1 = maxf(z1, p.y)
	z0 -= 40.0
	z1 += 40.0
	var nx := int(ceil((x1 - x0) / CELL))
	var nz := int(ceil((z1 - z0) / CELL))
	# speed by the measured width along the line (every 6 m of arc), smoothed
	var ss: PackedFloat32Array = RealmLayout._rv_s
	var total: float = ss[ss.size() - 1]
	var m := int(total / 6.0) + 2
	var widths := PackedFloat32Array()
	for i in m:
		widths.append(_width(float(i) * 6.0))
	var sorted := widths.duplicate()
	sorted.sort()
	var median: float = sorted[sorted.size() / 2]
	var spd := PackedFloat32Array()
	spd.resize(m)
	for i in m:
		var sw := 0.0
		var cnt := 0.0
		for j in range(maxi(i - 2, 0), mini(i + 3, m)):
			sw += widths[j]
			cnt += 1.0
		spd[i] = clampf(median / (sw / cnt), 0.6, 1.9)
	var img := Image.create(nx, nz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.5, 0.5, 0.0, 0.0))
	var steps: Array = RealmLayout.RIVER_STEPS
	var bz := int(ceil(BLOCK / CELL))
	for bj in range(0, nz, bz):
		for bi in range(0, nx, bz):
			var cx := x0 + (float(bi) + bz * 0.5) * CELL
			var cz := z0 + (float(bj) + bz * 0.5) * CELL
			if RealmLayout.river_near(cx, cz).x > NEAR + BLOCK * 0.71:
				continue
			for j in range(bj, mini(bj + bz, nz)):
				for i in range(bi, mini(bi + bz, nx)):
					var x := x0 + (float(i) + 0.5) * CELL
					var z := z0 + (float(j) + 0.5) * CELL
					var rn := RealmLayout.river_near(x, z)
					if rn.x > NEAR:
						continue
					var s := rn.z
					var d := (_pt(s + 6.0) - _pt(s - 6.0)).normalized()
					var hw := maxf(RealmLayout.river_w(s), 1.0)
					var a := 1.0 - smoothstep(0.55, 1.25, rn.x / hw)
					var si := clampi(int(s / 6.0), 0, m - 2)
					var sp: float = lerpf(spd[si], spd[si + 1], s / 6.0 - float(si))
					for st: Array in steps:
						var dz := rn.y - float(st[0])           # z of the line there: + is downstream
						var pool := smoothstep(-18.0, -8.0, dz) * (1.0 - smoothstep(-5.0, -2.0, dz))
						var tw := 2.5 if dz < 2.0 else 7.0
						var drop := exp(-pow((dz - 2.0) / tw, 2.0))
						sp = lerpf(sp, sp * 0.55, pool)
						sp = maxf(sp, drop * (1.4 + float(st[1]) * 5.0))
					img.set_pixel(i, j, Color(0.5 + 0.5 * d.x, 0.5 + 0.5 * d.y, clampf(sp / SPEED_MAX, 0.0, 1.0), a))
	_tex = ImageTexture.create_from_image(img)
	_rect = Vector4(x0, z0, float(nx) * CELL, float(nz) * CELL)
