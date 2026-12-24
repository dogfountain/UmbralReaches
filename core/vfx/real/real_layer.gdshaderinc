// The TEXTURED LAYER of the real-FX kit: what a surface (real_mesh.gdshader) and a card (real_card.gdshader) both draw.
// Built the way Path of Exile builds a skill layer (docs/skills_aaa/basis.md): one painted GREY texture, coloured here by the
// element; the pattern SCROLLS and is bent by a second noise; the shape is not faded in and out, it is ERODED: a threshold rises
// through the grey so the edge is eaten along the paint (torn, ragged, alive), and the colour is mapped from how deep a pixel
// sits behind that edge (edge -> mid -> inside). A fire is hot inside and dies red at the torn edge; the void is black inside
// with a burning rim. Premultiplied alpha: `solid` 1 covers what is behind (matter), 0 only adds light.
// Everything per play is an INSTANCE uniform, so every pooled node shares ONE material and nothing is made per cast.
#ifndef UMBRAL_REAL_LAYER_INC
#define UMBRAL_REAL_LAYER_INC

uniform sampler2D flow_pack : repeat_enable, filter_linear_mipmap;      // tiling, running along V: R fire, G wisp, B arc, A streak
uniform sampler2D shape_pack : repeat_disable, filter_linear_mipmap;    // painted once: R starburst, G crescent, B torn ring, A splat
uniform sampler2D bolt_strip : repeat_enable, filter_linear_mipmap;     // four lightning strokes side by side along V: R core, G glow
uniform sampler2D noise_pack : repeat_enable, filter_linear_mipmap;     // R soft, G billow, B veins, A crackle
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

// The night's fog, set by the host (fog_disabled: the engine mixes its fog's colour in BEFORE the blend, which on a premultiplied card tints the
// whole quad; so the layer fades itself out by what the fog takes, over a scene that has its own fog already).
uniform vec4 fog_ramp = vec4(0.0);      // the depth fog: begins at x m, whole at y, its curve z, its ceiling w (0: none)
uniform vec2 fog_vol = vec2(0.0);       // the froxels: extinction per metre, and how far they reach

float fog_through(float d) {
	float q = fog_ramp.w > 0.0 ? pow(smoothstep(fog_ramp.x, fog_ramp.y, d), fog_ramp.z) * fog_ramp.w : 0.0;
	return (1.0 - min(q, 1.0)) * exp(-fog_vol.x * min(d, fog_vol.y));
}

instance uniform vec4 chan = vec4(1.0, 0.0, 0.0, 0.0);      // the channel of the source pack (bolt: x = stroke 0..3, y = glow weight)
instance uniform vec4 uvx = vec4(1.0, 1.0, 0.0, 0.0);       // xy tile, zw scroll (uv per second)
instance uniform vec4 mix_p = vec4(0.0, 0.05, 1.0, 0.0);    // source (0 flow, 1 shape, 2 bolt), distortion, noise tile, seed
instance uniform vec4 erode = vec4(0.1, 0.7, 0.08, 0.25);   // threshold at birth, at death, edge softness, depth of the colour ramp
instance uniform vec4 fade = vec4(0.1, 0.1, 0.0, 0.0);      // eaten ends: at v = 0, at v = 1, at both u ends; extra erosion toward v = 1
instance uniform vec4 col_edge = vec4(1.0, 0.3, 0.1, 0.5);  // rgb at the eaten edge; a = solid (1 matter, 0 light)
instance uniform vec4 col_mid = vec4(2.0, 1.0, 0.3, 0.4);   // rgb; a = where the mid colour sits on the ramp
instance uniform vec4 col_in = vec4(3.0, 2.4, 1.2, 1.0);    // rgb deep inside; a = energy
instance uniform vec4 life = vec4(0.0, 0.1, 0.3, 0.0);      // age 0..1 (the host), share of life it grows in over, dissolves over, flash
instance uniform float body = 0.0;                          // a floor under a flowing pattern: 0 torn rags, 0.3 a whole sheet with ragged ends
instance uniform float soft_d = 0.3;                        // depth fade against the world (m); 0 for a shape lying on the ground
instance uniform float near = 1.2;                          // it is gone this close to the lens (m): a curtain the camera stands in

