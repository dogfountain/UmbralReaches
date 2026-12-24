extends MeshInstance3D
## A fire's far read (polish, 21 Nov: Hearthward's fire at 230 m was a tiny warm dot): a soft column of lit smoke standing over a
## lit brazier, warm from below, thin and tall, fading out towards the top. Unshaded additive card turning about the vertical
## (no light, no shadow, no fog), clear within 35 m (the fire's own flames and light take over) and full from 90 m, gone again by FAR_CUT. Hidden
## while the brazier is unlit, and while the camera is within NEAR_CUT or past FAR_CUT of it. Load by path (no class_name).

const H := 90.0
const W := 26.0
## m: inside this the column adds nothing (the shader's fade begins at 35 m), but the card was drawn all the same: at the spawn (3 m
## from it) the 26 x 90 m additive card stood across a third of the screen running two noise stacks a pixel for nothing (perf
## regression, 21 Nov). Hidden there (no fade: there is nothing to fade).
const NEAR_CUT := 34.0
## The shader's fade out ends here: short of the camera's far plane (FarDetail.VIEW_FAR, 420 m), which cut the column off at full strength.
const FAR_CUT := 410.0
const SHADER := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
uniform vec3 warm : source_color = vec3(1.0, 0.52, 0.10);
uniform vec3 smoke : source_color = vec3(0.24, 0.26, 0.32);
uniform float strength = 0.30;
global uniform vec2 wind_dir;
global uniform float wind_strength;
varying flat float v_lean;        // how far the wind carries the top across the card, seen from here
void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 to_cam = INV_VIEW_MATRIX[3].xyz - centre;
	to_cam.y = 0.0;
	vec3 f = normalize(to_cam + vec3(0.0001, 0.0, 0.0));
	vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), f));
	vec3 world = centre + r * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	v_lean = clamp(dot(wind_dir, r.xz) * (0.04 + 0.4 * wind_strength), -0.24, 0.24);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) { return vnoise(p) * 0.55 + vnoise(p * 2.1 + 3.7) * 0.3 + vnoise(p * 4.3 + 9.1) * 0.15; }
void fragment() {
	float h = 1.0 - UV.y;                                   // 0 at the fire, 1 at the top
	// the column widens as it rises and leans away down the wind, its curl slow
	float wid = mix(0.07, 0.30, pow(h, 0.8));
	float lean = v_lean * h + 0.05 * sin(h * 4.2 + TIME * 0.11);
	float x = (UV.x - 0.5 - lean) / wid;                    // -1 .. 1 across the column
	// past |x| 2.3 the bell below is under 0.001 whatever the noise does: the card's pixels out there add nothing and skip both
	// noise stacks (perf regression, 21 Nov: ~a third of the card free)
	if (abs(x) > 2.3) {
		ALBEDO = vec3(0.0);
	} else {
	// billows: noise that climbs with time, stretched along the column, drifting sideways as it rises
	vec2 np = vec2(x * 1.7 + sin(h * 3.0 - TIME * 0.2) * 0.5, h * 2.4 - TIME * 0.16);
	float n = fbm(np);
	float n2 = fbm(np * 1.9 + vec2(4.0, -TIME * 0.11));
	// (14 Dec, the visual audit 4: the column was a plateau of full density between two thresholded sides, a flat-lit curtain with
	// straight edges from the side and a strip from above.) A round column has no side: a bell across it, its middle pushed about
	// by the billows so the bell wanders and breaks, the billows thinning it from inside. Nothing is thresholded: no edge.
	float xb = x + (n - 0.5) * 1.1;
	float d = exp(-xb * xb * 1.3) * clamp(0.25 + 1.5 * n2 * n, 0.0, 1.0);
	// thick at the fire, thinning all the way up (smoke spreads as it widens): gone well under the card's top
	d *= smoothstep(0.0, 0.07, h) * pow(1.0 - smoothstep(0.05, 0.9, h), 1.6);
	// and to nothing at the card's sides (30 Nov tour, 152: past mid-height the leaning, widening column is wider than the card)
	d *= smoothstep(0.0, 0.22, UV.x) * smoothstep(0.0, 0.22, 1.0 - UV.x);
	// lit from below by the fire: warm only near it, then smoke the moon lights (a cool grey: the old warm grey added pink to the night)
	float lit = 1.0 - smoothstep(0.02, 0.24, h);
	vec3 col = mix(smoke, warm, lit * lit);
	float glow = mix(0.55, 1.35, lit);
	vec3 to_cam = CAMERA_POSITION_WORLD - NODE_POSITION_WORLD;
	float dist = length(to_cam);
	float near = smoothstep(35.0, 90.0, dist) * (1.0 - smoothstep(320.0, 410.0, dist));
	// seen from above the upright card is a strip lying on the roofs: it goes as the eye climbs over the fire (whole to ~22 degrees,
	// gone by ~40)
	float over = 1.0 - smoothstep(0.37, 0.64, to_cam.y / max(dist, 1.0));
	ALBEDO = col * d * glow * strength * near * over * (0.92 + 0.08 * sin(TIME * 2.1 + n * 6.0));
	}
}"""

var brazier: Node
var _said := false


func _ready() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(W, H)
	q.center_offset = Vector3(0.0, H * 0.5, 0.0)
	mesh = q
	var sh := Shader.new()
	sh.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	extra_cull_margin = 60.0
	ignore_occlusion_culling = true
	visibility_range_end = 0.0
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _process(_delta: float) -> void:
	if brazier != null and is_instance_valid(brazier):
		var cam := get_viewport().get_camera_3d()
		var d2 := cam.global_position.distance_squared_to(global_position) if cam != null else 10000.0
		var shown := bool(brazier.get("lit")) and d2 > NEAR_CUT * NEAR_CUT and d2 < FAR_CUT * FAR_CUT
		if visible != shown:
			visible = shown
		if not _said:
			_said = true
			print("FAR_PLUME %s lit %s at %s" % [brazier.name, bool(brazier.get("lit")), global_position])
