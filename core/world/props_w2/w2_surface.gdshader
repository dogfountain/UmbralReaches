// THE WAVE-2 MODELS' SURFACE (docs/world_aaa/props_w2_blender.md): every Blender-authored model of wave 2 (the waystone
// lanterns, the chests, Weirford's houses, the summit statue, the Salt Ship, the Chain Span) draws with this, and the weather
// reaches them as it reaches the ground: the shared cover (core/weather/surface_cover.gdshaderinc, docs/world_aaa/weather_world.md)
// settles snow on the roofs, the decks and the span's walk, wets and pools the rain on what faces the sky, greys them with ash,
// glazes them with frost and ice, scorches and the rest. The cue (where puddles and drifts gather first) is the bake's AO: the
// creases, the eaves' undersides, the joints between planks. A clear night reads nothing (one uniform branch).
// Two texture paths, one shader: a tiling PBR set (r37_<set>_* / w2set_<set>_*) on metric box UVs with the baked vertex colour
// (AO x tone) multiplied on, or a unique bake (props_w2/<name>_*) on UV0 with the vertex colour off.
// sky_fill: a cool bounce that follows the albedo's own detail on faces the moon misses (the West Marches' lesson: timber and
// slate under 0.125 ambient crushed to pure black: a flat slab with no texture).
shader_type spatial;
// cull_disabled: the wave-2 models are open pieces with doubleSided glTF materials; culled, each was a hole from behind (27 Nov)
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://core/weather/surface_cover.gdshaderinc"
global uniform vec3 moon_dir_w;          // toward the moon (light_director.gd)
global uniform float sky_moon_glow;      // 1, 0.08 in an eclipse (sky_life.gd)
global uniform float sky_cloud_cover;    // 0..1 the night's cloud (sky_life.gd)

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float use_vcol : hint_range(0.0, 1.0) = 1.0;
uniform float normal_k : hint_range(0.0, 2.0) = 1.0;
uniform float metal_k : hint_range(0.0, 1.0) = 0.0;
uniform float rough_k : hint_range(0.0, 2.0) = 1.0;
uniform float rough_min : hint_range(0.0, 1.0) = 0.0;     // a floor under the set's roughness (a photoscan's gloss is a lit studio's, not a night's)
uniform float porosity : hint_range(0.0, 1.0) = 0.6;     // how dark the rain soaks it (timber, daub 0.7-0.8; stone 0.6; iron, slate 0.4-0.5)
uniform float cover_pool : hint_range(0.0, 1.0) = 0.25;  // how much standing water its flat tops gather (a deck, a sill, a lid)
uniform vec3 sky_fill_col : source_color = vec3(0.3, 0.32, 0.4);
uniform float sky_fill : hint_range(0.0, 1.0) = 0.06;
uniform float uv_scale = 1.0;

varying vec3 w_nrm;
varying vec3 w_pos;
varying flat float rough_mean;             // a tiling set's mean roughness (its smallest mip)

void vertex() {
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	rough_mean = textureLod(orm_tex, vec2(0.5), 12.0).g * rough_k;
	UV *= uv_scale;
	// (24 Dec, flicker) the models lay pieces in one plane: Weirford's slates overlap course on course, planks lie in their
	// frames' faces (1200 m2 of them), and the depth buffer cannot order two such faces. The paler of the two wins: every point
	// is drawn up to 3 mm nearer the eye by its baked tone, along the line of sight, so nothing moves on the screen. The bake darkens
	// what lies under a lap, so the lapping slate is the one in front. Pieces modelled proud of each other keep their order (measured).
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - w_pos) * dot(COLOR.rgb, vec3(0.001)) * use_vcol;
	VERTEX += transpose(mat3(MODEL_MATRIX)) * to_eye / max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 1e-6);
}

void fragment() {
	vec3 alb = texture(albedo_tex, UV).rgb * tint;
	alb *= mix(vec3(1.0), COLOR.rgb, use_vcol);
	vec3 orm = texture(orm_tex, UV).rgb;
	float metal = orm.b * metal_k;
	// (24 Dec: max(map, rough_min) stood ABOVE the photoscans' whole range, so every plank, slate and hoop had one flat roughness and
	// shone evenly, like painted plastic.) The map's own grain round the floor; a unique bake is moved up into the range over it.
	float rr = orm.g * rough_k;
	float rough = use_vcol > 0.5 ? max(rr, rough_min + (rr - rough_mean) * 1.8) : mix(mix(rough_min * 0.7, 1.0, rr), max(rr, rough_min), metal);
	rough = clamp(rough, 0.04, 1.0);
	vec3 emis = vec3(0.0);
	float nm_depth = normal_k;
	if (cover_any()) {
		vec3 gn = normalize(w_nrm) * (FRONT_FACING ? 1.0 : -1.0);
		Cover c = cover_at(w_pos);
		vec3 a0 = alb;
		vec3 n = gn;
		cover_surface(c, w_pos, gn, (1.0 - orm.r) * 0.9, porosity * (1.0 - metal), cover_pool, alb, rough, metal, emis, n);
		// where the cover lies, its own normal and smoothness win over the model's normal map (cover_master.gdshader's rule)
		float k = clamp(length(alb - a0) * 2.5, 0.0, 1.0);
		NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(n, 0.0)).xyz, k));
		nm_depth *= 1.0 - k;
	}
	ALBEDO = alb;
	ROUGHNESS = rough;
	METALLIC = metal;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.4;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = nm_depth;
	// the fill is strongest where the moon does not reach. (30 Nov, the visuals audit LL-62: this read a hard-coded moon (0.35, 0.7,
	// -0.4); the night's moon is toward (0.49, 0.72, +0.49) at bearing 135 deg, so with z flipped the fill landed on the south faces the
	// moon already lit and was weakest on the north faces in its shade. Now moon_dir_w, which also follows the moon's course.) The
	// fill is emission, so it is scaled by the sky's light: half in an eclipse or under a black overcast (Pillar 2).
	float shade = 1.0 - clamp(dot(w_nrm, normalize(moon_dir_w)), 0.0, 1.0) * 0.5;
	float sky_k = mix(0.5, 1.0, sky_moon_glow * (1.0 - 0.6 * sky_cloud_cover));
	EMISSION = emis + alb * sky_fill_col * sky_fill * shade * orm.r * sky_k;
}
