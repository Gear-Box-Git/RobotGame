shader_type spatial;
// Conveyor belt running along UV.y, with cleats and arrows. `speed` is in metres per second.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float speed = 5.0;
uniform vec3 rubber : source_color = vec3(0.055, 0.055, 0.06);
uniform vec3 paint : source_color = vec3(0.90, 0.56, 0.05);

void fragment() {
	vec2 size = UV2;
	vec2 p = vec2(UV.x - size.x * 0.5, UV.y - TIME * speed);
	float fine = texture(grain, p * 0.35).r;
	float px = length(fwidth(UV));
	float cleat = abs(fract(p.y / 0.6) - 0.5) * 0.6;
	float raised = 1.0 - smoothstep(0.05, 0.05 + px, cleat);
	vec3 c = rubber * (0.7 + 0.7 * fine) * (1.0 + raised * 0.9);
	// Arrow every three metres, pointing the way the belt runs.
	float along = fract((p.y + abs(p.x) * 0.9) / 3.0) * 3.0;
	float arrow = smoothstep(0.0, px, along) * (1.0 - smoothstep(0.45, 0.45 + px, along)) * (1.0 - smoothstep(size.x * 0.32, size.x * 0.32 + px, abs(p.x)));
	c = mix(c, paint * (0.6 + 0.5 * fine), arrow * smoothstep(0.25, 0.45, fine + 0.1));
	float rim = smoothstep(size.x * 0.5 - 0.22, size.x * 0.5 - 0.22 + px, abs(p.x));
	ALBEDO = mix(c, rubber * 0.6, rim);
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
}
