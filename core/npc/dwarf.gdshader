shader_type spatial;
// The tavern dwarves (core/npc/dwarf_rig.gd, built by dwarf_mesh.gd).
//   COLOR.rgb  the part's tint, authored in sRGB (converted here, so a "deep red" stays deep)
//   COLOR.a    baked ambient occlusion (crevices, under the beard, between arm and flank)
//   UV         metres around / along the part; UV2.x = material layer (0..9, see DwarfMesh.MAT_*)
// Detail maps are a Texture2DArray per channel (dwarf_look.gd: generated with Image +
// FastNoiseLite): albedo variation (rgb about 0.5 = neutral, a = roughness variation) and a normal
// map, one layer per material. AO darkens only ambient light (that is how Godot applies AO), which
// keeps the cool sky ambient from washing the warm cloth and skin out under the azure grade.
render_mode diffuse_burley, specular_schlick_ggx;
// r35: the shared character finish (detail maps already break the surface up: a small share)
#define CL_CAVITY 0.42      // models pass: contact (hair on skin, cuffs, collars) darkens the colour too, not just ambient
#define CL_BREAKUP 0.05
#define CL_WEAR 0.6
#include "res://core/vfx/char_look.gdshaderinc"
#include "res://core/weather/surface_cover.gdshaderinc"   // the weather on the folk: snow on shoulders and hoods, wet cloth (docs/world_aaa/weather_world.md)

uniform sampler2DArray detail_albedo : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray detail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float ambient_floor = 0.42;      // AO never drops ambient below this
uniform float ambient_keep = 0.9;        // overall ambient share (the room's warm lights do the rest)
uniform float detail_mix = 1.0;
uniform float cloth_relief = 0.032;      // one fold octave
// the room's warm bounce (hearth, candles) on the dwarves: without it their cloth falls under the
// grade's brightness floor for warm hues and is pulled into the azure band (they read blue-grey)
uniform vec3 warm_bounce = vec3(1.0, 0.56, 0.3);
uniform float bounce = 0.12;
uniform float rim_emit = 1.0;            // the always-on fresnel rim as emission (people); 0 for the bosses (DwarfLook.material_boss)
uniform float lit_rim = 0.0;             // Godot's lit rim, only where a light reaches the edge (the bosses: 0.45)
uniform float moon_rim = 0.0;            // a cool edge light for people outdoors on the moon's side (cl_moon_side): a dark coat on dark ground otherwise lost its silhouette (set by DwarfLook.material_outdoor)
// colour strength of the albedo: candlelight and the grade's x1.42 saturation both push warm cloth
// and skin toward neon; a little less chroma here keeps them reading as dyed wool and skin
uniform float chroma = 0.88;
// skin under strong warm light: a red-shifted lit skin falls below the grade's warm band (8-16 deg)
// and is pulled to magenta; less skin chroma and an orange (not red) translucency keep it skin
uniform float skin_chroma = 1.0;
uniform vec3 skin_back = vec3(0.2, 0.11, 0.07);       // r35: was (0.32, 0.15, 0.07): faces flattened to one orange
// skin's own share of the warm bounce: keeps dim skin bright and saturated enough to stay in the
// grade's protected warm band instead of drifting to magenta between moon-blue and fire-orange
uniform float skin_bounce = 0.05;    // r35: skin's own warm self-glow (was the cloth's 0.12): the hearth already lights it

varying vec3 opos;
varying flat int mat_id;
varying flat vec4 mat_p;       // tile u, tile v, roughness, normal depth (per material layer)
varying flat float mat_spec;
varying flat float smooth_f;   // UV2.y: a smooth part (a tankard's hoops, its foam): no detail normal, the detail albedo all but flat

// Per-layer constants, looked up once per vertex. Global const arrays leaked their shader at quit
// (Godot keeps the arrays' names: "2 RID allocations of type DummyShader were leaked at exit").
//            skin  cloth linen leath hair  metal wood  foam  eye   fur
// tile u     9     24    30    9     18    10    5     16    1     14
// tile v     9     24    30    9     5     10    2     16    1     6
// rough      .62   .93   .86   .58   .7    .36   .72   .8    .08   .9
// ndepth     .55   .7    .6    1     1     .6    .8    .9    0     1.2
// spec       .45   .25   .3    .45   .28   .5    .35   .4    .9    .25
void layer_params(int m, out vec4 p, out float spec) {
	if (m == 0) { p = vec4(4.0, 4.0, 0.64, 0.55); spec = 0.4; }   // art pass: baked 512 px skin (pores, value mottling), one tile per 25 cm   // models pass: normal depth 0.55 -> 0.2 (the tile read as cracked plaster on the new, deeper faces)
	else if (m == 1) { p = vec4(6.0, 6.0, 0.93, 0.8); spec = 0.25; }   // art pass: baked twill, 24 threads a 17 cm tile
	else if (m == 2) { p = vec4(6.0, 6.0, 0.86, 0.7); spec = 0.3; }
	else if (m == 3) { p = vec4(4.0, 4.0, 0.58, 1.0); spec = 0.45; }
	else if (m == 4) { p = vec4(3.0, 1.6, 0.8, 0.5); spec = 0.2; }   // models pass: duller (grey hair shone blue-white under the moon)   // r35 hair: coarser, shallower detail (it crawled at 960p)
	else if (m == 5) { p = vec4(4.0, 4.0, 0.36, 0.6); spec = 0.5; }
	else if (m == 6) { p = vec4(3.0, 1.5, 0.72, 0.8); spec = 0.35; }
	else if (m == 7) { p = vec4(8.0, 8.0, 0.8, 0.9); spec = 0.4; }
	else if (m == 8) { p = vec4(1.0, 1.0, 0.08, 0.0); spec = 0.9; }
	else { p = vec4(4.0, 2.0, 0.9, 1.2); spec = 0.25; }
}

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void vertex() {
	opos = VERTEX;
	smooth_f = UV2.y;
	mat_id = clamp(int(UV2.x + 0.5), 0, 9);
	vec4 p;
	float sp;
	layer_params(mat_id, p, sp);
	mat_p = p;
	mat_spec = sp;
}

