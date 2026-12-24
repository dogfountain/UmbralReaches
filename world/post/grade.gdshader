shader_type canvas_item;

// The night's colour grade (a ColorRect over the 3D view, world/main.tscn Grade/Rect; values in world/post/grade_material.tres).
// (30 Nov, the visuals audit: these defaults ARE the material's values, one set of numbers. Three sets (here, the material and
// zone.gd's own sharpen) disagreed: the material's sharpen never reached the screen, and six of its values never loaded at all (its
// '#' comment lines are not comments in a .tres: see the material's head), so these defaults drew instead. region_grade.gd falls
// back to these when it cannot read the material.)
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float sharpen = 1.15;         // the unsharp mask with no anti-aliasing (zone.gd halves it under an AA method or FSR 2)
uniform float sharpen_clamp = 0.05;   // caps halos
uniform float band_lo = 200.0;        // degrees
uniform float band_hi = 245.0;
uniform float hue_pull = 0.16;
uniform float pull_lit = 0.35;         // share of the hue pull kept at moonlit values (V > ~0.3); the darks keep all of it. < 1: the shade
                                       // goes blue (night vision, the Purkinje shift) while lit faces keep their local colour (24 Nov AAA pass)
uniform float jewel = 0.0;             // extra saturation at dark-to-mid values (V ~0.05-0.4) on coloured pixels: jewel tones in a dark frame (off: the material says why)
uniform float jewel_min_s = 0.22;      // ... only where the colour is already there (S above this): grey stays grey, noise stays quiet
uniform float warm_protect = 1.0;
uniform float warm_min_v = 0.04;       // warm hues below this brightness are not protected
uniform float green_lo = 70.0;         // greens/teals from here to 200 deg keep their hue
uniform vec3 shadow_tint = vec3(0.08, 0.05, 0.2);
uniform vec3 mid_tint    = vec3(0.55, 0.48, 0.62);
uniform vec3 high_tint   = vec3(0.95, 0.9, 0.88);
uniform float split_amount = 0.045;
uniform float saturation = 1.38;
uniform float warm_saturation = 1.2;   // protected warm light (fire, candles, gold) gets its own push: warm/cool contrast
uniform float warm_lean = 1.0;         // keep low-saturation pixels lit by warm light (lantern pools); 0 = off
uniform float warm_lean_lo = 1.15;     // red/blue ratio where that starts
uniform float violet_protect = 0.75;   // bright, saturated violet emissives (rift, gloom magic) keep part of their hue
uniform float black_crush = 0.012;     // (30 Nov: the 0.055 that drew clipped every input under 17/255 to black and squeezed 17-28 into 0-9:
                                       // the shade the lighting builds was thrown away. Now only 0-4/255 go to black)
uniform float contrast = 1.15;         // S-curve on luminance about `pivot` (hue kept); 1 = off (30 Nov: 1.36 about 0.18, stacked on AgX's 1.3)
uniform float pivot = 0.12;
uniform float highlight_gain = 0.14;   // lifts the top of the range (moonlit stone, foam, the moon); 0.10 -> 0.14 holds the top with the softer curve
uniform float vignette = 0.34;
uniform float grain = 0.014;
uniform float gloom : hint_range(0.0, 1.0) = 0.0;   // driven by the player's Gloom meter
uniform float gloom_world : hint_range(0.0, 1.0) = 0.0;   // GloomWorld's eased severity: the night cools, drains and closes in; fire keeps its colour
uniform float hurt : hint_range(0.0, 1.0) = 0.0;    // flash when an enemy fills the dark (Zone)
uniform vec2 hurt_dir = vec2(0.0);                    // screen-space direction of the attacker, 0 = all round
uniform float wounds : hint_range(0.0, 1.0) = 0.0;  // how near the Wounds bar is to hollowing you (Zone, eased; 0 under half a bar): the frame's rim
                                                    // bleeds, drains and beats like a heart. The middle of the frame is never touched
