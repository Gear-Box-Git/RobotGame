shader_type spatial;
render_mode shadows_disabled;
// Brown water racing along +X, streaked with foam.
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float speed = 12.0;
uniform vec3 deep : source_color = vec3(0.10, 0.17, 0.17);
uniform vec3 shallow : source_color = vec3(0.27, 0.36, 0.33);
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz - vec2(TIME * speed, 0.0);
	float big = texture(clouds, p * vec2(0.02, 0.05)).r;
	float small = texture(grain, p * vec2(0.05, 0.16) + big * 0.3).r;
	float side = texture(clouds, p * vec2(0.05, 0.09) + vec2(0.0, 0.03)).r;
	vec3 n = normalize(vec3((small - 0.5) * 0.5, 1.0, (big - side) * 0.9));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float foam = smoothstep(0.54, 0.72, small * 0.7 + big * 0.42);
	ALBEDO = mix(mix(deep, shallow, big), vec3(0.78, 0.82, 0.80), foam);
	ROUGHNESS = mix(0.12, 0.8, foam);
	SPECULAR = 0.6;
}
