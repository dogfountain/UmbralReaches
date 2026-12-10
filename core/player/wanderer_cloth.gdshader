// The wanderer's woollens (WA_Cloth of art/models/aaa/wanderer.glb, as WandererLook drives it): the glb's StandardMaterial3D written out
// (albedo, ORM: occlusion R, roughness G, metal B; normal map; the trims' emission, multiplied; the linen weave as a multiplied detail
// with its own normal on UV2), so that its vertices can be pushed out of the body (core/anim/cloth_push.gdshaderinc: the body is
// solid to the cloth, the last step of every drawn frame); the coat's skirt is drawn on its cloth simulation first
// (core/anim/robe_sim.gdshaderinc). WandererLook copies every value from the glb's material and keeps
// driving the soak (albedo, roughness, specular) and the runes (emission_energy) here.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://core/anim/cloth_push.gdshaderinc"
#include "res://core/anim/robe_sim.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D texture_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D texture_orm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float roughness : hint_range(0.0, 1.0) = 1.0;
uniform float metallic : hint_range(0.0, 1.0) = 1.0;
uniform float specular : hint_range(0.0, 1.0) = 0.5;
uniform sampler2D texture_normal : hint_roughness_normal, filter_linear_mipmap, repeat_enable;
uniform float normal_scale = 1.0;
uniform sampler2D texture_emission : source_color, hint_default_black, filter_linear_mipmap, repeat_enable;
uniform vec4 emission : source_color = vec4(1.0);
uniform float emission_energy = 1.0;
uniform float detail_on = 0.0;
uniform sampler2D texture_detail_albedo : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D texture_detail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 uv1_scale = vec3(1.0);
uniform vec3 uv1_offset = vec3(0.0);
uniform vec3 uv2_scale = vec3(1.0);
uniform vec3 uv2_offset = vec3(0.0);
// (30 Nov, CAM-23) the near-lens fade, as the StandardMaterial3D's pixel dither does it (WandererLook.NEAR_GONE / NEAR_FULL):
// what lies nearer the lens than near_full dissolves, gone inside near_gone. Perspective views only (a directional light's
// orthographic shadow view keeps the whole robe).
uniform float near_gone = 0.3;
uniform float near_full = 0.7;

// the bell sleeves' inside (2 Dec; Luke: the inside of the sleeve dark): one sheet since wanderer_sleeves.py, its back drawn dark
// like the coat's (WandererLook sets it on G_Bell*). Not the hood's: parts of its wall are wound inward and went black outside;
// its lining is out of the mesh since 2 Dec and the face's black plane closes its opening (WandererLayers._face_plane)
instance uniform float inside_dark = 0.0;
// the legs under the robe (2 Dec; Luke's agents: "a pale untextured shin above the boot" where the robe parts or lifts: riding, a
// sprint, a strafe). The atlas has the trousers as plain grey strips and the leg wraps as pale cream ones (they were never
// meant to be seen); WandererLook dyes them dark here (G_Thigh*: charcoal wool; G_Shin*: dark brown wraps), the weave and the
// wraps' own shading kept. White on every other garment.
instance uniform vec4 dye : source_color = vec4(1.0);

// (10 Dec, W1) the coat's own outward side as drawn, in the view (the fragment's test for a triangle the body's push turned over)
varying vec3 robe_nv;
const float INSIDE_EDGE = 0.55;

void vertex() {
	UV = UV * uv1_scale.xy + uv1_offset.xy;
	UV2 = UV2 * uv2_scale.xy + uv2_offset.xy;
	vec3 robe_out;
	float robe_lim;
	float robe_lay = robe_embed(VERTEX, NORMAL, TANGENT, BINORMAL, CUSTOM0, CUSTOM1, CUSTOM2, CUSTOM3, robe_out, robe_lim);   // the skirt on its cloth simulation
	cloth_push(VERTEX, NORMAL, TANGENT, BINORMAL, robe_push_weight(CUSTOM0), robe_deep_out(CUSTOM0), robe_lay, robe_out, robe_lim);
	robe_nv = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	if (PROJECTION_MATRIX[3][3] < 0.5) {
		float near_fade = smoothstep(near_gone, near_full, length(VERTEX));
		if (near_fade < 1.0) {
			const vec3 magic = vec3(0.06711056, 0.00583715, 52.9829189);     // interleaved gradient noise, Godot's own dither
			if (near_fade < fract(magic.z * fract(dot(FRAGCOORD.xy, magic.xy)))) {
				discard;
			}
		}
	}
	vec4 albedo_tex = texture(texture_albedo, UV);
	ALBEDO = albedo.rgb * albedo_tex.rgb * dye.rgb;
	vec4 orm = texture(texture_orm, UV);
	METALLIC = orm.b * metallic;
	// wool scatters, it does not mirror (28 Nov; Luke: "why is there a piece of the chest grey"): at the glb's specular (0.5, a
	// plastic's) the mantle's shoulders and every surface turned up to the sky caught it as grey-white blotches (the specular off
	// showed the cloth's own colour there; a roughness floor did not, the sheen was the Fresnel at a glance). An eighth of it (a third
	// still left a grey cast on the shoulders); the
	// soak (WandererLook drives `specular` up to 0.56) still gives wet wool its dull sheen
	SPECULAR = specular * 0.12;
	ROUGHNESS = orm.g * roughness;
	NORMAL_MAP = texture(texture_normal, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
	EMISSION = emission.rgb * texture(texture_emission, UV).rgb * emission_energy;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.0;
	// (10 Dec, W1) a back face whose vertices' own normals face the eye is cloth's underside at an edge or a fold seen from outside
	// (the hood's lower lip either side of the chin, a mantle's hem): it darkens only to INSIDE_EDGE; the hood's and the sleeves'
	// real inside (its normals face away from the eye) keeps the full dark
	float cloth_out = smoothstep(-0.1, 0.35, dot(normalize(robe_nv), VIEW));
	if (!FRONT_FACING && inside_dark > 0.5) {
		ALBEDO *= mix(0.16, INSIDE_EDGE, cloth_out);
		EMISSION = vec3(0.0);
		ROUGHNESS = 1.0;
	}
	// (10 Dec, W1) a triangle of the coat the body's push turned over (a fold caught between a thigh and the cloth round it in a
	// fall, a kneel, a roll) faces the eye with its back while its vertices' own normals face the eye: it was drawn as the lining,
	// dark and lit from behind (the black blotches under the waist). It is the cloth's outside: drawn as the outside
	bool robe_turned = FRONT_FACING != (dot(robe_nv, VIEW) > 0.0);
	if (robe_turned && !FRONT_FACING && inside_dark < 0.5) {
		NORMAL = -NORMAL;
	}
	if (!FRONT_FACING && robe_on > 0.5 && !robe_turned) {
		// the coat's inside is its lining in its own shade: a hem lifted by a stride or the wind showed its inner face lit as
		// bright as the outside, and the dagged edge read as torn
		ALBEDO *= 0.42;
		ROUGHNESS = min(ROUGHNESS + 0.15, 1.0);
	}
	if (detail_on > 0.5) {
		vec4 detail_tex = texture(texture_detail_albedo, UV2);
		vec4 detail_norm_tex = texture(texture_detail_normal, UV2);
		ALBEDO = mix(ALBEDO, ALBEDO * detail_tex.rgb, detail_tex.a);
		NORMAL_MAP = mix(NORMAL_MAP, detail_norm_tex.rgb, detail_tex.a);
	}
}
