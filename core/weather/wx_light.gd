extends RefCounted
## THE WEATHER'S LIGHT, PUBLISHED (Luke, 24 Nov: "the light has to tie into all the weather, the weather should produce various different
## lighting types as well"; docs/world_aaa/weather_lighting.md). Every frame the director calls step(): the `light` blocks of the kinds at
## the camera (weather_kinds.gd) are blended by their weights onto the clear night (WxState.LIGHT_CLEAR) and the result eased into
## WxState.light, so the lighting system that renders it never sees a step. The flash fields are not eased (a bolt's light is its own
## envelope, weather_bolts.gd); local_lights are kept by WxState.set_local. Blend rules per field: multipliers (key_mul, ambient_mul,
## shaft_mul, fire_mul, lamp_flicker, and the surfaces' wet_spec, sparkle and ember) multiply each kind's lerp from 1; colours and directions lerp toward each kind by its weight
## (weakest first, so the strongest wins); additive terms (fog_density_add, exposure_bias, fog_aniso, fog_emission, sky_emission) sum by
## weight; cloud_cover and cloud_speed take the strongest. The aurora's ambient rolls slowly between green and violet.
## Static; the target dictionary is reused frame to frame.

const WxState := preload("res://core/weather/wx_state.gd")
const Kinds := preload("res://core/weather/weather_kinds.gd")

const MUL := ["key_mul", "ambient_mul", "shaft_mul", "fire_mul", "lamp_flicker", "wet_spec", "sparkle", "ember"]
const LERP := ["key_color", "ambient_tint", "fog_albedo", "sky_dir", "sky_tint"]
const ADD := ["fog_density_add", "exposure_bias", "fog_aniso", "sky_emission"]
const ADD_COL := ["fog_emission"]
const MAX := ["cloud_cover", "cloud_speed"]

static var _t := {}
static var _order: Array = []
static var _clock := 0.0
static var _gather := 0.0               ## time since the targets were last blended (20 Hz: the 0.8 s ease below carries them smooth)
const GATHER_EVERY := 0.05


static func step(dt: float) -> void:
	_clock += dt
	_gather += dt
	if _t.is_empty() or _gather >= GATHER_EVERY:
		_gather = 0.0
		_blend_targets()
	_ease_published(dt)


## The kinds' light blocks blended onto the clear night (the target of the ease), 20 Hz: the weights it reads are themselves eased over 0.6 s.
static func _blend_targets() -> void:
	var clear: Dictionary = WxState.LIGHT_CLEAR
	if _t.is_empty():
		for k: String in clear:
			if k != "local_lights":
				_t[k] = clear[k]
	for k: String in MUL:
		_t[k] = 1.0
	for k: String in LERP:
		_t[k] = clear[k]
	for k: String in ADD:
		_t[k] = clear[k]
	_t["fog_emission"] = Color(0, 0, 0)
	for k: String in MAX:
		_t[k] = clear[k]
	_t["cloud_dir"] = WxState.dir
	# weakest first: the strongest kind's colours win
	_order.clear()
	for id: String in WxState.w:
		# insertion by weight (a handful of kinds at most; no sort callable per frame)
		var at := _order.size()
		while at > 0 and float(WxState.w[_order[at - 1]]) > float(WxState.w[id]):
			at -= 1
		_order.insert(at, id)
	for id: String in _order:
		if not Kinds.KINDS.has(id):
			continue
		var we := clampf(float(WxState.w[id]), 0.0, 1.0)
		var li: Dictionary = Kinds.f(id, "light", {})
		if li.is_empty():
			continue
		for k: String in MUL:
			if li.has(k):
				_t[k] = float(_t[k]) * lerpf(1.0, float(li[k]), we)
		for k: String in LERP:
			if li.has(k):
				var v: Variant = li[k]
				if k == "ambient_tint" and id == "aurora_storm":
					var roll := 0.5 + 0.5 * sin(_clock * 0.21)
					v = Color(0.8, 1.25, 1.0).lerp(Color(1.05, 0.8, 1.3), roll)
				if v is Color:
					_t[k] = (_t[k] as Color).lerp(v, we)
				else:
					_t[k] = (_t[k] as Vector3).lerp(v, we)
		for k: String in ADD:
			if li.has(k):
				_t[k] = float(_t[k]) + float(li[k]) * we
		if li.has("fog_emission"):
			var fe: Color = li.fog_emission
			var c: Color = _t["fog_emission"]
			_t["fog_emission"] = Color(c.r + fe.r * we, c.g + fe.g * we, c.b + fe.b * we)
		for k: String in MAX:
			if li.has(k):
				var base := float(clear[k])
				_t[k] = maxf(float(_t[k]), lerpf(base, float(li[k]), we))
	if (_t["sky_dir"] as Vector3).length() > 0.001:
		_t["sky_dir"] = (_t["sky_dir"] as Vector3).normalized()


## Ease (0.8 s) into the published state every frame; the flash is the bolts' own envelope.
static func _ease_published(dt: float) -> void:
	var k := 1.0 - exp(-dt / 0.8)
	var L: Dictionary = WxState.light
	var moved := false
	for key: String in _t:
		var cur: Variant = L.get(key, _t[key])
		var want: Variant = _t[key]
		var nv: Variant
		if cur is float:
			nv = lerpf(cur, float(want), k)
		elif cur is Color:
			nv = (cur as Color).lerp(want, k)
		elif cur is Vector3:
			nv = (cur as Vector3).lerp(want, k)
		elif cur is Vector2:
			nv = (cur as Vector2).lerp(want, k)
		else:
			nv = want
		if not moved and not is_same(nv, cur):
			moved = true
		L[key] = nv
	if moved:
		WxState.light_rev += 1
	L["flash"] = WxState.flash
	L["flash_dir"] = WxState.flash_dir
	L["flash_color"] = WxState.flash_col
