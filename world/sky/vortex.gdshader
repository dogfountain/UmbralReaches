shader_type sky;
render_mode use_half_res_pass;

// Global instead of TIME: TIME flags the whole shader as realtime and QUALITY
// would GGX-filter the cubemap every frame. Cubemap pass does not read this.
global uniform float sky_time;

#include "res://world/sky/sky_stars.gdshaderinc"
#include "res://world/sky/sky_vistas.gdshaderinc"

uniform vec3 col_deep  = vec3(0.024, 0.039, 0.153); // abyss  #060A27
uniform vec3 col_rift  = vec3(0.357, 0.176, 0.839); // rift   #5B2DD6
uniform vec3 col_lilac = vec3(0.663, 0.545, 1.000); // lilac  #A98BFF
uniform vec3 col_hex   = vec3(0.753, 0.302, 1.000); // hex    #C04DFF
uniform vec3 vortex_dir = vec3(0.0, 0.35, -1.0);
uniform vec3 moon_dir   = vec3(0.6, 0.45, -0.4);
// (F0, 2 Dec) the moon's course as a global (light_director.gd `moon_dir_w`): moon_course.gd wrote the uniform above every
// half degree of the course, and every uniform write re-baked the radiance (the ~20 ms frame about every 32 s). A global
// write re-bakes nothing: the sky and the half-res pass follow it each frame; the radiance keeps the moon of its last bake
// (a tenth of a degree a few seconds old in the reflections). The uniform stands until the global is first set.
global uniform vec3 moon_dir_w;
vec3 moon_now() {
    return dot(moon_dir_w, moon_dir_w) > 0.25 ? moon_dir_w : moon_dir;
}
uniform float twist = 3.8;          // arm tightness
uniform float arm_scale = 3.4;      // size of the star clouds
uniform float detail_scale = 9.0;   // fine filaments
uniform float spin_speed = 0.015;   // revolutions per second
uniform float spin_phase = 0.0;     // revolutions; keeps the angle continuous when spin_speed changes (reactivity.gd)
uniform float intensity = 0.2;      // 24 Nov sky pass: a distant, subdued story presence, well under the fires, the windows and the moon (was 1.1; the zone's environment.tres sets the same 0.2)
uniform float vortex_size = 0.6;    // the vortex's extent on the sky, against its first size (1.0)
// The living sky (core/world/night_life/sky_life.gd): the moon's phase and its eclipse, constellations, aurora
// nights, a cloud deck lit from below by the fires on the ground. All default to the old sky.
global uniform float sky_moon_phase;   // (globals, not uniforms: a uniform written re-bakes the radiance in QUALITY mode; the cubemap pass reads none of these)
#define moon_phase sky_moon_phase
//     // 0 new .. 0.5 full .. 1 new (waxing = lit on the right); tied to the night count
global uniform float sky_moon_glow;
#define moon_glow sky_moon_glow
//      // the disc, corona and streaks: an eclipse takes them to a tenth
global uniform vec3 sky_moon_tint;
#define moon_tint sky_moon_tint
// // and turns what is left of it copper
uniform sampler2D constellations : source_color, hint_default_black, filter_linear, repeat_disable;   // the faint lines only (sky_life.gd)
// the constellations' stars, drawn here as round points (30 Nov, the visuals audit VIS-10: in the 512 x 256 texture a star was a
// 0.7 degree texel, a 12-pixel soft square). Written once by sky_life.gd _set_stars: a shape's centre and the cos of its reach,
// its stars' directions and magnitudes, and each shape's first star and count. Unset: no stars (an empty span).
uniform vec4 const_shape[5];
uniform vec4 const_star[40];
uniform vec2 const_span[5];
global uniform float sky_const_vis;
#define const_vis sky_const_vis
global uniform float sky_aurora;
#define aurora sky_aurora
//         // the veils' strength tonight (0.3 faint .. 1.0 a great night; a surge lifts it)
global uniform float sky_dawn;
#define dawn sky_dawn
//           // the grey before the morning, low in the east (the last tenth of the night)
global uniform vec2 sky_cloud_off;       // how far the cloud deck has drifted, SUMMED by sky_life.gd (time x speed jumped the whole deck at every change of speed)
global uniform float sky_cloud_cover;
#define cloud_cover sky_cloud_cover
//    // 0 clear .. 1 a deck of cloud (the weather's fronts raise it)
global uniform vec4 sky_fire0;
global uniform vec4 sky_fire1;
global uniform vec4 sky_fire2;
global uniform vec4 sky_fire3;
global uniform vec4 sky_fire4;
global uniform vec4 sky_fire5;
global uniform float sky_dim;            // the eclipse's dimming of the vortex (moon_course.gd), times `intensity`
//          // xyz: the direction to a fire on the ground, w: how strongly it lights the cloud above it
uniform float vistas = 1.0;         // the far ranges and the drain veils (sky_vistas.gdshaderinc); 0 with -- --no-vista-sky (A/B)

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 3; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; }
    return v;
}

