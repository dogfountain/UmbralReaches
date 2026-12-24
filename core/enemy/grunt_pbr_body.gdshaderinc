// The body of grunt_pbr.gdshader (one-sided) and grunt_pbr_2s.gdshader (cloth: both faces, the back lit with its own
// normal), shared so the two never drift.
// Modelled grunts (r30, tools/blender/grunt_*.py; a copy of boss_pbr.gdshader, which stays the
// bosses'). One baked atlas per kind -- albedo, tangent-space
// normal (OpenGL, as Blender bakes it), ORM (ambient occlusion, roughness, metallic) and emission --
// with the same per-instance channels as flesh.gdshader so Enemy.gd drives them unchanged:
//   hit_flash  white-hot pop on damage     glint  eyes and flames flare on a windup
//   dissolve   0..1 death burn-away (alpha scissor, so the depth prepass is kept)

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform sampler2D emit_tex : source_color, hint_default_black, filter_linear_mipmap, repeat_disable;
uniform float emit_energy = 1.35;
uniform float normal_depth = 1.35;
uniform vec3 rim_col : source_color = vec3(0.55, 0.36, 0.22);
uniform float rim_amount = 0.18;
uniform vec3 burn_col : source_color = vec3(2.6, 1.3, 0.3);
// glands, sacs and seams breathe: emission swells and sinks, out of phase from one body to the next
// (pulse_phase is set once per body, so a swarm never pulses in step)
uniform float emit_pulse = 0.0;
uniform float pulse_rate = 2.2;
// glow through a membrane: the thin edge of a glowing part lights, its thick middle stays darker
uniform float membrane = 0.0;

// Family finish (one material language per family): `wet` lacquers the low-roughness parts (the hollowed
// people's slick dead skin, a cold sheen at grazing angles); `dust` lays a matte grey coat on the surfaces
// that face up (the Ossuary dead, grave dust); `heat` warms the baked emission cracks in step with a slow
// flicker (the rift-born). All 0 = the pre-r37 look. Emission stays under the 1.15 HDR threshold.
uniform float wet = 0.0;
uniform float dust = 0.0;
uniform vec3 dust_col : source_color = vec3(0.42, 0.4, 0.36);
uniform float heat = 0.0;
// Dark cloth (a shroud albedo of ~0.04) cannot carry the shared rim terms: they are emission, so they do not scale with albedo and a
// grazing flank of black cloth reads as a pale blown-out sheet. A kind with dark cloth scales both rims down here (1 = unchanged).
uniform float rim_scale = 1.0;
// Skin is not lacquer (10 Dec critic round 2, S2-17: every foe's skin read as wet plastic or chrome, teeth as glass tiles). The baked
// roughness of skin, leather and bone reads 0.45-0.7 and the wear term polished every convex edge of it to 0.3, so a brow, a knuckle
// or a shoulder shone like a wet bead. Non-metal surfaces in that band lift toward a matte floor and lose some of their specular and
// of the normal map's depth (the Skin atlases carry a worm-like labyrinth that the depth made a vein net); cloth (0.85+), polished
// metal and the eyes' own gloss are untouched. 0 = the pre-10 Dec look.
uniform float skin_matte = 1.0;

instance uniform float hit_flash = 0.0;
instance uniform float glint = 0.0;
instance uniform float dissolve = 0.0;
instance uniform float pulse_phase = 0.0;   // set once per body (GruntModel), so a swarm is out of step

varying vec3 opos;

void vertex() {
	opos = VERTEX;
}

