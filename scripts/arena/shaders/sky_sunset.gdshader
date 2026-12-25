shader_type sky;
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform vec3 sun_dir = vec3(0.0, 0.12, -1.0);

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 s = normalize(sun_dir);
	float h = d.y;
	float toward = max(dot(normalize(vec3(d.x, 0.001, d.z)), normalize(vec3(s.x, 0.0, s.z))), 0.0);
	vec3 zenith = vec3(0.055, 0.085, 0.26);
	vec3 middle = mix(vec3(0.36, 0.20, 0.42), vec3(0.85, 0.34, 0.27), toward);
	vec3 low = mix(vec3(0.72, 0.36, 0.42), vec3(1.30, 0.62, 0.26), toward);
	vec3 c = mix(low, middle, smoothstep(0.0, 0.24, h));
	c = mix(c, zenith, smoothstep(0.12, 0.8, h));
	float angle = max(dot(d, s), 0.0);
	c += vec3(1.0, 0.45, 0.15) * (pow(angle, 24.0) * 0.45 + pow(angle, 260.0) * 0.9);
	if (h > 0.01) {
		vec2 uv = d.xz / (h + 0.12);
		float big = texture(clouds, uv * vec2(0.035, 0.085) + 0.17).r;
		float small = texture(clouds, uv * vec2(0.11, 0.30)).r;
		float m = smoothstep(0.50, 0.78, big * 0.72 + small * 0.36) * smoothstep(0.01, 0.10, h);
		vec3 lit = mix(vec3(0.62, 0.30, 0.42), vec3(1.7, 0.80, 0.42), pow(toward, 2.0) * (1.0 - h));
		c = mix(c, mix(lit, vec3(0.30, 0.18, 0.36), smoothstep(0.55, 0.8, big)), m * 0.8);
	}
	c += vec3(6.0, 4.0, 2.2) * smoothstep(0.99905, 0.9994, angle);
	COLOR = c;
}