// `edge_k` an extra coverage (a surface's fresnel), `view_z` the fragment's distance down the lens.
vec4 real_layer(vec2 uv, float edge_k, float view_z, vec2 screen_uv, mat4 inv_proj) {
	float age = life.x;
	float t = TIME + mix_p.w * 17.0;
	vec4 nz = texture(noise_pack, uv * mix_p.z + vec2(0.07, -0.11) * t + vec2(mix_p.w * 3.7, mix_p.w * 1.3));
	vec2 d = (nz.rb - 0.5) * mix_p.y;
	float s;
	if (mix_p.x < 0.5) {
		vec2 p = uv * uvx.xy + uvx.zw * t;
		float a = dot(texture(flow_pack, p + d), chan);
		float b = dot(texture(flow_pack, vec2(p.x + 0.37, p.y * 0.61 + 0.19 - uvx.w * t * 0.25) + d * 0.6), chan);
		s = a * (0.6 + 1.4 * b) + body;             // two layers of the one pattern, one riding the other: it never repeats
	} else if (mix_p.x < 1.5) {
		vec2 p = (uv - 0.5) * uvx.xy + 0.5 + d;
		s = dot(texture(shape_pack, p), chan) * step(abs(p.x - 0.5), 0.5) * step(abs(p.y - 0.5), 0.5);
	} else {
		// the phase is a whole quarter: every stroke of the strip crosses its centre line at each quarter, so a fork laid at
		// one (CastFx.lightning) leaves the stroke itself, whichever stroke a re-strike picks
		vec2 p = vec2((floor(chan.x) + clamp(uv.x + d.x, 0.03, 0.97)) * 0.25, uv.y * uvx.y + uvx.w * t + floor(mix_p.w * 4.0) * 0.25);
		vec2 b = texture(bolt_strip, p).rg;
		s = b.r + b.g * chan.y;
	}
	// the ends are EATEN, not faded: the mask multiplies the grey, so the threshold tears the edge along the paint
	float m = smoothstep(0.0, max(fade.x, 1e-4), uv.y) * smoothstep(0.0, max(fade.y, 1e-4), 1.0 - uv.y);
	m *= smoothstep(0.0, max(fade.z, 1e-4), min(uv.x, 1.0 - uv.x));
	float val = s * m;
	float appear = life.y > 1e-4 ? 1.0 - smoothstep(0.0, life.y, age) : 0.0;      // tin 0: whole from its first frame
	float vanish = smoothstep(1.0 - max(life.z, 1e-4), 1.0, age);
	float thr = mix(erode.x, erode.y, age) + fade.w * uv.y + appear * 0.9 + vanish * 1.15 + (nz.g - 0.5) * 0.1;
	float cov = smoothstep(thr, thr + erode.z, val);
	float x = clamp((val - thr) / max(erode.w, 1e-3), 0.0, 1.0);         // 0 at the eaten edge, 1 deep inside
	float mp = clamp(col_mid.a, 0.05, 0.95);
	vec3 c = x < mp ? mix(col_edge.rgb, col_mid.rgb, x / mp) : mix(col_mid.rgb, col_in.rgb, (x - mp) / (1.0 - mp));
	float e = col_in.a * (1.0 + life.w * exp(-age * 9.0));
	float soft = 1.0;
	if (soft_d > 0.0) {
		float dz = texture(depth_tex, screen_uv).r;
		vec4 vp = inv_proj * vec4(screen_uv * 2.0 - 1.0, dz, 1.0);
		soft = clamp((-vp.z / vp.w - view_z) / soft_d, 0.0, 1.0);
	}
	float a = cov * edge_k * soft * smoothstep(0.25, near, view_z);
	return vec4(c * e * a, a * col_edge.a);
}
#endif
