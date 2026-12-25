shader_type sky;
// Polar night with northern lights.
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = max(d.y, 0.0);
	vec3 c = mix(vec3(0.16, 0.30, 0.42), vec3(0.035, 0.075, 0.17), smoothstep(0.0, 0.35, h));
	c = mix(c, vec3(0.010, 0.018, 0.055), smoothstep(0.25, 0.9, h));
	vec3 g = d * 170.0;
	c += vec3(0.85, 0.93, 1.0) * step(0.9965, hash(floor(g))) * smoothstep(0.38, 0.0, length(fract(g) - 0.5)) * 1.3 * smoothstep(0.08, 0.35, h);
	// Curtains: a few layers of the same wavy line, each a little higher.
	vec3 light = vec3(0.0);
	for (int i = 0; i < 14; i++) {
		float t = float(i) / 14.0;
		vec2 p = d.xz / (h + 0.12) * (0.55 + t * 0.35);
		float wave = texture(clouds, p * vec2(0.055, 0.035) + vec2(0.13, 0.4)).r;
		float line = smoothstep(0.05, 0.0, abs(wave - 0.5)) + smoothstep(0.035, 0.0, abs(wave - 0.36)) * 0.7;
		float ray = 0.5 + 0.8 * texture(clouds, vec2(wave * 1.5 + p.x * 0.22, 0.5)).r;
		light += mix(vec3(0.10, 0.95, 0.50), vec3(0.45, 0.20, 0.85), t) * line * ray * (1.0 - t);
	}
	COLOR = c + light * 0.24 * smoothstep(0.03, 0.22, h);
}
