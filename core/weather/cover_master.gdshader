shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// THE MASTER WORLD MATERIAL WITH THE WEATHER'S COVER (core/weather/cover_materials.gd turns each StandardMaterial3D of the world's props,
// buildings and models into this, its parameters copied). The same PBR terms as the engine's BaseMaterial3D shader for the features it
// keeps (albedo colour x texture x vertex colour, roughness and metallic with texture channels, specular, normal map, AO, emission add or
// multiply, UV1 scale and offset, alpha scissor), then the cover (core/weather/surface_cover.gdshaderinc): snow on what faces up, rain
// darkening and pooling on flat tops, ash, scorch, frost, dust, and the rest. Characters (cover_mode 1) take the people's version: snow on
// shoulders and hoods, wet cloth, ash dusting. The converter rewrites the render_mode line, the texture filter and the two defines below.
// #define COVER_SCISSOR
// #define COVER_VCOL
// #define COVER_TRI
// #define COVER_TRI_WORLD
// #define COVER_RIM
// #define COVER_CLOTH
#include "res://core/weather/surface_cover.gdshaderinc"
#ifdef COVER_CLOTH
#include "res://core/world/reactive/cloth_free.gdshaderinc"
#endif

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D texture_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float roughness = 1.0;
uniform sampler2D texture_roughness : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 rough_ch = vec4(0.333, 0.333, 0.333, 0.0);
uniform float metallic = 0.0;
uniform sampler2D texture_metallic : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 metallic_ch = vec4(0.333, 0.333, 0.333, 0.0);
uniform float specular = 0.5;
uniform bool use_normal = false;
uniform sampler2D texture_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_scale = 1.0;
uniform bool use_ao = false;
uniform sampler2D texture_ao : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 ao_ch = vec4(1.0, 0.0, 0.0, 0.0);
uniform float ao_light_affect = 0.0;
uniform bool use_emission = false;
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 1.0;
uniform sampler2D texture_emission : source_color, hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool emission_mul = false;
uniform vec3 uv1_scale = vec3(1.0);
uniform vec3 uv1_offset = vec3(0.0);
uniform float uv1_blend_sharpness = 1.0;
uniform float alpha_scissor = 0.5;
uniform int cover_mode = 0;               // 0 a prop or building, 1 a character (skinned), 2 no cover
uniform float cover_pool = 0.35;          // how much standing water a flat top of it gathers (0..1)
uniform float micro = 0.0;                // close-up grain, 0 none (cover_materials.gd: a material's "cover_micro" meta): sand and clots where its map runs out of texels
uniform float rim = 0.0;                  // the engine's lit rim, only in the COVER_RIM variants (24 Dec: a rim kept the kit's masonry, thatch, bronze and bones out of the weather)
uniform float rim_tint = 0.5;
uniform float rough_min = 0.0;            // > 0: a bake that came out glossy (cover_materials.gd GLOSSY): its roughness moved up into rough_min .. 1, metal left as it is
uniform float plain = 0.0;                // 0..1 for a material with no map of its own (cover_materials.gd): pits and rust on metal, a mottle and grain on the rest
uniform float calm = 0.0;                 // 0..1 of the albedo map's contrast taken out, toward its own mean ("cover_calm"): a stained plaster whose blots pattern a facade

varying vec3 cv_wp;
varying vec3 cv_wn;
varying vec3 cv_tp;
varying vec3 cv_tw;
varying vec3 cv_op;

// a texture as BaseMaterial3D reads it: by UV, or triplanar (local or world: the code-built stone kits) as its own shader does
vec4 cv_tex(sampler2D s, vec2 uv, vec3 tp, vec3 tw) {
#ifdef COVER_TRI
	return texture(s, tp.xy) * tw.z + texture(s, tp.xz) * tw.y + texture(s, tp.zy * vec2(-1.0, 1.0)) * tw.x;
#else
	return texture(s, uv);
#endif
}

// sand and clots for a surface a pace from the eye (micro): value noise on the three world planes, weighted by the facing
float cv_grain(vec3 wp, vec3 wn, float f) {
	vec3 w = wn * wn;
	return cv_noise(wp.zy * f) * w.x + cv_noise(wp.xz * f) * w.y + cv_noise(wp.xy * f) * w.z;
}

