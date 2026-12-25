shader_type spatial;
render_mode unshaded;
// Tall factory windows with a dusty dusk glow behind small panes.
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform vec3 low : source_color = vec3(0.95, 0.45, 0.18);
uniform vec3 high : source_color = vec3(0.22, 0.30, 0.42);

void fragment() {
	vec2 pane = UV / vec2(0.8, 1.0);
	vec2 px = fwidth(pane);
	vec2 d = abs(fract(pane) - 0.5);
	float bars = max(smoothstep(0.44 - px.x, 0.44 + px.x, d.x), smoothstep(0.45 - px.y, 0.45 + px.y, d.y));
	float id = fract(sin(dot(floor(pane) + COLOR.a * 50.0, vec2(12.99, 78.23))) * 43758.5);
	float haze = texture(clouds, UV * 0.03 + COLOR.a).r;
	vec3 c = mix(low, high, clamp(UV.y / UV2.y + haze - 0.5, 0.0, 1.0)) * (0.55 + 0.4 * id);
	c *= id > 0.93 ? 0.15 : 1.0;
	ALBEDO = c * (1.0 - bars * 0.92) * 0.8;
}
