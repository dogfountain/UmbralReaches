shader_type fog;
// THE AIR UNDER THE TREES (24 Nov AAA night pass; core/world/night_air.gd). A box of haze that follows the camera through the woods,
// its density eased by how many trees stand round it (none on open land), with slow world-space noise drifting on the wind so the
// moon's beams through the canopy gaps have structure and move. The beams themselves are the moon's real shadow map in the froxel
// fog (Hillaire 2015; Wronski 2014): this only gives them air to show in. Cost: froxels inside the box, two noise octaves each.

uniform float density = 0.0;            // eased by night_air.gd: forest weight x tier x the weather's shaft_mul
uniform vec3 albedo : source_color = vec3(0.5, 0.54, 0.62);
uniform float noise_scale = 0.055;      // 1/m: ~18 m blobs
uniform vec3 drift = vec3(0.0);         // world m, integrated from the wind (the noise moves with the air, never swims with the camera)
uniform float floor_k = 0.35;           // the thinnest the air gets between the noise's blobs
// (10 Dec, PROBLEMS "the light outside a wood"): the box rides with the camera, so it stood over the open land past the tree line
// too, and its albedo (source_color: ~0.21-0.34 linear) made it three parts absorber to one part scatter: from inside a wood the
// moonlit land beyond read dark. Two terms fix it: `mask`, the trees per 16 m cell round the camera (night_air.gd), holds the
// air to where trees stand; `extinction_k` takes the air's extinction down and divides it back out of the albedo, so the light
// the beams scatter (density x albedo) is what it was and only the darkening goes.
uniform sampler2D mask : filter_linear, repeat_disable;
uniform vec2 mask_origin = vec2(0.0);   // world xz of the mask's corner
uniform float mask_size = 128.0;        // m the mask covers on a side
uniform float extinction_k = 0.35;      // the albedo's largest channel / extinction_k must stay under 1 (0.342 / 0.35)

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x), mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x), mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fog() {
	vec3 p = (WORLD_POSITION - drift) * noise_scale;
	float n = vnoise(p) * 0.65 + vnoise(p * 2.7 + 7.1) * 0.35;
	// thickest low (the ground mist), thinning up through the crowns; soft at every side of the box
	float h = UVW.y;
	float hf = smoothstep(0.0, 0.08, h) * mix(1.0, 0.25, smoothstep(0.25, 1.0, h));
	vec3 e = min(UVW, 1.0 - UVW);
	float edge = smoothstep(0.0, 0.18, min(e.x, e.z)) * smoothstep(0.0, 0.1, 1.0 - h);
	float trees = texture(mask, (WORLD_POSITION.xz - mask_origin) / mask_size).r;
	DENSITY = density * extinction_k * trees * mix(floor_k, 1.4, smoothstep(0.25, 0.85, n)) * hf * edge;
	ALBEDO = min(albedo / extinction_k, vec3(1.0));
}
