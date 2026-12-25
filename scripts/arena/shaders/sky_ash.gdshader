shader_type sky;
// Smoke over a volcano, lit red from below.
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = max(d.y, 0.0);
	vec3 c = mix(vec3(0.80, 0.36, 0.18), vec3(0.30, 0.18, 0.18), smoothstep(0.0, 0.35, h));
	c = mix(c, vec3(0.12, 0.10, 0.13), smoothstep(0.25, 0.9, h));
	vec2 uv = d.xz / (h + 0.25);
	float a = texture(clouds, uv * 0.07).r;
	float m = a * 0.6 + texture(clouds, uv * 0.19 + a * 0.15).r * 0.4;
	vec3 smoke = mix(vec3(0.10, 0.08, 0.09), vec3(0.70, 0.28, 0.13), smoothstep(0.62, 0.38, m) * smoothstep(0.7, 0.05, h));
	COLOR = mix(c, smoke, smoothstep(0.35, 0.6, m) * smoothstep(0.0, 0.12, h) * 0.85);
}
