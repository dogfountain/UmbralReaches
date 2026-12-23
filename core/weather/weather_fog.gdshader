shader_type fog;
// THE WEATHER'S BODY OF AIR (weather_fx.gd): one FogVolume box riding with the camera, inside the volumetric fog, so it is LIT by every
// lamp, fire and the moon like real murk: a fog bank rolling in low over the ground, a blizzard's whiteout, a dust storm's brown wall,
// the ash murk, the pale ghost mist with its half-seen shapes. Density is rolled by a two-octave 3D value noise that drifts with the wind
// and boils, thins with height above the ground (`top`) and toward the box's edges (no seam where it ends).
// Cost: the froxels inside the box, one noise pair each (the volumetric fog's own grid; nothing when the volume is hidden).

uniform float dens = 0.0;                 // added extinction at the thickest
uniform vec3 alb : source_color = vec3(0.6, 0.65, 0.75);
uniform vec3 emit : source_color = vec3(0.0);
uniform vec3 roll = vec3(0.0);            // the noise's place at the volume's centre, SUMMED by the script from the wind, the camera's walk and `scale` (wind x clock raced and flickered at every change of wind)
uniform vec2 drift = vec2(0.0);           // xz metres the figures have drifted (summed)
uniform float clock = 0.0;
uniform float ground = 0.0;
uniform float top = 8.0;                  // metres above the ground it thins over
uniform float lumpy = 0.6;                // 0 even .. 1 banks and holes
uniform float scale = 0.05;               // the rolls' size (1/m)
uniform float shapes = 0.0;               // ghost mist: tall pale columns that drift (the half-seen figures)

float h31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vn(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(h31(i), h31(i + vec3(1, 0, 0)), f.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), f.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

void fog() {
	vec3 p = WORLD_POSITION;
	vec3 r3 = (p - OBJECT_POSITION) * scale + roll;
	float n = vn(r3 + vec3(0.0, clock * 0.02, 0.0)) * 0.65 + vn(r3 * 2.7 - vec3(clock * 0.05, 0.0, 0.0)) * 0.35;
	float body = mix(1.0, smoothstep(0.32, 0.72, n) * 1.6, lumpy);
	float h = max(p.y - ground, 0.0);
	body *= exp(-h / max(top, 0.5));
	vec3 e = abs(UVW * 2.0 - 1.0);
	body *= (1.0 - smoothstep(0.7, 1.0, max(e.x, e.z))) * (1.0 - smoothstep(0.8, 1.0, e.y));
	float fig = 0.0;
	if (shapes > 0.001) {
		// tall pale shapes the height of a man, drifting slowly, each there and gone
		vec2 q = p.xz - drift;
		vec2 cell = floor(q / 9.0);
		vec2 c = (cell + 0.25 + 0.5 * vec2(h31(vec3(cell, 1.0)), h31(vec3(cell, 2.0)))) * 9.0;
		float on = smoothstep(0.55, 0.85, sin(clock * 0.17 + h31(vec3(cell, 3.0)) * 40.0));
		float r = length(q - c);
		float col = smoothstep(0.75, 0.25, r) * smoothstep(0.0, 0.4, h) * smoothstep(2.1, 1.5, h);
		fig = col * on * shapes;
	}
	DENSITY = dens * (body + fig * 2.5);
	ALBEDO = alb;
	EMISSION = emit * (0.6 + 0.4 * body + fig * 2.0);
}
