extends RefCounted
## THE AIR ANSWERS THE BODY (Luke, 28 Nov: "fix all": the air reacting to the wanderer; Ghost of Tsushima's player-made wind, Sucker
## Punch, GDC 2021). The grass already parts round him (push_pos, the trample field); the air did not: rain, snow, ash and embers only
## knew the weather's wind. One place now says where the air is being pushed and every air system reads it:
##   BODY   the wanderer (or the horse under him): his centre, how far his body sweeps the air (wider the faster he goes) and his
##          velocity. A walk barely bends the rain round his shoulders; a sprint, a roll or a dash parts it and drags a wake behind.
##   BLAST  the last few spell blasts, impacts and shock rings (Vfx.ring / scorch / impact call blast()): a ring of air thrown out
##          from the point that dies away over about half a second.
## Published as shader globals (project.godot [shader_globals]):
##   air_body   vec4  centre xyz, reach (m; 0 = no body)          air_vel    vec4  velocity xyz (m/s), speed
##   air_blast  vec4  centre xyz, radius of the front now (m)     air_blast_k float the blast's strength now (0 = none)
## Readers: weather_air.gdshader (the drop layers warp round them), and WeatherFx's near pools through two GPU particle attractors
## (node()). ReactiveWorld calls step() every frame with the pusher it already tracks; nothing here allocates per frame.
## Load by path (no class_name).

const BODY_R := 0.75                    ## m: the air a standing body holds aside
const BODY_R_SPD := 0.11                ## m more per m/s
const BLAST_LIFE := 0.55                ## s a blast's push lasts
const BLAST_SPEED := 9.0                ## m/s its front runs out at (to its radius x 1.6)

static var _body := Vector4(0.0, -500.0, 0.0, 0.0)
static var _vel := Vector4.ZERO
static var _blasts: Array[Vector4] = []      ## xyz, radius
static var _blast_t: Array[float] = []       ## age (s)
static var _blast_s: Array[float] = []       ## strength 0..1
static var _sent_k := -1.0


## A blast of air out from `at` (a spell landing, a shock ring, a heavy hit). radius: m it reaches; strength 0..1.
static func blast(at: Vector3, radius: float, strength := 1.0) -> void:
	if _blasts.size() >= 4:
		_blasts.remove_at(0)
		_blast_t.remove_at(0)
		_blast_s.remove_at(0)
	_blasts.append(Vector4(at.x, at.y, at.z, clampf(radius, 0.5, 12.0)))
	_blast_t.append(0.0)
	_blast_s.append(clampf(strength, 0.0, 1.5))


## Every frame, from ReactiveWorld: the wanderer's centre (world, about his chest) and his eased velocity. `on` false hides him
## (no wanderer, or he is roofed: the air indoors is still).
static func step(dt: float, centre: Vector3, vel: Vector3, on: bool) -> void:
	var spd := vel.length()
	_body = Vector4(centre.x, centre.y, centre.z, (BODY_R + BODY_R_SPD * minf(spd, 12.0)) if on else 0.0)
	_vel = Vector4(vel.x, vel.y, vel.z, spd if on else 0.0)
	RenderingServer.global_shader_parameter_set(&"air_body", _body)
	RenderingServer.global_shader_parameter_set(&"air_vel", _vel)
	# the strongest live blast is the one the shaders see (two at once are rare and the stronger hides the other)
	var best := -1
	var best_k := 0.0
	var i := 0
	while i < _blasts.size():
		_blast_t[i] += dt
		if _blast_t[i] > BLAST_LIFE:
			_blasts.remove_at(i)
			_blast_t.remove_at(i)
			_blast_s.remove_at(i)
			continue
		var k := _blast_s[i] * (1.0 - _blast_t[i] / BLAST_LIFE)
		if k > best_k:
			best_k = k
			best = i
		i += 1
	if best >= 0:
		var b := _blasts[best]
		var front := minf(BLAST_SPEED * _blast_t[best] + 0.4, b.w * 1.6)
		RenderingServer.global_shader_parameter_set(&"air_blast", Vector4(b.x, b.y, b.z, front))
		RenderingServer.global_shader_parameter_set(&"air_blast_k", best_k)
		_sent_k = best_k
	elif _sent_k != 0.0:
		RenderingServer.global_shader_parameter_set(&"air_blast_k", 0.0)
		_sent_k = 0.0


static func body() -> Vector4:
	return _body


static func velocity() -> Vector4:
	return _vel


## The live blast the attractors follow: xyz, front radius (w), and its strength in `out_k[0]`. Returns false when none.
static func live_blast(out: Array) -> bool:
	var best := -1
	var best_k := 0.0
	for i in _blasts.size():
		var k := _blast_s[i] * (1.0 - _blast_t[i] / BLAST_LIFE)
		if k > best_k:
			best_k = k
			best = i
	if best < 0:
		return false
	var b := _blasts[best]
	out.clear()
	out.append(Vector3(b.x, b.y, b.z))
	out.append(minf(BLAST_SPEED * _blast_t[best] + 0.4, b.w * 1.6))
	out.append(best_k)
	return true


static func reset() -> void:
	_blasts.clear()
	_blast_t.clear()
	_blast_s.clear()
	_body = Vector4(0.0, -500.0, 0.0, 0.0)
	_vel = Vector4.ZERO
	_sent_k = -1.0
