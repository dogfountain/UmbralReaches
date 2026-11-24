shader_type spatial;
// THE HOLLOW ONE'S HARD PARTS (core/enemy/shade.gd): the cracked bone mask and its jaw and teeth, the crown of fused bone and
// blackened iron, the long arms and hands, the halo's shards of bone and dark glass. Baked in Blender (tools/blender/shade_aaa.py):
// albedo, normal, ORM, emission (the violet light in the mask's and the crown's cracks, inside the glass shards).
//  - the emission breathes slowly; `glow` scales it (the Shade brightens it as it closes on you)
//  - a faint cold rim so the pale bone reads against the night
//  - `dissolve` (per instance, 0..1): light eats it in patches with violet-white burning edges
render_mode depth_draw_opaque;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D emit_tex : source_color, hint_default_black, filter_linear_mipmap;
uniform vec3 glow_col : source_color = vec3(0.62, 0.3, 1.0);
uniform float glow_energy = 3.0;
uniform vec3 rim_col : source_color = vec3(0.45, 0.55, 0.9);
uniform float rim_energy = 0.16;
uniform vec3 burn_col = vec3(2.2, 0.9, 3.6);
instance uniform float dissolve = 0.0;
instance uniform float glow = 1.0;
instance uniform float cold_rim = 0.0;   // the jaw and teeth: a faint cold edge so they read inside the hood
uniform vec3 cold_col : source_color = vec3(0.45, 0.72, 1.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float n = vnoise(UV * 22.0) * 0.6 + vnoise(UV * 61.0 + 3.7) * 0.4;
	float edge = n - dissolve * 1.15;
	if (edge < 0.0) {
		discard;
	}
	vec3 orm = texture(orm_tex, UV).rgb;
	ALBEDO = texture(albedo_tex, UV).rgb;
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.7;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float breath = 0.8 + 0.2 * sin(TIME * 1.7) + 0.08 * sin(TIME * 5.3);
	vec3 e = texture(emit_tex, UV).rgb;
	float ember = (1.0 - smoothstep(0.0, 0.08, edge)) * step(0.02, dissolve);
	float fres2 = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	EMISSION = e * glow_col * glow_energy * glow * breath + rim_col * rim_energy * fres + burn_col * ember
		+ cold_col * cold_rim * (0.05 + 0.35 * fres2) * glow;
}