void vertex() {
#ifdef COVER_TRI
	TANGENT = normalize(vec3(0.0, 0.0, -1.0) * abs(NORMAL.x) + vec3(1.0, 0.0, 0.0) * abs(NORMAL.y) + vec3(1.0, 0.0, 0.0) * abs(NORMAL.z));
	BINORMAL = normalize(vec3(0.0, 1.0, 0.0) * abs(NORMAL.x) + vec3(0.0, 0.0, -1.0) * abs(NORMAL.y) + vec3(0.0, 1.0, 0.0) * abs(NORMAL.z));
#ifdef COVER_TRI_WORLD
	// the world normal by the normal matrix (30 Nov tour, 83-97: mat3(MODEL_MATRIX) * NORMAL, as BaseMaterial3D does, is unnormalised
	// and skewed by a non-uniform scale: the kits' unit blocks stretched to a 16 m spire or a 3 m wall turned their worn faces' normals
	// upward, the top projection took the walls and drew them as vertical streaks)
	cv_tw = pow(abs(normalize(transpose(inverse(mat3(MODEL_MATRIX))) * NORMAL)), vec3(uv1_blend_sharpness));
	cv_tp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz * uv1_scale + uv1_offset;
#else
	cv_tw = pow(abs(NORMAL), vec3(uv1_blend_sharpness));
	cv_tp = VERTEX * uv1_scale + uv1_offset;
#endif
	cv_tw /= dot(cv_tw, vec3(1.0));
	cv_tp *= vec3(1.0, -1.0, 1.0);
#else
	cv_tp = vec3(0.0);
	cv_tw = vec3(0.0);
#endif
	UV = UV * uv1_scale.xy + uv1_offset.xy;
	cv_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	cv_op = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));      // (metres in its own frame: it turns and swings with the thing)
	cv_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
#ifdef COVER_CLOTH
	// the world's cloth in the wind (cloth_free.gd: the vertex colour's alpha says how free it hangs)
	if (COLOR.a < 0.998) {
		cv_wn = normalize(transpose(inverse(mat3(MODEL_MATRIX))) * NORMAL);      // (a banner is a unit cloth stretched: the plain product above turns its folds to face the ground)
		cv_wp += cloth_free(cv_wp, VERTEX, MODEL_MATRIX, COLOR.a, cv_wn);
		VERTEX = (inverse(MODEL_MATRIX) * vec4(cv_wp, 1.0)).xyz;
		NORMAL = normalize(transpose(mat3(MODEL_MATRIX)) * cv_wn);
	}
#endif
}

