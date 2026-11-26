shader_type spatial;
render_mode cull_disabled, diffuse_burley, world_vertex_coords;
// Alpha-cut ground cover of the Blender flora: ferns, heather, tall grass, reeds, cattails and seed heads (tools/blender/flora/
// flora_ground.py; docs/world_aaa/flora_blender.md). The grass's own blades are solid geometry and draw in flora_blades.gdshader (26 Nov,
// no discard: the 144 fps order); the uniforms, varyings and the whole vertex stage (wind, feet, trample, distance fade, weather cover)
// are shared in flora_grass_core.gdshaderinc, so the two cannot drift apart.
#include "res://core/world/realm/flora/flora_grass_core.gdshaderinc"
uniform float alpha_cut = 0.4;
uniform float mip_boost = 0.3;

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	vec2 sz = vec2(textureSize(albedo_tex, 0));
	vec2 dx = dFdx(UV * sz);
	vec2 dy = dFdy(UV * sz);
	float lod = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
	float a0 = clamp(t.a * (1.0 + lod * mip_boost), 0.0, 1.0);
	bool clear = !cover_any();
	if (a0 < alpha_cut) {
		discard;                            // (the scissor's own test, taken here: a tuft card is 70 % empty texels, and they now skip everything below)
	}
	vec3 tr = texture(trans_tex, UV).rgb;
	vec3 c = t.rgb * tint * COLOR.rgb * vmul;
	vec3 emis = vec3(0.0);
	if (vc0.y > 0.0) {
		emis = mix(glow_ember, glow_wisp, vc0.z) * (tr.b * vc0.y) * glow_k * (0.8 + 0.2 * sin(TIME * 1.1 + wpos.x * 3.0 + wpos.z * 2.0));
	}
	float rough = roughness;
	float alpha_k = 1.0;
	float covered = 0.0;
	if (cover_any()) {
		Cover cv = cover_at(wpos);
		cv.gy = -1000.0;
		vec3 c0 = c;
		// the tips face the sky most; a blade the snow laid flat faces it all along
		float up = clamp(mix(0.35, 1.0, UV2.x) + smoothstep(0.1, 0.9, cv.a.r) * 0.5, 0.0, 1.0);
		cover_foliage(cv, wpos, up, c, alpha_k, emis, rough);
		covered = clamp(length(c - c0) * 2.5, 0.0, 1.0);
	}
	ALPHA = a0 * alpha_k;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	float cam_d = distance(wpos, CAMERA_POSITION_WORLD);
	if (cam_d < near_fade) {
		float ign = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (smoothstep(near_fade * 0.4, near_fade, cam_d) < ign) {
			discard;
		}
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	float occ = mix(1.0 - occl_k, 1.0, vc0.x);
	ALBEDO = c;
	AO = occ;
	AO_LIGHT_AFFECT = 0.5;
	ROUGHNESS = rough;
	SPECULAR = spec;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = 0.6 * (1.0 - 0.7 * covered);
	float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
	BACKLIGHT = backlight * tr.r * occ * mix(c, vec3(lum) * vec3(1.05, 1.0, 0.8), 0.3) * (1.0 - 0.85 * covered);
	EMISSION = emis;
}
