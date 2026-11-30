// THE SLEEPER's sculpted body (tools/blender/wonder_sleeper.py; Luke, 22 Nov: "if the orange is suppose to be lava it's terrible").
// The stone is the hewn set (WestKit.mat("hewn")'s textures) laid triplanar over the sculpt in the model's own space, tinted by the
// vertex colour (weathering, moss, soot, occlusion). Its fire is the realm's one lava (lava_look.gdshaderinc): the model's UV
// carries each vertex's seam value (x: 1 in a seam, 0.5 at its edge) and heat (y), so a seam's edge is a clean contour across the
// faces, the molten rock in it glows in the lake's own ramp and crawls slowly, and a dim rim of heat lies on the crust beside it.
// force_lava = 1: the whole surface is molten (the furnace's gem and the flue's mouth in sleeper_hearths.glb).
// (30 Nov, the assets audit: lava in every seam netted the body in orange at night, black lumpy tubes, and the figure was lost.
// The heat is masked now to where the fire lives: round the heart (its fissures over the chest), the eyes and the visor's breaths,
// the flue's mouth and the bowl in the hand (HOT, the model's own frame: tools/blender/wonder_sleeper.py HEART and pools). Every
// other seam is a cold groove, a shade darker than the stone, so the anatomy reads by the moon and a rim, not by a net of light.)
shader_type spatial;
render_mode diffuse_burley, cull_disabled;   // (both sides, 29 Nov: the sculpt has a few open seams on its back; the sky showed through slivers of them)

#include "res://world/zones/lava_look.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile = 3.8;                  // metres per texture repeat: the colossal tier's (the_sleeper.gd sets WK.TILE_COLOSSAL)
uniform float normal_strength = 0.45;      // WestKit's hewn normal_scale
uniform float force_lava = 0.0;
uniform float forced_heat = 0.85;
uniform float rim_amount = 0.35;           // the moon's edge on the cold stone: the silhouette carries the figure
// where the fire lives, in the model's frame: xyz the centre, w the radius (it fades over the outer third)
const vec4 HOT[5] = vec4[5](vec4(3.5, 8.0, 17.0, 10.0), vec4(-3.3, 14.4, 42.5, 3.2), vec4(3.3, 14.4, 42.5, 3.2),
	vec4(5.0, 24.8, 13.5, 2.2), vec4(41.0, 10.35, 22.0, 2.8));

varying vec3 opos;
varying vec3 onrm;

float h31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h31(i), h31(i + vec3(1, 0, 0)), f.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), f.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	opos = VERTEX;
	onrm = NORMAL;
}

void fragment() {
	vec3 n = normalize(onrm);
	vec3 bw = pow(abs(n), vec3(4.0));
	bw /= (bw.x + bw.y + bw.z);
	vec2 ux = opos.zy / tile;
	vec2 uy = opos.xz / tile;
	vec2 uz = opos.xy / tile;
	vec3 alb = texture(albedo_tex, ux).rgb * bw.x + texture(albedo_tex, uy).rgb * bw.y + texture(albedo_tex, uz).rgb * bw.z;
	vec3 orm = texture(orm_tex, ux).rgb * bw.x + texture(orm_tex, uy).rgb * bw.y + texture(orm_tex, uz).rgb * bw.z;
	// triplanar normals, whiteout blend (each plane's tangent normal swizzled onto the surface normal)
	vec3 tx = texture(normal_tex, ux).xyz * 2.0 - 1.0;
	vec3 ty = texture(normal_tex, uy).xyz * 2.0 - 1.0;
	vec3 tz = texture(normal_tex, uz).xyz * 2.0 - 1.0;
	tx.xy *= normal_strength;
	ty.xy *= normal_strength;
	tz.xy *= normal_strength;
	tx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
	ty = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
	tz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	vec3 nb = normalize(tx.zyx * bw.x + ty.xzy * bw.y + tz.xyz * bw.z);

	float a = mix(UV.x, 1.0, force_lava);
	float heat0 = mix(UV.y, forced_heat, force_lava);
	float hot = force_lava;
	for (int i = 0; i < 5; i++) {
		hot = max(hot, 1.0 - smoothstep(HOT[i].w * 0.66, HOT[i].w, distance(opos, HOT[i].xyz)));
	}
	float seam = smoothstep(0.47, 0.55, a);
	float lava = seam * hot;
	float cold = seam * (1.0 - hot);
	float rim = smoothstep(0.26, 0.5, a) * (1.0 - seam) * hot;
	// the molten rock crawls: slow noise drifting through it, hotter in the seam's middle
	float fl = vnoise(opos * 0.55 + vec3(0.0, -TIME * 0.22, TIME * 0.07)) * 0.65 + vnoise(opos * 1.7 - vec3(TIME * 0.15)) * 0.35;
	float heat = clamp(heat0 * (0.7 + 0.5 * fl) * mix(0.8, 1.08, smoothstep(0.6, 0.95, a)), 0.0, 1.0);

	vec3 stone = alb * COLOR.rgb;
	ALBEDO = mix(mix(stone, stone * 0.45, cold), LAVA_CRUST, max(lava, rim * 0.55));
	ROUGHNESS = mix(orm.g, 0.55, lava);
	AO = mix(orm.r, 1.0, lava) * (1.0 - 0.35 * cold);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(mix(nb, n, lava), 0.0)).xyz);
	EMISSION = lava_glow(heat) * lava + lava_glow(heat * 0.45) * rim * 0.18;
	RIM = rim_amount * (1.0 - lava);
	RIM_TINT = 0.55;
}
