shader_type spatial;
render_mode unshaded;
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform vec2 flow = vec2(0.02, 0.0);
uniform float heat = 1.0;

void fragment() {
	float a = texture(clouds, UV * 0.09 + flow * TIME).r;
	float b = texture(clouds, UV.yx * 0.17 - flow.yx * TIME * 1.4 + 0.3).r;
	float t = clamp((a * b * 4.0 - 0.45) * heat, 0.0, 1.0);
	ALBEDO = mix(vec3(0.75, 0.10, 0.01), vec3(3.2, 1.35, 0.32), t * t);
}
