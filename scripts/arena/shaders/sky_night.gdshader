shader_type sky;
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	if (h < -0.02) {
		COLOR = vec3(0.004, 0.004, 0.010);
	} else {
		float side = 0.5 + 0.5 * d.x;
		vec3 low = mix(vec3(0.05, 0.16, 0.34), vec3(0.42, 0.06, 0.34), side);
		vec3 c = mix(low, vec3(0.030, 0.020, 0.085), smoothstep(0.0, 0.38, h));
		c = mix(c, vec3(0.006, 0.008, 0.030), smoothstep(0.3, 0.9, h));
		vec2 uv = d.xz / (h + 0.2);
		float m = texture(clouds, uv * 0.05).r * 0.6 + texture(clouds, uv * 0.17).r * 0.4;
		c += low * smoothstep(0.45, 0.8, m) * 0.35 * smoothstep(0.7, 0.1, h);
		vec3 g = d * 160.0;
		vec3 cell = floor(g);
		float star = hash(cell);
		float r = length(fract(g) - 0.5);
		c += vec3(0.8, 0.9, 1.0) * step(0.9965, star) * smoothstep(0.38, 0.0, r) * 1.4 * smoothstep(0.12, 0.45, h) * (1.0 - smoothstep(0.45, 0.6, m));
		COLOR = c;
	}
}
