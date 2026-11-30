shader_type spatial;
// The Realm's rock library (art/models/rocks/<family>.glb, tools/blender/rocks/, docs/world_aaa/rocks_blender.md).
// Every variant is sculpted high in Blender and baked into its family's atlas (UV0):
//   atlas_n  RG tangent normal (the sculpt), B macro tone (strata bands, water-stain streaks; 1 neutral)
//   atlas_m  R ambient occlusion (ground contact included), G cavity (0 crevice .. 0.5 flat .. 1 arris), B moss macro mask
//            (where moss lives on this stone: tops, ledges, sheltered crevices). (The lichen is procedural: baked colonies read
//            as polka dots.)
// over a seamless 2 m tile of the stone (tile_albedo, tile_detail: RG normal, B roughness, A height), world triplanar so
// instances never share a patch. The style (granite, mossy, basalt, ash, chalk) is only these uniforms (rock_kit.gd STYLE).
// Moss: the baked mask where the stone stands as modelled, plus whatever faces up in the world. Weather: the world's one cover layer,
// core/weather/surface_cover.gdshaderinc (snow, water, ash, frost, char, embers per point; nothing on a clear night).
// The MultiMesh instance colour (COLOR) tints. Emission is capped (an ember crack peaks just over the glow threshold).
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://core/weather/surface_cover.gdshaderinc"

uniform sampler2D atlas_n : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D atlas_m : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D tile_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tile_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_detail : filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 tint_alt : source_color = vec3(0.86, 0.88, 0.96);   // macro variation partner
uniform float tile_scale = 0.5;           // repeats per metre: a tile is 2 m
uniform float detail_scale = 2.3;         // the finer second read of the tile's relief (near only)
uniform float normal_strength = 1.6;      // the baked sculpt (baked subtle: about +-0.07 in xy)
uniform float detail_strength = 0.5;
uniform float sharpness = 6.0;
uniform float rough_base = 0.86;
uniform float specular_amt = 0.4;
uniform float cavity_strength = 0.85;
uniform float tone_strength = 1.0;
uniform float albedo_gain = 1.6;         // the scan tile x cavity x AO x tone lands near 0.2: lifted to the old stones' ~0.35 (in the Realm at night they read as black masses)
uniform float moss_amount = 0.3;
uniform float moss_bias = 0.0;            // + = moss reaches further down the flanks
uniform vec3 moss_tint : source_color = vec3(1.0);
uniform float lichen_amount = 0.6;
uniform vec3 lichen_tint : source_color = vec3(0.3, 0.4, 0.36);   // teal-grey crustose lichen (some patches turn ochre)
uniform float ember = 0.0;
uniform vec3 ember_color : source_color = vec3(0.78, 0.17, 0.035);
uniform float ember_energy = 0.5;
uniform float soot = 0.0;
uniform float rim_amount = 0.2;
uniform float rim_tint_amt = 0.3;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

vec3 tri_w(vec3 n) {
	vec3 w = pow(abs(n), vec3(sharpness));
	return w / max(w.x + w.y + w.z, 1e-4);
}

vec2 unpack_xy(vec4 c, float s) {
	return (c.xy * 2.0 - 1.0) * s;
}

// whiteout blend of three planar RG normals (already read) onto the world normal n
vec3 tri_n(vec4 tx, vec4 ty, vec4 tz, vec3 n, vec3 w, float s) {
	vec2 ax = unpack_xy(tx, s);
	vec2 ay = unpack_xy(ty, s);
	vec2 az = unpack_xy(tz, s);
	vec3 nx = vec3(ax + n.zy, n.x);
	vec3 ny = vec3(ay + n.xz, n.y);
	vec3 nz = vec3(az + n.xy, n.z);
	return normalize(nx.zyx * w.x + ny.xzy * w.y + nz.xyz * w.z);
}

