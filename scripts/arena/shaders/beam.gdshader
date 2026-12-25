shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Fake light shaft for a cone or a wall of light; UV.y runs from the lamp to the far end.
uniform vec3 color : source_color = vec3(1.0);
uniform float strength = 0.25;
uniform float rim = 1.5;
uniform float bars = 0.0;

void fragment() {
	float facing = rim > 0.0 ? pow(abs(dot(normalize(NORMAL), normalize(VIEW))), rim) : 1.0;
	float fall = pow(1.0 - UV.y, 1.6);
	float pattern = bars > 0.0 ? 0.55 + 0.45 * sin((UV.y * bars - TIME * 0.6) * 6.283) : 1.0;
	ALBEDO = color * strength * facing * fall * pattern;
}
