shader_type spatial;
render_mode cull_disabled, diffuse_burley, world_vertex_coords;
// The grass's solid blades (26 Nov, the 144 fps order; tools/blender/flora/flora_ground.py blade_solid): every blade is a tapering strip
// of real geometry, so this shader draws OPAQUE: no ALPHA, no scissor, no discard anywhere. On a tile-based GPU (Apple) any discard
// switches hidden-surface removal off for the draw, and the alpha-cut tuft cards behind one another were all shaded: that was 1.0 ms of
// the 2.1 the undergrowth cost at Fallowmere (native 1440, Cinematic). The wind, the feet, the trample, the distance fade, the
// near / far LOD swap and the weather's cover are flora_grass.gdshader's own (flora_grass_core.gdshaderinc); the weather's thinning and
// the camera's near fade are laid into the vertices there (FLORA_SOLID) instead of into the alpha.
#define FLORA_SOLID
#include "res://core/world/realm/flora/flora_grass_core.gdshaderinc"

void fragment() {
	vec3 alb = texture(albedo_tex, UV).rgb;
	vec3 tr = texture(trans_tex, UV).rgb;
	vec3 c = alb * tint * COLOR.rgb * vmul;
	vec3 emis = vec3(0.0);
	if (vc0.y > 0.0) {
		emis = mix(glow_ember, glow_wisp, vc0.z) * (tr.b * vc0.y) * glow_k * (0.8 + 0.2 * sin(TIME * 1.1 + wpos.x * 3.0 + wpos.z * 2.0));
	}
	float rough = roughness;
	float covered = 0.0;
	if (cover_any()) {
		Cover cv = cover_at(wpos);
		cv.gy = -1000.0;
		vec3 c0 = c;
		float alpha_k = 1.0;            // (the thinning is in the vertices)
		// the tips face the sky most; a blade the snow laid flat faces it all along
		float up = clamp(mix(0.35, 1.0, UV2.x) + smoothstep(0.1, 0.9, cv.a.r) * 0.5, 0.0, 1.0);
		cover_foliage(cv, wpos, up, c, alpha_k, emis, rough);
		covered = clamp(length(c - c0) * 2.5, 0.0, 1.0);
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
