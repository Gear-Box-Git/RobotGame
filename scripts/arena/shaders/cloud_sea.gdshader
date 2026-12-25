shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
// The top of a cloud layer, lit from the side by a low sun.
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform vec3 sun_dir = vec3(0.0, 0.12, -1.0);
varying vec3 wpos;

float height(vec2 p) {
	vec2 drift = vec2(TIME * 0.0006, 0.0);
	return textureLod(clouds, p * 0.0042 + drift, 0.0).r * 0.62 + textureLod(clouds, p * 0.0145 - drift, 0.0).r * 0.38;
}

void vertex() {
	vec2 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	VERTEX.y += (height(p) - 0.5) * 42.0;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float e = 5.0;
	float h = height(p) + texture(clouds, p * 0.035).r * 0.06;
	vec2 slope = vec2(height(p + vec2(e, 0.0)) - height(p - vec2(e, 0.0)), height(p + vec2(0.0, e)) - height(p - vec2(0.0, e)));
	vec3 n = normalize(vec3(-slope.x * 4.5, 1.0, -slope.y * 4.5));
	vec3 s = normalize(sun_dir);
	float lit = clamp(dot(n, normalize(vec3(s.x, 0.35, s.z))) * 1.1, 0.0, 1.0);
	vec3 c = mix(vec3(0.36, 0.27, 0.50), vec3(1.10, 0.66, 0.52), smoothstep(0.1, 1.0, lit));
	c = mix(c * vec3(0.62, 0.60, 0.80), c, smoothstep(0.30, 0.62, h));
	// Melt into the colour of the horizon.
	vec3 away = normalize(vec3(p.x, 0.0, p.y));
	float toward = max(dot(away, normalize(vec3(s.x, 0.0, s.z))), 0.0);
	vec3 horizon = mix(vec3(0.72, 0.36, 0.42), vec3(1.30, 0.62, 0.26), toward);
	ALBEDO = mix(c, horizon, smoothstep(150.0, 620.0, length(p)));
}
