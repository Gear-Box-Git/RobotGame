shader_type spatial;
render_mode unshaded;
// Stadium screen: a dancing equaliser with a sweep line.
uniform vec3 color_a : source_color = vec3(0.0, 0.8, 1.0);
uniform vec3 color_b : source_color = vec3(1.0, 0.1, 0.7);

float hash(float n) {
	return fract(sin(n * 91.17) * 43758.5453);
}

void fragment() {
	vec2 uv = UV / UV2;
	float n = 26.0;
	float col = floor(uv.x * n);
	float beat = TIME * 2.0 + hash(col) * 20.0;
	float level = 0.18 + 0.62 * abs(sin(beat) * sin(beat * 0.37 + col * 0.4));
	float row = floor(uv.y * 16.0) / 16.0;
	vec2 f = vec2(fract(uv.x * n), fract(uv.y * 16.0));
	float cell = step(0.15, f.x) * step(0.2, f.y);
	vec3 c = mix(color_a, color_b, row) * cell * (row < level ? 1.1 : 0.05);
	c += color_a * 0.5 * smoothstep(0.03, 0.0, abs(fract(TIME * 0.13) - uv.y));
	ALBEDO = c + vec3(0.01, 0.012, 0.03);
}
