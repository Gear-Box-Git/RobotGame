shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Spectators hop out of step with each other. INSTANCE_CUSTOM: x phase, y eagerness.
uniform float lift = 0.0;
varying vec3 tint;

void vertex() {
	float t = TIME * (2.5 + INSTANCE_CUSTOM.y * 3.0) + INSTANCE_CUSTOM.x * 6.283;
	float hop = max(sin(t), 0.0) * INSTANCE_CUSTOM.y;
	VERTEX.y += hop * 0.22;
	VERTEX.x += sin(t * 0.5) * 0.06 * VERTEX.y;
	tint = UV.y > 0.5 ? vec3(0.62, 0.43, 0.32) * (0.5 + INSTANCE_CUSTOM.z * 0.8) : COLOR.rgb;
}

void fragment() {
	ALBEDO = tint;
	EMISSION = tint * lift;
	ROUGHNESS = 1.0;
}
