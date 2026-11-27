// An additive card under fog (27 Nov). The engine mixes the fog's colour into a surface's colour BEFORE the blend, and an additive
// blend then adds colour x alpha to the frame. A card that fades by its colour alone (ALBEDO to black, ALPHA left at 1) therefore
// adds the fog's colour over its WHOLE quad in any mist or haze: a lit rectangle round every lamp, and a lit square where a wisp or
// an unlit lamp draws nothing at all (seen on a test quad: black sky, the card's empty corner at the fog's own colour).
// Putting the fade in ALPHA keeps the picture exactly as it was in clear air (colour x alpha is unchanged) and lets the fog reach
// only the pixels the card itself lights. Use:  vec4 o = add_rgba(colour);  ALBEDO = o.rgb;  ALPHA = o.a;
#ifndef UMBRAL_ADDITIVE_FOG_INC
#define UMBRAL_ADDITIVE_FOG_INC
vec4 add_rgba(vec3 v) {
	float a = clamp(max(v.r, max(v.g, v.b)), 0.0, 1.0);
	return vec4(v / max(a, 1e-4), a);
}
#endif