float fbm2(vec2 p) {
    return 0.5 * noise(p) + 0.25 * noise(p * 2.03);
}

vec3 vortex(vec3 d) {
    vec3 c = normalize(vortex_dir);
    vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), c));
    vec3 u = cross(c, r);
    float facing = dot(d, c);
    vec2 p = vec2(dot(d, r), dot(d, u)) / max(facing, 0.08) / vortex_size;
    float rad = length(p);
    if (rad >= 1.15) {
        // out past the arms' edge (m = 0, rim = 0, core = 1): the same colour as the full path, without the log, atan and five noises
        return col_deep * intensity * sky_dim;
    }
    float ang = atan(p.y, p.x) + twist * log(rad + 0.04) - (sky_time * spin_speed + spin_phase) * TAU;
    vec2 q = vec2(cos(ang), sin(ang)) * rad;
    float clouds = fbm(q * arm_scale + 3.0);
    float fil = 1.0 - abs(2.0 * fbm2(q * detail_scale - sky_time * 0.02) - 1.0); // ridged filaments (two octaves: the cirrus below spends the third)
    float arms = clouds * 0.75 + fil * fil * 0.4;
    // 24 Nov: thinner arms (a higher floor) that thin out well before the edge, so they dissolve into the sky
    float m = smoothstep(0.5, 1.0, arms)
            * smoothstep(1.15, 0.15, rad) * smoothstep(0.0, 0.15, facing);
    float core = smoothstep(0.02, 0.16, rad);              // dark eye
    float rim  = exp(-pow((rad - 0.22) * 9.0, 2.0));       // bright ring round it
    vec3 col = mix(col_deep, col_rift, m);
    col = mix(col, col_lilac, m * m * 0.6);
    col += col_hex * rim * 0.3 * smoothstep(0.0, 0.15, facing);
    return col * core * intensity * sky_dim;
}

// A deck of cloud on a plane overhead: dark, edged with moonlight, lit warm from below over the fires on the ground.
vec4 cloud_layer(vec3 d, vec3 col) {
    if (cloud_cover < 0.01 || d.y < 0.02) {
        return vec4(col, 1.0);
    }
    vec2 p = d.xz / (d.y + 0.3) * 1.5 - sky_cloud_off;
    float c = fbm(p * 1.4) * 0.7 + fbm(p * 3.1 + 7.0) * 0.3;
    float edge = 1.0 - cloud_cover * 0.85;
    float m = smoothstep(edge, edge + 0.22, c) * smoothstep(0.02, 0.22, d.y);
    vec3 lit = vec3(0.0);
    vec4 fire_glow[6] = vec4[](sky_fire0, sky_fire1, sky_fire2, sky_fire3, sky_fire4, sky_fire5);
    for (int i = 0; i < 6; i++) {
        float s = fire_glow[i].w;
        lit += vec3(1.0, 0.52, 0.22) * s * pow(max(dot(d, fire_glow[i].xyz), 0.0), 5.0);
    }
    vec3 cc = col_deep * 0.7 + vec3(0.035, 0.05, 0.1) * (0.4 + c) + lit * (0.25 + 0.75 * m);
    return vec4(mix(col, cc, m * 0.85), 1.0 - m * 0.9);   // the alpha carries the cloud: the stars are drawn behind it
}