void fragment() {
	vec4 a = albedo * cv_tex(texture_albedo, UV, cv_tp, cv_tw);
	if (calm > 0.0) {
		a.rgb = mix(a.rgb, albedo.rgb * textureLod(texture_albedo, vec2(0.5), 12.0).rgb, calm);       // (its smallest mip is its mean)
	}
	vec3 alb = a.rgb;
#ifdef COVER_VCOL
	alb *= COLOR.rgb;
#endif
#ifdef COVER_SCISSOR
	ALPHA = a.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
#endif
	float rough = roughness * dot(cv_tex(texture_roughness, UV, cv_tp, cv_tw), rough_ch);
	float met = metallic * dot(cv_tex(texture_metallic, UV, cv_tp, cv_tw), metallic_ch);
	rough = mix(rough, mix(rough_min, 1.0, rough), 1.0 - met);
	if (micro > 0.0) {
		// (15 Dec, the visual audit of 14 Dec, item 22: a daubed wall a pace from the eye was a smear of magnified texels, its stains
		// soft blots.) Sand to 3.5 m and clots to 9 m, in the albedo and the roughness; nothing past that, where they would shimmer.
		float md = length(VERTEX);
		if (md < 9.0) {
			vec3 mn = normalize(cv_wn);
			float fine = cv_grain(cv_wp, mn, 140.0) - 0.5;
			float clot = cv_grain(cv_wp + vec3(3.7), mn, 31.0) - 0.5;
			float mk = micro * ((1.0 - smoothstep(1.2, 3.5, md)) * fine * 0.5 + (1.0 - smoothstep(3.0, 9.0, md)) * clot * 0.34);
			alb *= 1.0 + mk;
			rough = clamp(rough - mk * 0.5, 0.0, 1.0);
		}
	}
	if (plain > 0.0) {
		// a flat colour is plastic: old metal is pitted and rusts in its patches, horn, rope and hide are mottled and dull unevenly
		float pd = length(VERTEX);
		vec3 on = normalize(cv_wn);
		float broad = cv_grain(cv_op, on, 6.0);
		float pit = mix(0.5, cv_grain(cv_op + vec3(1.7), on, 46.0), 1.0 - smoothstep(6.0, 16.0, pd));
		float mid = cv_grain(cv_op + vec3(5.1), on, 17.0);
		float wear = broad * 0.45 + mid * 0.3 + pit * 0.25;
		float rust = smoothstep(0.46, 0.64, wear) * smoothstep(0.2, 0.4, met) * plain;
		// a yellow metal does not rust: it browns, and greens in its hollows
		vec3 crust = alb.r > alb.b * 1.6 && alb.r > 0.12 ? mix(alb * 0.3, vec3(0.045, 0.085, 0.066), smoothstep(0.35, 0.65, mid)) : vec3(0.085, 0.036, 0.016);
		alb = mix(alb * mix(1.0, 0.5 + 0.9 * wear, plain), crust * (0.7 + 0.7 * pit), rust * 0.75);
		rough = clamp(mix(rough + (0.5 - pit) * 0.3 * plain, 0.92, rust), 0.05, 1.0);
		met *= 1.0 - rust * 0.85;
		if (pd < 9.0) {
			vec3 an = abs(on);
			vec2 gr = cv_noise_grad((an.x > an.y && an.x > an.z ? cv_op.zy : (an.y > an.z ? cv_op.xz : cv_op.xy)) * 46.0) * 0.14 * plain * (1.0 - smoothstep(3.0, 9.0, pd));
			vec3 t1 = an.y > 0.9 ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), on));
			NORMAL = normalize(NORMAL - (VIEW_MATRIX * vec4(t1 * gr.x + cross(on, t1) * gr.y, 0.0)).xyz);
		}
	}
	vec3 emis = vec3(0.0);
	if (use_emission) {
		vec3 et = cv_tex(texture_emission, UV, cv_tp, cv_tw).rgb;
		emis = (emission_mul ? emission.rgb * et : emission.rgb + et) * emission_energy;
	}
	float ao = 1.0;
	if (use_ao) {
		ao = dot(cv_tex(texture_ao, UV, cv_tp, cv_tw), ao_ch);
		AO = ao;
		AO_LIGHT_AFFECT = ao_light_affect;
	}
	float nm_depth = normal_scale;
	float rim_k = 1.0;
	if (cover_mode < 2 && cover_any()) {
		vec3 gn = normalize(cv_wn) * (FRONT_FACING ? 1.0 : -1.0);
		Cover c = cover_at(cv_wp);
		vec3 a0 = alb;
		vec3 n = gn;
		if (cover_mode == 1) {
			cover_character(c, cv_wp, gn, mix(0.3, 1.0, rough) * (1.0 - met), alb, rough, emis);
		} else {
			cover_surface(c, cv_wp, gn, use_ao ? (1.0 - ao) * 0.9 : 0.2, (1.0 - met) * mix(0.45, 1.0, rough), cover_pool, alb, rough, met, emis, n);
		}
		// where the cover lies (its colour changed the surface) its own normal and smoothness win over the model's normal map
		float k = clamp(length(alb - a0) * 2.5, 0.0, 1.0);
		NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(n, 0.0)).xyz, k));
		nm_depth *= 1.0 - k;
		rim_k = 1.0 - k;
	} else if (cover_mode == 1 && cover_fall.x + cover_fall.y + cover_fall.z > 0.01) {
		Cover c0;
		c0.a = vec4(0.0); c0.b = vec4(0.0); c0.c = vec4(0.0); c0.d = vec4(0.0); c0.gy = -1000.0;
		cover_character(c0, cv_wp, normalize(cv_wn), mix(0.3, 1.0, rough) * (1.0 - met), alb, rough, emis);
	}
	if (use_normal) {
		NORMAL_MAP = cv_tex(texture_normal, UV, cv_tp, cv_tw).rgb;
		NORMAL_MAP_DEPTH = nm_depth;
	}
	ALBEDO = alb;
	ROUGHNESS = rough;
	METALLIC = met;
	SPECULAR = specular;
#ifdef COVER_RIM
	RIM = rim * rim_k;
	RIM_TINT = rim_tint;
#endif
	EMISSION = emis;
}