void fragment() {
	vec3 orm = texture(orm_tex, UV).rgb;
	vec2 wear = cl_wear_mask(NORMAL, VERTEX, orm.r);   // r36: edges worn, cavities matte
	vec4 base = texture(albedo_tex, UV);
	ALBEDO = cl_wear_albedo(cl_albedo(base.rgb, orm.r, opos), wear);   // r35: the shared character finish
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.6;
	vec2 wear_p = vec2(wear.x * smoothstep(0.3, 0.7, orm.b), wear.y);   // a ridge is polished only where the surface is metal
	ROUGHNESS = cl_wear_rough(cl_rough(orm.g, opos), wear_p);
	SPECULAR = cl_wear_spec(mix(0.5, 0.18, smoothstep(0.65, 0.95, orm.g)), wear_p);   // matte cloth does not shine
	METALLIC = orm.b;
	// baked atlas carries normals: skip procedural cl_bump (was a multi-noise hit on every grunt)
	// (the bake paints skin, cloth and metal apart: no shared skin tone laid over everything any more)
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	ROUGHNESS = cl_skin_rough(ROUGHNESS, opos);
	float flesh = smoothstep(0.3, 0.46, ROUGHNESS) * (1.0 - smoothstep(0.78, 0.9, ROUGHNESS)) * (1.0 - METALLIC) * skin_matte;
	ROUGHNESS = mix(ROUGHNESS, max(ROUGHNESS, 0.78), flesh);
	SPECULAR *= 1.0 - 0.4 * flesh;
	NORMAL_MAP_DEPTH = normal_depth * (1.0 - 0.4 * flesh);
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	// family finish: wet sheen on the smooth parts, dust on the up-facing ones
	float smooth_part = (1.0 - smoothstep(0.35, 0.7, ROUGHNESS)) * (1.0 - METALLIC);
	ROUGHNESS = mix(ROUGHNESS, ROUGHNESS * 0.72, wet * smooth_part);
	SPECULAR += wet * smooth_part * 0.25 * (0.4 + 0.6 * pow(1.0 - ndv, 2.0));
	float up_f = clamp(dot(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz), 0.0, 1.0);
	float dust_m = dust * smoothstep(0.25, 0.9, up_f) * (0.55 + 0.45 * cl_noise(opos * 31.0)) * smoothstep(0.1, 0.5, orm.r) * (1.0 - METALLIC);
	ALBEDO = mix(ALBEDO, dust_col, dust_m);
	ROUGHNESS = mix(ROUGHNESS, 0.92, dust_m);
	SPECULAR *= 1.0 - dust_m * 0.6;

	ALBEDO = cl_lift(ALBEDO);   // r38: skin, bone and cloth read under moonlight
#ifdef AAA_TWO_SIDED
	// thin cloth (grunt_pbr_2s): light comes through it, and its inside is the same cloth a shade darker, not a black hole
	BACKLIGHT = ALBEDO * 0.45;
	if (!FRONT_FACING) {
		ALBEDO *= 0.85;
		AO = mix(AO, 1.0, 0.6);
	}
#endif
	float d = cl_noise(opos * 9.0) * 0.7 + cl_noise(opos * 23.0) * 0.3;
	ALPHA = 1.0;
#ifdef AAA_TWO_SIDED
	ALPHA = base.a;      // (9 Dec) torn cloth: the picture's own holes and ragged hems (tools/blender/aaa_foe.py), finer than cut triangles
#endif
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	if (dissolve > 0.001) {
		ALPHA = min(ALPHA, step(dissolve * 1.08, d));
	}
	float edge = (1.0 - smoothstep(0.0, 0.06, d - dissolve * 1.08)) * step(0.001, dissolve);

	// (17 Nov, Luke: "the enemies have this grey shine on them, is the lighting system not working with them?")
	// the warm and the moonlit rims were EMISSION, lit whether or not any light touched the body: grey-blue edges
	// glowed in deep shadow. They are Godot's lit rim now (only where the moon or a fire reaches the edge), the
	// kind's accent fresnel is a third of what it was, and the body's lift is 1.15 (was 1.4)
	RIM = 0.45 * rim_scale;
	RIM_TINT = 0.55;
	float breathe = 1.0 + emit_pulse * sin(TIME * pulse_rate + pulse_phase + opos.y * 3.0);
	float skin_t = mix(1.0, 0.35 + 0.9 * pow(1.0 - ndv, 1.5), membrane);
	EMISSION = texture(emit_tex, UV).rgb * emit_energy * breathe * (1.0 + heat * (cl_noise(opos * 7.0 + vec3(0.0, TIME * 0.8, 0.0)) - 0.5)) * skin_t * (1.0 + glint * 1.8)
		+ cl_accent(NORMAL, VIEW, rim_col, rim_amount) * (1.0 - glint * 0.6) * 0.35
		+ cl_accent(NORMAL, VIEW, vec3(2.2, 0.72, 0.18), 1.0) * glint * 0.6   // a tell: the silhouette burns ember while its red fills
		+ vec3(1.4, 1.25, 1.2) * hit_flash * (0.35 + 0.65 * pow(1.0 - ndv, 1.5))
		+ burn_col * edge * 3.0
		+ vec3(fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) * 0.03 * glint;   // (round 3, F-10) the glint's ramp dithered: no stepped rings
	// ---- the weather's cover on them, as on the folk (24 Dec: a foe stood dry in the rain and bare in the snow). Not on the light it gives:
	// the eyes, a tell and a hit read the same in any weather ----
	{
		vec3 cv_w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 cv_nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 cv_al = ALBEDO;
		float cv_ro = ROUGHNESS;
		vec3 cv_em = vec3(0.0);
		cover_character(cover_at(cv_w), cv_w, cv_nw, mix(0.35, 0.9, smoothstep(0.55, 0.9, cv_ro)) * (1.0 - METALLIC), cv_al, cv_ro, cv_em);
		ALBEDO = cv_al;
		ROUGHNESS = cv_ro;
	}
}