void sky() {
    if (AT_CUBEMAP_PASS) {
        // 24 Nov sky pass: the visible vortex went dim and high, but the radiance (ambient aerial perspective, the fog on the
        // far land) keeps what it was tuned to: the old low-north direction and the old palette, fixed here, not read from
        // the uniforms the sky pass now dims
        vec3 rad_dir = normalize(vec3(vortex_dir.x, min(vortex_dir.y, 0.35 * length(vortex_dir.xz)), vortex_dir.z));
        const vec3 rad_deep = vec3(0.012, 0.025, 0.14);
        const vec3 rad_rift = vec3(0.28, 0.22, 0.95);
        const vec3 rad_lilac = vec3(0.55, 0.62, 1.0);
        float facing = dot(EYEDIR, rad_dir);
        float k = smoothstep(-0.1, 0.6, facing);
        float ang = atan(EYEDIR.x, EYEDIR.z);
        float arms = 0.5 + 0.5 * sin(ang * 3.0 + EYEDIR.y * 2.2);
        vec3 col = mix(rad_deep, rad_rift * 0.42, k);
        col = mix(col, rad_lilac * 0.28, k * arms * 0.45);
        col += vec3(0.035, 0.04, 0.07) * k;
        // radiance feeds ambient and aerial perspective: a cool silver horizon band lifts the shade
        // sides and the far land, and the ground half bounces a dim blue-green instead of abyss blue
        float below = smoothstep(0.0, -0.45, EYEDIR.y);
        col = mix(col, vec3(0.045, 0.07, 0.095), below * 0.75);
        // the band follows the moon: silver-lilac on its side, a deeper teal-blue away from it, so the far land
        // (fog takes this radiance) goes warm-pale toward the moon and cool-dark the other way; same mean light
        vec2 hd = normalize(EYEDIR.xz + vec2(1e-4));
        vec2 mh = normalize(moon_now().xz + vec2(1e-4));
        float toward = dot(hd, mh) * 0.5 + 0.5;
        vec3 band = mix(vec3(0.052, 0.098, 0.168), vec3(0.108, 0.122, 0.178), toward);
        // haze is densest low and thins with height: peaks (higher in the sky than the valley floor) take a
        // darker, cooler fog colour, so their tops stay crisp against the lit sky instead of greying out
        col += band * pow(1.0 - abs(EYEDIR.y), 10.0);
        // 24 Nov lighting pass, the ambient bake (Environment ambient reads this cubemap's lowest mip): a dark blue-violet
        // overhead and a darker warm bounce from the ground, so shaded faces vary with what they face (roofs and ground
        // violet-blue, undersides and lower walls warm). Only above y 0.4 and below y -0.5: the horizon band, which the
        // fog's aerial perspective and the far land read, is untouched. The values are the ambient's colour (0.24, 0.22,
        // 0.34 flat before) pulled darker, so the sum stays under today's (see atmosphere.gd _fog).
        col += vec3(0.20, 0.18, 0.42) * smoothstep(0.4, 0.85, EYEDIR.y);
        col += vec3(0.13, 0.085, 0.07) * smoothstep(-0.5, -0.8, EYEDIR.y);
        COLOR = col;
    } else if (AT_HALF_RES_PASS) {
        vec3 col = vortex(EYEDIR);
        // Starburst spikes: wider than a pixel, so half resolution still holds them.
        float burst = sky_bursts(EYEDIR, 220.0);
        col += burst * vec3(0.86, 0.93, 1.2) * 0.42;
        if (vistas > 0.5) {
            col += vs_veils(EYEDIR, vortex_dir, sky_time) * aurora;
        }
        // (30 Nov, the visuals audit LL-5: the Milky Way's band and dust and the high cirrus are a few degrees across: drawn here at
        // half resolution, under the cloud deck, instead of on every full-resolution sky pixel)
        vec3 mwn = normalize(vec3(0.55, 0.35, 0.75));        // the band's pole: a great circle across the south-west to the north-east
        float mw_d = dot(EYEDIR, mwn);
        float dust = noise(EYEDIR.xy * 6.0 + EYEDIR.z * 3.0) * noise(EYEDIR.xz * 3.5);
        float mw = exp(-mw_d * mw_d * 14.0) * (0.35 + 0.65 * dust * 2.4);
        float above_h = smoothstep(0.02, 0.3, EYEDIR.y);
        col += vec3(0.30, 0.34, 0.52) * mw * 0.05 * above_h;   // the band's own soft light
        col += col_rift * dust * 0.02 * above_h;              // (unmasked until 30 Nov: it showed under the horizon and through the cloud)
        // a faint high haze, streaked, that the moon silvers near itself (what the moon lights; the cloud deck is the weather's)
        vec3 mdh = normalize(moon_now());
        vec2 cp = EYEDIR.xz / (EYEDIR.y + 0.45);
        float cir = smoothstep(0.5, 0.85, noise(vec2(cp.x * 1.4, cp.y * 4.5) + sky_time * 0.0025));
        float cir_lit = 0.25 + 3.0 * pow(max(dot(EYEDIR, mdh), 0.0), 8.0);
        col += vec3(0.20, 0.27, 0.40) * cir * cir_lit * 0.045 * smoothstep(0.06, 0.35, EYEDIR.y);
        vec4 cl = cloud_layer(EYEDIR, col);
        COLOR = cl.rgb;
        ALPHA = cl.a;
    } else {
        vec3 col = HALF_RES_COLOR.rgb;
        // 24 Nov sky pass: a layered field. Few bright stars, many faint ones (more of them in the Milky Way band), each with
        // its own tint and a slow twinkle; the low sky takes them away into the haze.
        // (the band, its dust and the cirrus are drawn at half resolution: above. The faint stars thicken in the band by its
        // shape alone here, without the dust's two noises)
        vec3 mwn = normalize(vec3(0.55, 0.35, 0.75));
        float mw_d = dot(EYEDIR, mwn);
        float mw = exp(-mw_d * mw_d * 14.0) * 0.75;
        float above = smoothstep(0.02, 0.3, EYEDIR.y) * HALF_RES_COLOR.a;
        vec3 stars = sky_star_layer(EYEDIR, 150.0, 0.012, sky_time);
        stars += sky_star_layer(EYEDIR, 420.0, 0.035 + 0.06 * mw, sky_time) * 0.34;
        // (14 Dec, the visual audit 9: under a rain deck the gaps showed the stars at full: a heavy cover veils what shows through it)
        col += stars * above * 0.8 * (1.0 - 0.8 * smoothstep(0.5, 0.9, cloud_cover));
        vec3 md = normalize(moon_now());
        float mu = max(dot(EYEDIR, md), 0.0);
        if (mu > 0.5) {   // the moon's disc, halo, streaks and ghost fall to nothing (pow 10 at 0.5 is 0.001) away from it: the sky's other pixels skip them
            vec3 right = normalize(cross(md, vec3(0.0, 1.0, 0.0)));
            vec3 bitan = normalize(cross(right, md));
            vec3 off = EYEDIR - md * dot(EYEDIR, md);
            float hx = dot(off, right);
            float hy = dot(off, bitan);
            float disc = smoothstep(0.99907, 0.99915, mu);   // crisp: an edge about a pixel and a half (24 Nov; was a 1.5 degree blur)
            // the phase: the lit part of a sphere seen from the front, the light coming round it by `moon_phase`
            float ph = moon_phase * TAU;
            vec2 pd = vec2(hx, hy) / 0.0424;
            vec3 sph = vec3(pd, sqrt(max(1.0 - dot(pd, pd), 0.0)));
            float lit_part = mix(0.06, 1.0, smoothstep(-0.05, 0.05, dot(sph, vec3(sin(ph), 0.0, -cos(ph)))));
            float bright = 0.35 + 0.65 * (0.5 - 0.5 * cos(ph));
            disc *= lit_part * (0.82 + 0.18 * noise(pd * 3.2 + 5.0)) * (0.7 + 0.3 * sph.z);   // a little mare and limb darkening
            float corona = pow(mu, 350.0) * 0.8 + pow(mu, 38.0) * 0.17;   // a soft halo round a crisp disc
            float streak = exp(-abs(hx) * 48.0) * exp(-abs(hy) * 5.5) * pow(mu, 10.0);
            float cross = exp(-abs(hx) * 6.0) * exp(-abs(hy) * 48.0) * pow(mu, 10.0);
            // The old four "ghosts" sat at normalize(mix(md, -md, t)) = md for t < 0.5 (three of them, weights
            // 0.264 + 0.2 + 0.136) and -md (under the horizon, faded out) for the fourth: one Gaussian at the
            // moon is the same image without a loop of normalize/exp per full-res sky pixel.
            float dm = length(EYEDIR - md);
            float ghosts = exp(-dm * dm * 720.0) * 0.6;
            // the moon and its flare toned down about 30 % (Luke, 7 Nov: the moon read too bright), with its light
            // and halved twice more (the moon's glow washed the sky pale and the land with it)
            // behind the cloud, as the stars are (HALF_RES_COLOR.a: 1 clear .. 0.1 the thick of a deck): the disc and its rays go
            // out, a third of the halo stays, the cloud's glow where the moon is
            float clear = smoothstep(0.1, 1.0, HALF_RES_COLOR.a);
            col += vec3(0.72, 0.82, 1.02) * moon_tint * (disc * 0.45 * clear + corona * 0.075 * bright * mix(0.3, 1.0, clear)) * moon_glow;
            col += vec3(0.52, 0.68, 1.05) * moon_tint * (streak * 0.05 + cross * 0.022) * bright * moon_glow * clear;
            col += vec3(0.42, 0.52, 0.92) * ghosts * 0.02 * bright * moon_glow * mix(0.3, 1.0, clear);
        }
        // the constellations: baked once into an equirect texture (a texture fetch per sky pixel, nothing computed)
        vec2 cuv = vec2(atan(EYEDIR.x, -EYEDIR.z) / TAU + 0.5, acos(clamp(EYEDIR.y, -1.0, 1.0)) / PI);
        col += texture(constellations, cuv).rgb * const_vis * HALF_RES_COLOR.a * smoothstep(0.03, 0.2, EYEDIR.y) * (1.0 - smoothstep(0.8, 0.97, EYEDIR.y));   // (the equirect map stretches toward the zenith: the opening's lens looking straight up saw its stars as soft smeared squares)
        // the constellations' stars: a crisp round core (about 1.5 px at 900 rows and a 75 degree view) and a faint halo, tested
        // against each shape's reach first, so a sky pixel outside all five pays five dot products
        if (const_vis > 0.001 && EYEDIR.y > 0.03) {
            float cs = 0.0;
            for (int sh = 0; sh < 5; sh++) {
                if (dot(EYEDIR, const_shape[sh].xyz) < const_shape[sh].w) {
                    continue;
                }
                int first = int(const_span[sh].x);
                int n = int(const_span[sh].y);
                for (int i = 0; i < 12; i++) {
                    if (i >= n) {
                        break;
                    }
                    vec4 st = const_star[first + i];
                    float dd = length(EYEDIR - st.xyz);
                    cs += st.w * (smoothstep(0.0032, 0.0011, dd) + 0.08 * exp(-dd * 220.0));
                }
            }
            col += vec3(0.9, 0.95, 1.0) * cs * const_vis * HALF_RES_COLOR.a * smoothstep(0.03, 0.2, EYEDIR.y);
        }
        col = mix(col_deep * 0.5, col, smoothstep(-0.05, 0.12, EYEDIR.y)); // horizon falloff
        // moon-silvered haze low on the sky: ridges and towers separate from it
        // 24 Nov: dimmer, and it darkens upward faster, so the horizon is where the sky glows and the zenith is dark
        col += vec3(0.075, 0.115, 0.2) * exp(-abs(EYEDIR.y) * 10.0) + vec3(0.006, 0.011, 0.026) * (1.0 - smoothstep(0.0, 0.9, EYEDIR.y));
        col += vec3(0.16, 0.13, 0.12) * dawn * exp(-abs(EYEDIR.y) * 8.0) * pow(max(dot(normalize(EYEDIR.xz + vec2(1e-4)), vec2(0.95, 0.3)), 0.0), 2.0);   // a thinner, brighter band: the ridges read dark against it
        // far ranges past the Realm's own mountains (sky_vistas.gdshaderinc), paler on the moon's side
        vec2 hz = normalize(EYEDIR.xz + vec2(1e-4));
        float toward = dot(hz, normalize(md.xz + vec2(1e-4))) * 0.5 + 0.5;
        float north_fade = smoothstep(0.9, 0.3, dot(hz, normalize(vortex_dir.xz + vec2(1e-4))));
        if (vistas > 0.5) {
            col = vs_far_ranges(EYEDIR, col, mix(vec3(0.05, 0.078, 0.135), vec3(0.092, 0.12, 0.19), toward), col_deep, north_fade);
        }
        COLOR = col;
    }
}