uniform float wound_beat : hint_range(0.0, 1.0) = 1.0;   // the beat's depth (Reduce Flashes: a quarter, the rim holds nearly still)
uniform float pre_tonemap = 0.0;      // 1: the hue pull, saturation, split tone and contrast were done on the HDR colour before the tonemap
                                      // (world/post/grade_hdr.glsl, VIS-1; Zone sets it): skip them here (and the black crush with them)

vec3 rgb2hsv(vec3 c) {
    vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
    vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
    vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
    float d = q.x - min(q.w, q.y);
    return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-10)), d / (q.x + 1e-10), q.x);
}
vec3 hsv2rgb(vec3 c) {
    vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
    return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}
float wrapd(float a) { return a - 360.0 * round(a / 360.0); }

float grain_hash(uvec2 p, uint seed) {
    uint n = (p.x * 374761393u + p.y * 668265263u) ^ seed;
    n = (n ^ (n >> 13u)) * 1274126177u;
    return float(n & 65535u) / 65535.0;
}

void fragment() {
    vec2 px = 1.0 / vec2(textureSize(screen_tex, 0));

    // (30 Nov: the chromatic aberration is gone. At 0.0008 its offset was under a pixel everywhere, and through this nearest-filtered
    // sampler it snapped to 0 or 1 pixel: a hard red/blue split in the outer ring of the frame (the fringes on stars and lamps) and
    // nothing in the middle. Two screen reads a pixel saved.)
    vec3 col = texture(screen_tex, SCREEN_UV).rgb;

    // Unsharp mask for crunchy PS2 edge bite.
    vec3 blur = (
        texture(screen_tex, SCREEN_UV + vec2(px.x, 0.0)).rgb +
        texture(screen_tex, SCREEN_UV - vec2(px.x, 0.0)).rgb +
        texture(screen_tex, SCREEN_UV + vec2(0.0, px.y)).rgb +
        texture(screen_tex, SCREEN_UV - vec2(0.0, px.y)).rgb
    ) * 0.25;
    col += clamp((col - blur) * sharpen, -vec3(sharpen_clamp), vec3(sharpen_clamp));

    if (pre_tonemap < 0.5) {
    vec3 hsv = rgb2hsv(max(col, 0.0));
    float h = hsv.x * 360.0;
    // warm survives only where it is BRIGHT (fire, candles, lit windows, gold): dim warm-brown
    // stone under blue moonlight goes blue instead of reading magenta
    // Dim wood/earth keep hue too (was sat>0.25 only): otherwise brown stone went navy under the moon.
    float warm = smoothstep(8.0, 16.0, h) * (1.0 - smoothstep(58.0, 66.0, h))
               * smoothstep(0.12, 0.35, hsv.y) * smoothstep(warm_min_v, warm_min_v + 0.28, hsv.z);
    // a fire's core clips toward white: too pale for the band test above, so the hue pull and the
    // azure split tone turned every brazier and hearth flame icy blue-white (r29). Bright pixels that
    // still lean warm (red over blue, not green) keep their colour.
    vec3 cw = max(col, 0.0);
    warm = max(warm, smoothstep(0.62, 0.9, hsv.z) * smoothstep(0.015, 0.08, cw.r - cw.b) * step(cw.g, cw.r * 1.08));
    // ENS art pass: lantern and fire light pooling on grey ground mixes with the blue moon into a low-
    // saturation warm grey, which failed the tests above and was pulled blue, so a lantern lit no
    // warm pool at all. Pixels where red clearly leads blue (r > 1.3 b) are lit by a warm source: keep
    // them. Moonlit brown wood and stone sit near r = 1.2 b and still go blue.
    warm = max(warm, smoothstep(warm_lean_lo, warm_lean_lo + 0.3, cw.r / max(cw.b, 1e-3))
               * step(cw.g, cw.r * 1.05) * smoothstep(0.03, 0.09, hsv.z) * warm_lean);
    // strong reds (health bars, telegraphs, blood, hit sparks) sat outside the warm band and were
    // pulled all the way round to blue-violet. Saturated, lit reds (-20..12 deg) keep their hue; dull
    // or dark red-browns (stone, wood, earth) still go blue under the moon (r29, register from A).
    float hr = h > 180.0 ? h - 360.0 : h;
    warm = max(warm, smoothstep(-26.0, -18.0, hr) * (1.0 - smoothstep(10.0, 16.0, hr))
               * smoothstep(0.5, 0.65, hsv.y) * smoothstep(0.28, 0.45, hsv.z));
    // greens and teals (moss, ferns, glow magic) keep their hue
    float teal = smoothstep(green_lo - 12.0, green_lo, h) * (1.0 - smoothstep(188.0, 200.0, h))
               * smoothstep(0.18, 0.4, hsv.y) * smoothstep(0.1, 0.3, hsv.z);
    float d_lo = wrapd(band_lo - h), d_hi = wrapd(band_hi - h);
    float dh = abs(d_lo) < abs(d_hi) ? d_lo : d_hi;
    dh = (h >= band_lo && h <= band_hi) ? 0.0 : dh;
    // Partly protected pixels (fire-lit skin and cloth at the edge of the warm band) blend the
    // kept colour and the fully pulled colour in RGB. Rotating the hue part-way would march red
    // through magenta on its way to blue; an RGB blend goes through a dull neutral instead.
    // bright saturated violet (250-300 deg, S > 0.6, V > 0.5) is magic, not moonlit stone: let part of it
    // through so rift light and gloom spells read apart from the blue world (r30 critique, finding 3b)
    float violet = smoothstep(244.0, 252.0, h) * (1.0 - smoothstep(296.0, 304.0, h))
                 * smoothstep(0.55, 0.7, hsv.y) * smoothstep(0.45, 0.65, hsv.z) * violet_protect;
    float k = (1.0 - warm * warm_protect) * (1.0 - teal) * (1.0 - violet);
    // plain greens keep less of the saturation push: grass and leaf are a mood, not the brightest colour in the frame
    float green_k = smoothstep(70.0, 100.0, h) * (1.0 - smoothstep(150.0, 170.0, h));
    float jw = jewel * smoothstep(0.035, 0.12, hsv.z) * (1.0 - smoothstep(0.32, 0.62, hsv.z)) * smoothstep(jewel_min_s, jewel_min_s + 0.2, hsv.y);
    hsv.y = min(hsv.y * mix(saturation, warm_saturation, warm) * (1.0 - 0.24 * green_k) * (1.0 + jw * (1.0 - 0.5 * green_k)), 1.0);
    vec3 kept = hsv2rgb(vec3(hsv.x, hsv.y, hsv.z));
    float hp = hue_pull * mix(1.0, pull_lit, smoothstep(0.08, 0.34, hsv.z));
    // (26 Nov 120 fps pass: inside the band, or where the pull is fully off, the pulled colour is the kept one: skip its conversion)
    col = kept;
    if (dh != 0.0 && k > 0.0) {
        vec3 pulled = hsv2rgb(vec3(fract((h + dh * hp) / 360.0), hsv.y, hsv.z));
        col = mix(kept, pulled, k);
    }

    float l = dot(col, vec3(0.2126, 0.7152, 0.0722));
    vec3 tint = mix(shadow_tint, mid_tint, smoothstep(0.0, 0.32, l));
    tint = mix(tint, high_tint, smoothstep(0.42, 0.88, l));
    col = mix(col, l * tint * 2.35, split_amount * (1.0 - warm) * (1.0 - teal) * (1.0 - violet));
    col = max(col - black_crush, 0.0) / (1.0 - black_crush);
    // contrast on luminance only, so the S-curve deepens shadows and lifts lights without
    // shifting hue or clipping colour channels apart
    float lc = max(dot(col, vec3(0.2126, 0.7152, 0.0722)), 1e-5);
    float lt = lc < pivot ? pivot * pow(lc / pivot, contrast)
                          : 1.0 - (1.0 - pivot) * pow(max(1.0 - lc, 0.0) / (1.0 - pivot), contrast);
    lt += highlight_gain * smoothstep(0.35, 0.9, lc) * (1.0 - lc);
    col *= lt / lc;
    }   // (pre_tonemap: the block above is grade_hdr.glsl's on the HDR colour; keep the two in step)

    // Gloom, the world's share (core/world/gloom_world.gd): colour drains, the night goes cold and dark, the frame
    // closes in. Light that is plainly warm (red over blue: fires, lamps, lit windows) is spared and pushed a
    // little warmer, so a kindled flame reads brighter against the grey.
    float gw = gloom_world;
    float vig_k = vignette;
    float vig_in = 0.32;
    if (gw > 0.001) {
        float gl = dot(col, vec3(0.2126, 0.7152, 0.0722));
        float fire = smoothstep(1.12, 1.7, col.r / max(col.b, 1e-3)) * smoothstep(0.04, 0.16, gl);
        float spare = 1.0 - fire;
        col = mix(col, vec3(gl), gw * 0.7 * spare);
        col *= mix(vec3(1.0), vec3(0.78, 0.92, 1.12), gw * spare);
        col *= 1.0 - 0.3 * gw * spare;
        col = mix(col, col * vec3(1.18, 1.0, 0.86), fire * gw * 0.6);
        vig_k = vignette * (1.0 + gw * 1.1);
        vig_in = 0.32 - 0.14 * gw;
    }
    col *= 1.0 - smoothstep(vig_in, 0.88 - 0.1 * gw, distance(SCREEN_UV, vec2(0.5))) * vig_k;
    // Gloom: a violet fringe from the frame. The centre stays clear, so a boss you are reading
    // does not disappear into the clock. Past half a bar the fringe breathes, once a second.
    if (gloom > 0.001) {
        float edge = smoothstep(0.42, 1.02, length(SCREEN_UV - vec2(0.5)) * (1.05 + gloom * 0.45));
        float gv = edge * gloom;
        float breath = 0.82 + 0.18 * sin(TIME * 1.7) * smoothstep(0.45, 0.7, gloom);
        vec3 fringe = col * vec3(0.62, 0.4, 1.05);
        col = mix(col, fringe, gv * 0.85 * breath);
        col *= 1.0 - gv * 0.18;
    }
    // Wounds near the end: the rim loses its colour and takes a dark red that beats, two beats and a rest (about 66 a minute, 90 at the last).
    // Added light as well as a tint: a night's rim is near black, and a tint alone multiplied nothing (what the Gloom fringe above does is
    // meant to darken; this has to be seen). Nothing inside ~0.6 of the way to the corner, so a fight stays readable.
    if (wounds > 0.001) {
        vec2 wd = (SCREEN_UV - vec2(0.5)) * 2.0;
        float ring = smoothstep(0.56, 1.3, length(wd * vec2(0.96, 1.0)) + 0.05 * sin(atan(wd.y, wd.x) * 5.0 + 1.3) + 0.03 * sin(atan(wd.y, wd.x) * 11.0));
        float ph = fract(TIME * 1.1);
        float beat = exp(-ph * 7.0) + 0.6 * exp(-abs(ph - 0.24) * 16.0);
        float w = ring * wounds;
        col = mix(col, vec3(dot(col, vec3(0.2126, 0.7152, 0.0722))) * vec3(1.05, 0.72, 0.72), w * 0.75);
        col = mix(col, col * 0.45, w * 0.8);
        col += vec3(0.27, 0.014, 0.022) * w * w * (0.55 + 0.6 * beat * wound_beat);
    }
    // Hurt: a blood-violet bite from the frame edge, biased toward the attacker
    if (hurt > 0.001) {
        vec2 hd = SCREEN_UV - vec2(0.5);
        float side = length(hurt_dir) > 0.01 ? clamp(dot(normalize(hd + 1e-4), normalize(hurt_dir)) * 0.5 + 0.5, 0.0, 1.0) : 1.0;
        float hv = smoothstep(0.25, 0.75, length(hd) * 1.25) * hurt * (0.35 + 0.65 * side * side);
        col = mix(col, vec3(0.55, 0.04, 0.16), hv * 0.5);   // r39: capped (was 0.75), the ground telegraphs must stay readable through a hit
    }
    uint seed = uint(fract(TIME * 17.0) * 65536.0);
    col += (grain_hash(uvec2(FRAGCOORD.xy), seed) - 0.5) * grain;
    COLOR = vec4(col, 1.0);
}
