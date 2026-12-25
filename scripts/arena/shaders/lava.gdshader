shader_type spatial;
render_mode unshaded, shadows_disabled;
// Lava seen from above: dark crust plates drifting on a bright melt. `fall` turns it into a
// curtain running down along UV.y.
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float fall = 0.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = mix(wpos.xz * 0.06, vec2(UV.x * 0.09, UV.y * 0.025 - TIME * 0.10), fall);
	vec2 drift = vec2(TIME * 0.006, TIME * 0.004) * (1.0 - fall);
	vec2 warp = vec2(texture(clouds, p * 0.7 + drift).r, texture(clouds, p.yx * 0.7 - drift + 0.37).r) - 0.5;
	float a = texture(clouds, p + warp * 0.55 + drift * 1.5).r;
	float b = texture(grain, p * 1.9 - warp * 0.4 - drift).r;
	float vein = 1.0 - smoothstep(0.0, 0.13, abs(a - 0.5));
	float melt = clamp(vein * 0.85 + smoothstep(0.52, 0.75, b) * 0.35 + fall * 0.35, 0.0, 1.0);
	vec3 crust = mix(vec3(0.13, 0.02, 0.008), vec3(0.55, 0.06, 0.01), smoothstep(0.3, 0.6, b));
	vec3 c = mix(crust, vec3(1.5, 0.30, 0.03), smoothstep(0.1, 0.55, melt));
	ALBEDO = mix(c, vec3(3.0, 1.35, 0.30), smoothstep(0.6, 1.0, melt));
}
