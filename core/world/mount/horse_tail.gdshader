shader_type spatial;
render_mode cull_disabled;
// A horse's tail: hair cards round the tail's bones (tools/blender/horse_tail.py -> the "horse_tail" mesh of
// art/models/horse_<breed>.glb), drawn by HorseRig.tail_material(). (It was 40 wide opaque ribbons on the body's own
// material, all facing one way: from behind a flat black sheet. Luke, 2 Dec.)
//   strand_tex  art/textures/horse_tail_strands.png by UV2: a = hair (locks and fine hairs ending at their own lengths),
//               r = each lock's own shade, g = how near the lock's middle, b = the lock's roundness (a normal's x)
//   albedo_tex  the breed's own atlas by UV: the same hair strip the mane's locks are drawn from, so the tail is the
//               mane's colour whatever the breed (root dark, tip weathered paler); emit_tex its warm fill, as the mane's
//   NORMAL      leans out from the tail's own axis and is kept on both faces: the tail shades as one soft round body
//   COLOR       r how open to the light (the skin 1; the core and the side against the horse less), g how far down the
//               strand, b the card's phase,
//               a which way the card faces (1 its NORMAL's way, 0 its TANGENT's: one standing across the tail)
// A card seen edge-on thins away (no sheet's edge is drawn); the cut is a scissor, so nothing is sorted and it casts its
// own shadow. `flow` (0 standing .. 1 at the gallop, per horse) flutters the strands' ends on top of the bones' swing.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D emit_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D strand_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float alpha_cut = 0.36;
uniform float mip_boost = 0.45;          // the hair grows with the mip level, so a far tail keeps its body
uniform float emit_energy = 1.5;         // (the body material's own: HorseRig.material)
uniform float roughness = 0.68;
uniform float spec = 0.36;
uniform float sheen = 0.5;               // the highlight drawn across the hair, not along it
uniform float lock_depth = 1.5;          // how round each lock is lit
instance uniform float flow = 0.0;

varying float v_tip;


void vertex() {
	v_tip = COLOR.g;
	float w = COLOR.g * COLOR.g;
	VERTEX += NORMAL * sin(TIME * (2.1 + 6.0 * flow) + COLOR.b * 6.2832 + COLOR.g * 4.0) * (0.003 + 0.012 * flow) * w;
}


void fragment() {
	vec4 st = texture(strand_tex, UV2);
	float lod = textureQueryLod(strand_tex, UV2).x;
	// the card's own face against the eye, from what the vertices carry (the triangle's own, from the screen, differs
	// between the two halves of a cupped card: one half went and the other stayed, triangles cut out of the tail)
	vec3 face = normalize(mix(TANGENT, NORMAL, COLOR.a));
	float edge = smoothstep(0.1, 0.45, abs(dot(face, VIEW)));
	ALPHA = clamp(st.a * (1.0 + lod * mip_boost), 0.0, 1.0) * edge;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;                  // the tail's own normal lights both faces alike
	}
	// (the atlas's first mips only: a card seen along itself asked for the far ones, where the strip's neighbours, the tack's
	// gold, are mixed in: gold lines down the tail's edges)
	float alod = min(textureQueryLod(albedo_tex, UV).x, 2.0);
	vec3 c = textureLod(albedo_tex, UV, alod).rgb * tint * mix(0.75, 1.3, st.r);
	float deep = mix(0.3, 1.0, COLOR.r) * mix(0.66, 1.0, st.g);      // darker between the locks, in the tail's core and against the horse
	// (but not at the root: there the core's shells and the dock's second layer are seen between the staves from above and behind,
	// and darkened they read as dark blocks on a pale coat, the grey garron's most of all: 2 Dec)
	deep = mix(deep, max(deep, 0.9), 1.0 - smoothstep(0.08, 0.35, v_tip));
	ALBEDO = c * mix(0.5, 1.0, deep);
	AO = deep;
	AO_LIGHT_AFFECT = 0.35;                // (the mane's locks, on the body's material, take the light whole: the tail under the same light is the same hair)
	NORMAL_MAP = vec3(st.b, 0.5, 1.0);     // each lock a little cylinder: the light breaks on the locks, not on one smooth tube
	NORMAL_MAP_DEPTH = lock_depth;
	ROUGHNESS = roughness;
	SPECULAR = spec * deep * mix(0.3, 1.4, st.r) * edge;       // (lock by lock; none off a card seen along itself: a bright thread down the tail's edge)
	ANISOTROPY = sheen;
	ANISOTROPY_FLOW = vec2(0.0, 1.0);
	RIM = 0.08;
	RIM_TINT = 0.6;
	BACKLIGHT = c * 0.3 * v_tip;           // a little light through the thin end
	EMISSION = textureLod(emit_tex, UV, alod).rgb * tint * emit_energy * deep;
}
