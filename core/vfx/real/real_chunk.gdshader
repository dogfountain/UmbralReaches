shader_type spatial;
render_mode cull_disabled, shadows_disabled, diffuse_lambert, specular_schlick_ggx;
// Solid debris of the real-FX kit: a real faceted mesh (art/models/vfx/chunk.obj, shard.obj) per particle, tumbling in three
// dimensions and LIT by the scene (the moon, the cast's own light), the way PoE throws mesh particles off a blast. Opaque: it
// sorts with the world and takes shadow like a stone does. Its edges glow while it is fresh and it shrinks to nothing at the end
// of its life (no alpha). Arcs, bounces and the tumble come from real_motion.gdshader in mesh_mode.
// Per pool slot: tint (albedo), glow (HDR heat), glow_decay, rough, metal.

uniform vec4 tint : source_color = vec4(0.07, 0.065, 0.07, 1.0);
uniform vec3 glow = vec3(2.4, 0.7, 0.15);
uniform float glow_decay = 3.0;
uniform float rough = 0.85;
uniform float metal = 0.0;

varying float v_age;

void vertex() {
	v_age = INSTANCE_CUSTOM.w;
	VERTEX *= 1.0 - smoothstep(0.78, 1.0, v_age);
}

void fragment() {
	ALBEDO = tint.rgb;
	ROUGHNESS = rough;
	METALLIC = metal;
	float heat = pow(max(0.0, 1.0 - v_age), glow_decay);
	float rim = pow(max(0.0, 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)))), 2.0);
	EMISSION = glow * heat * (0.18 + 0.9 * rim);
}
