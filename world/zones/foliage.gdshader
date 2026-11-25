shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled, world_vertex_coords;
#include "res://core/weather/surface_cover.gdshaderinc"   // the weather's cover: snow, flood, ash, scorch ... (docs/world_aaa/weather_world.md)
// Alpha-cut foliage card. Two sway sources: a coordinated wave that sweeps the whole field along
// wind_dir (the Ghost-of-Tsushima "wind reveals the field" look) with local per-blade jitter
// layered inside it, and a global push_pos -- broadcast every physics frame by the player -- that
// bends the top of each card away as something walks through, so grass parts rather than clips.

global uniform vec3 push_pos;
#include "res://core/weather/wind.gdshaderinc"
#include "res://core/world/reactive/trample.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(1.0);
uniform float alpha_cut = 0.45;
uniform float wind_amp = 0.18;
uniform float wind_speed = 1.3;
uniform float wave_length = 7.0;       // metres between wind-wave crests sweeping the field
uniform float wave_speed = 2.6;        // metres/second the wave travels along wind_dir
uniform float wave_amount = 0.55;      // 0..1: how much sway is the big coordinated wave vs. local jitter
uniform float push_radius = 1.6;
uniform float push_strength = 0.85;
uniform float trample_lean = 0.6;      // metres a card's top leans along the trodden way where the trample field says so (core/world/reactive)
uniform float backlight = 0.45;
uniform float rim_strength = 0.15;
uniform vec3 rim_color = vec3(0.45, 0.75, 1.0);
// Alpha grows with the mip level so distant cards keep their body instead of thinning to a
// shimmering lace at the 960-row internal height (as core/world/realm/flora/realm_foliage.gdshader).
uniform float mip_boost = 0.3;
// Gust crests catch the moon: where the travelling wave bends a card over it turns its paler face up,
// so wind crosses the field as a soft moving band of light (reads at night). 0 = off.
uniform float wind_sheen = 0.16;

varying vec3 wpos;
varying float vwind;

void vertex() {
	// world_vertex_coords: VERTEX is already in world space, so the sway is added directly and
	// the per-vertex inverse(MODEL_MATRIX) this used to need is gone -- it ran on every grass,
	// fern and leaf vertex in view.
	// UV.y = 0 at the card top, 1 at its root: only the top sways/parts, the root stays planted.
	float sway = (1.0 - UV.y);
	sway *= sway;
	wpos = VERTEX;
	vec2 wind_n = wx_dir();
	float amp = wx_amp();
	float tg = wx_clock(TIME);

	// Coordinated wave: every blade shares the same travelling crest, so gusts read as moving
	// bands crossing the field instead of blades twitching independently.
	float along = dot(wpos.xz, wind_n);
	float wave = sin((along - tg) * TAU / wave_length);
	// Local jitter keeps texture inside a gust so it doesn't look like a single rigid sheet.
	float phase = dot(wpos.xz, vec2(0.21, 0.17));
	float tw = tg * (wind_speed / max(wave_speed, 0.01));
	float gust = sin(tw + phase) * 0.7 + sin(tw * 2.3 + phase * 1.7) * 0.3;
	float blend = mix(gust, wave, wave_amount);
	vec3 offset = vec3(wind_n.x, 0.0, wind_n.y) * blend * wind_amp * amp * sway;
	vwind = smoothstep(0.15, 0.95, blend) * sway * clamp(wind_amp * amp * 6.0, 0.0, 1.8);
	if (wx_shear > 0.001) {
		float crest = smoothstep(0.3, 1.0, sin((along - tg * 1.6) * 0.04 + 1.0));
		offset += (vec3(wind_n.x, -0.12, wind_n.y) * crest * 1.1 + vec3(wind_n.x, 0.0, wind_n.y) * 0.25) * wx_shear * sway;
		vwind = clamp(vwind + crest * wx_shear * sway, 0.0, 1.9);
	}

	// Push grass aside around push_pos (the player's feet), falling off to nothing at push_radius.
	vec2 to_blade = wpos.xz - push_pos.xz;
	float dist = length(to_blade);
	if (dist < push_radius && dist > 0.0001) {
		float fall = pow(1.0 - dist / push_radius, 2.0);
		offset += vec3(to_blade.x, 0.0, to_blade.y) / dist * fall * push_strength * sway;
	}

	// the trample field: where something walked a moment ago the grass still leans away and lies a little flatter, then springs back
	vec3 tr = trample_at(wpos.xz, CAMERA_POSITION_WORLD);
	offset += vec3(tr.x * trample_lean, -tr.z * 0.3, tr.y * trample_lean) * sway;

	offset += cover_bend(wpos, sway, wind_n);         // snow bows it, rain bends it, a gale lays it flat (surface_cover)
	VERTEX += offset;
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	vec2 sz = vec2(textureSize(albedo_tex, 0));
	vec2 dx = dFdx(UV * sz);
	vec2 dy = dFdy(UV * sz);
	float lod = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
	ALPHA = clamp(t.a * (1.0 + lod * mip_boost), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;   // scissor keeps the depth prepass, unlike discard
	float vein = 0.88 + 0.12 * sin(UV.y * 28.0 + wpos.x * 3.0);
	vec3 leaf = t.rgb * tint * COLOR.rgb * vein;
	float mottling = 0.92 + 0.08 * sin(wpos.x * 11.0 + wpos.z * 9.0);
	ALBEDO = leaf * mottling * (1.0 + wind_sheen * vwind);
	ROUGHNESS = 0.86;
	// thin tips pass more light than the held root, and it comes through a touch yellower
	BACKLIGHT = vec3(backlight) * ALBEDO * (1.3 - UV.y * 0.7) * vec3(1.0, 1.08, 0.8);
	EMISSION = rim_color * rim_strength * pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.0) * ALBEDO * 4.0;
	// ---- the weather's cover (core/weather/surface_cover.gdshaderinc) ----
	if (cover_any()) {
		vec3 cv_a = ALBEDO;
		float cv_k = 1.0;
		vec3 cv_e = EMISSION;
		float cv_r = ROUGHNESS;
		cover_foliage(cover_at(wpos), wpos, clamp(1.0 - UV.y, 0.0, 1.0), cv_a, cv_k, cv_e, cv_r);
		ALBEDO = cv_a;
		ALPHA *= cv_k;
		EMISSION = cv_e;
		ROUGHNESS = cv_r;
		BACKLIGHT *= cv_k;
	}
}
