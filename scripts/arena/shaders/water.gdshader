shader_type spatial;
render_mode shadows_disabled;
// Black water under the ice.
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz * 0.12;
	float e = 0.04;
	vec2 a = p + vec2(TIME * 0.02, TIME * 0.013);
	vec2 b = p * 2.3 - vec2(TIME * 0.03, 0.0);
	float h = texture(clouds, a).r + texture(clouds, b).r * 0.4;
	float hx = texture(clouds, a + vec2(e, 0.0)).r + texture(clouds, b + vec2(e, 0.0)).r * 0.4;
	float hz = texture(clouds, a + vec2(0.0, e)).r + texture(clouds, b + vec2(0.0, e)).r * 0.4;
	vec3 n = normalize(vec3((h - hx) * 0.35, 1.0, (h - hz) * 0.35));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = vec3(0.005, 0.025, 0.045);
	EMISSION = vec3(0.0, 0.018, 0.032);
	ROUGHNESS = 0.08;
	SPECULAR = 0.7;
}
