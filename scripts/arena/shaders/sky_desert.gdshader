shader_type sky;
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform vec3 sun_dir = vec3(0.0, 0.7, -1.0);

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = max(d.y, 0.0);
	vec3 c = mix(vec3(0.86, 0.74, 0.60), vec3(0.34, 0.56, 0.78), smoothstep(0.0, 0.30, h));
	c = mix(c, vec3(0.10, 0.26, 0.55), smoothstep(0.2, 0.95, h));
	vec2 uv = d.xz / (h + 0.18);
	float m = texture(clouds, uv * 0.06).r * 0.65 + texture(clouds, uv * 0.21 + 0.4).r * 0.35;
	c = mix(c, vec3(1.0, 0.95, 0.88), smoothstep(0.52, 0.80, m) * smoothstep(0.02, 0.22, h) * 0.75);
	float angle = max(dot(d, normalize(sun_dir)), 0.0);
	c += vec3(1.0, 0.85, 0.6) * (pow(angle, 40.0) * 0.25 + smoothstep(0.9994, 0.9997, angle) * 5.0);
	COLOR = c;
}