// cheap value noise (Hoskins hash): the macro tint, no texture read
float hash3(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fragment() {
	vec3 gn = normalize(wnrm);
	vec3 w = tri_w(gn);
	vec4 an = texture(atlas_n, UV);
	vec4 am = texture(atlas_m, UV);

	// the baked sculpt, tangent space -> world
	vec2 bxy = an.rg * 2.0 - 1.0;
	vec3 bn = vec3(bxy * normal_strength, sqrt(clamp(1.0 - dot(bxy, bxy), 0.0, 1.0)));
	vec3 nv = normalize(TANGENT * bn.x + BINORMAL * bn.y + NORMAL * bn.z);
	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(nv, 0.0)).xyz);

	// the stone's own surface: a 2 m tile, triplanar
	vec3 p = wpos * tile_scale;
	vec4 dx = texture(tile_detail, p.zy);
	vec4 dy = texture(tile_detail, p.xz);
	vec4 dz = texture(tile_detail, p.xy);
	vec4 d1 = dx * w.x + dy * w.y + dz * w.z;
	vec3 alb = (texture(tile_albedo, p.zy) * w.x + texture(tile_albedo, p.xz) * w.y + texture(tile_albedo, p.xy) * w.z).rgb;
	nw = tri_n(dx, dy, dz, nw, w, detail_strength);
	float near = 1.0 - smoothstep(18.0, 30.0, length(VERTEX));
	if (near > 0.0) {
		vec3 q = wpos * detail_scale;
		nw = tri_n(texture(tile_detail, q.zy), texture(tile_detail, q.xz), texture(tile_detail, q.xy), nw, w, detail_strength * 0.5 * near);
	}

	float macro = vnoise(wpos * 0.11) * 0.65 + vnoise(wpos * 0.37) * 0.35;
	vec3 col = alb * mix(tint_alt, tint, smoothstep(0.3, 0.7, macro));
	col *= mix(1.0, an.b, tone_strength) * 1.06;
	// cavity baked in a narrow band round 0.52 (pointiness): stretched so crevices go dark and worn arrises pale
	float cav = clamp((am.g - 0.52) * 2.6 + 0.5, 0.0, 1.0);
	col *= mix(1.0, mix(0.42, 1.3, cav), cavity_strength);
	col *= mix(0.68, 1.0, am.r);                          // the contact and crevice shade, in the colour too

	// crustose lichen: irregular patches grown together from smaller ones, on the exposed faces and arrises (not in the
	// crevices, not under moss), world space so no two stones share a patch. (The atlas's A lichen dots read as polka dots
	// at full size: unused.)
	// the finest lichen octave (6.7 cm) is under a pixel past ~15 m and sparkled in motion: near only (30 Nov, the visuals audit LL-54)
	float ln = vnoise(wpos * 2.3) * 0.55 + vnoise(wpos * 6.1) * 0.3 + (near > 0.0 ? mix(0.5, vnoise(wpos * 15.0), near) : 0.5) * 0.15;
	float lich = smoothstep(0.6, 0.68, ln + (macro - 0.5) * 0.3) * smoothstep(0.4, 0.62, cav) * lichen_amount;
	vec3 lc = mix(lichen_tint, lichen_tint * vec3(1.5, 1.2, 0.55), smoothstep(0.55, 0.8, vnoise(wpos * 0.9)));   // some go ochre
	col = mix(col, lc * (0.7 + 0.5 * d1.a), clamp(lich, 0.0, 1.0) * 0.85);

	// moss: the baked mask (while the stone stands about as modelled) and the world's up faces
	float moss = 0.0;
	if (moss_amount > 0.0) {
		vec3 mp = wpos * 0.9;
		vec4 mx = texture(moss_detail, mp.zy);
		vec4 my = texture(moss_detail, mp.xz);
		vec4 mz = texture(moss_detail, mp.xy);
		float mh = mx.a * w.x + my.a * w.y + mz.a * w.z;
		float up = nw.y + moss_bias + (mh - 0.5) * 0.45 + (d1.a - 0.5) * 0.3 + (macro - 0.5) * 0.4;
		moss = max(am.b * smoothstep(-0.2, 0.4, gn.y), smoothstep(0.55, 0.85, up) * 0.85);
		moss = smoothstep(0.3, 0.62, moss * moss_amount * (0.7 + 0.6 * mh));
		vec3 mcol = (texture(moss_albedo, mp.zy) * w.x + texture(moss_albedo, mp.xz) * w.y + texture(moss_albedo, mp.xy) * w.z).rgb;
		col = mix(col, mcol * moss_tint, moss);
		nw = normalize(mix(nw, tri_n(mx, my, mz, gn, w, 0.9), moss * 0.8));
	}

	// ash: soot, and a few cracks still alive
	float crack = smoothstep(0.3, 0.06, cav);
	col *= 1.0 - soot * (0.3 + 0.45 * crack);
	float glow = crack * smoothstep(0.55, 0.8, macro) * ember;
	col = mix(col, vec3(0.03, 0.02, 0.02), glow * 0.8);

	float rough = clamp(rough_base * (0.72 + 0.4 * d1.b) + moss * 0.08 - glow * 0.3, 0.0, 1.0);
	float spec = specular_amt * (1.0 - moss * 0.6);
	col *= COLOR.rgb * albedo_gain;
	vec3 wx = vec3(0.0);
	if (cover_any()) {
		// the weather's cover: cue (how cupped) from the cavity, stone soaks a little, a flat top holds a little water
		float metal = 0.0;
		cover_surface(cover_at(wpos), wpos, gn, 1.0 - cav, 0.6, 0.25, col, rough, metal, wx, nw);
	}

	ALBEDO = col;
	AO = am.r;
	AO_LIGHT_AFFECT = 0.15;                 // (0.35 left the moon-averted faces near ink: the ambient reaches the stone)
	ROUGHNESS = rough;
	SPECULAR = spec;
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	RIM = rim_amount * (1.0 - moss * 0.5);
	RIM_TINT = rim_tint_amt;
	float flick = 0.82 + 0.18 * sin(TIME * 1.3 + wpos.x * 1.7 + wpos.z * 1.1);
	EMISSION = ember_color * ember_energy * glow * glow * flick + wx;
}
