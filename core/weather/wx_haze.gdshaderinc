// THE STORM'S HAZE FOR WHAT BURNS IN IT (the air pass, weather_air.gdshader, hazes every pixel to the depth of the SOLID scene behind it: a
// flame, a spell or a glow five paces off in a fog bank was given the haze of the hill a hundred metres past it, and all but went out).
// An additive or alpha-blended effect that includes this is drawn after that pass (CoverMaterials lifts every material whose shader has
// this include over it) and dims itself by the haze between it and the eye:
//     ALPHA *= wx_through(VERTEX, INV_VIEW_MATRIX);          the last line of fragment(); premultiplied: ALBEDO too
// Water, glass, falls and the sky's own sheets keep the air pass's haze: what stands behind them is as far as they are.
// Clear air: 1, one comparison.
#ifndef UMBRAL_WX_HAZE_INC
#define UMBRAL_WX_HAZE_INC
global uniform vec4 wx_haze;      // x extinction per metre, y 1 / the height it thins over (0: even), z the ground's height, w the most it covers (weather_fx.gd)

// the share of a fragment's light that reaches the eye (vtx: fragment()'s VERTEX, view space)
float wx_through(vec3 vtx, mat4 inv_view) {
	if (wx_haze.x <= 0.0) {
		return 1.0;
	}
	float mid = (inv_view * vec4(vtx * 0.5, 1.0)).y;
	float s = wx_haze.x * exp(-max(mid - wx_haze.z, 0.0) * wx_haze.y);
	return max(exp(-s * length(vtx)), 1.0 - wx_haze.w);
}
#endif