void fragment() {
	int m = clamp(mat_id, 0, 9);
	vec3 uvw = vec3(UV.x * mat_p.x, UV.y * mat_p.y, float(m));
	vec4 d = texture(detail_albedo, uvw);
	if (smooth_f > 0.5) {
		d = mix(vec4(0.5), d, 0.08);
	}
	vec3 base = to_linear(COLOR.rgb);
	if (m != 8 && m != 5) {
		base = mix(vec3(dot(base, vec3(0.2126, 0.7152, 0.0722))), base, chroma * (m == 0 ? skin_chroma : 1.0));
	}
	// r36: worn edges, matte creases (not the eyes: their curvature is all edge)
	vec2 wear = m == 8 ? vec2(0.0) : cl_wear_mask(NORMAL, VERTEX, COLOR.a);
	// detail_normal atlas does pores/weave; skip procedural cl_bump on skin/leather (was a multi-noise
	// hit on every tavern dwarf). Cloth keeps one cheap fold; hair keeps one strand shade.
	if (m == 0) {
		base = cl_skin_albedo(base, opos, 0.0);
	} else if (m == 1 || m == 2) {
		NORMAL = cl_bump(NORMAL, VERTEX, cl_cloth_height(opos), cloth_relief);
	} else if (m == 4 || m == 9) {
		vec3 sp = vec3(UV.x * 210.0, UV.y * 5.0, 0.0);
		float strand = cl_noise(sp);
		float f = cl_fade(sp);
		base *= mix(1.0, 0.72 + 0.5 * strand, f) * mix(0.82, 1.0, smoothstep(0.0, 0.06, UV.y));
	}
	ALBEDO = cl_wear_albedo(cl_albedo(base * mix(vec3(1.0), d.rgb * 2.0, detail_mix * (m == 0 ? 0.9 : 1.0)), m == 8 ? 1.0 : COLOR.a, opos), wear);
	NORMAL_MAP = texture(detail_normal, uvw).rgb;
	NORMAL_MAP_DEPTH = smooth_f > 0.5 ? 0.0 : mat_p.w;
	ROUGHNESS = cl_wear_rough(clamp(mat_p.z + (d.a - 0.5) * 0.5, 0.04, 1.0), wear);
	if (m == 0) {
		ROUGHNESS = cl_skin_rough(ROUGHNESS, opos);
	}
	METALLIC = m == 5 ? 0.82 : 0.0;
	SPECULAR = cl_wear_spec(mat_spec, wear);
	float ao = COLOR.a;
	AO = mix(ambient_floor, 1.0, ao) * ambient_keep;
	AO_LIGHT_AFFECT = 0.55 * (1.0 - ao);
	float bn = (m == 0 && skin_bounce >= 0.0) ? skin_bounce : bounce;
	EMISSION = ALBEDO * warm_bounce * bn * mix(0.35, 1.0, ao) + cl_rim(NORMAL, VIEW, VIEW_MATRIX) * rim_emit
		+ cl_moon_side(NORMAL, VIEW, VIEW_MATRIX, moon_rim);   // 30 Nov (the visuals audit LL-73): the moon-side rim the wanderer's robe uses, not a fixed cool fresnel from every side
	RIM = lit_rim;
	RIM_TINT = 0.55;
	if (m == 0) {
		// skin: a little warm light through thin parts (nose, ears), cheap wrap
		BACKLIGHT = skin_back * ao;
	}
	// ---- the weather's cover on the folk (core/weather/surface_cover.gdshaderinc) ----
	{
		vec3 cv_w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 cv_n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 cv_a = ALBEDO;
		float cv_r = ROUGHNESS;
		vec3 cv_e = EMISSION;
		cover_character(cover_at(cv_w), cv_w, cv_n, m == 5 ? 0.15 : 0.9, cv_a, cv_r, cv_e);
		ALBEDO = cv_a;
		ROUGHNESS = cv_r;
		EMISSION = cv_e;
	}
}
