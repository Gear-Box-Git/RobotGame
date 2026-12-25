shader_type sky;
// Heavy evening clouds with a strip of light left at the horizon.
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform vec3 sun_dir = vec3(0.0, 0.2, -1.0);

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = max(d.y, 0.0);
	float toward = pow(max(dot(normalize(vec3(d.x, 0.0, d.z) + 0.0001), normalize(vec3(sun_dir.x, 0.0, sun_dir.z))), 0.0), 2.0);
	vec3 low = mix(vec3(0.42, 0.46, 0.50), vec3(1.15, 0.72, 0.38), toward);
	vec2 uv = d.xz / (h + 0.16);
	float a = texture(clouds, uv * 0.045).r;
	float m = a * 0.6 + texture(clouds, uv * 0.15 + a * 0.12).r * 0.4;
	vec3 cloud = mix(vec3(0.17, 0.20, 0.24), vec3(0.50, 0.53, 0.56), smoothstep(0.32, 0.68, m));
	cloud += vec3(0.35, 0.17, 0.05) * toward * smoothstep(0.45, 0.1, h) * smoothstep(0.4, 0.65, m);
	COLOR = mix(low, cloud, smoothstep(0.02, 0.17, h));
}
