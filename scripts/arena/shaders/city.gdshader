shader_type spatial;
render_mode unshaded, shadows_disabled;
// Towers with lit windows. INSTANCE_CUSTOM.x is a seed, COLOR the edge light.
varying vec3 wpos;
varying vec3 wn;
varying flat float seed;
varying flat vec3 tint;
varying float top;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	seed = INSTANCE_CUSTOM.x;
	tint = COLOR.rgb;
	top = VERTEX.y;
}

void fragment() {
	vec2 uv = vec2(abs(wn.x) > 0.5 ? wpos.z : wpos.x, wpos.y) / vec2(1.7, 2.3);
	vec2 id = floor(uv) + floor(seed * 971.0);
	vec2 f = fract(uv);
	vec2 px = fwidth(uv);
	float r = hash(id);
	float lit = step(0.66 - 0.25 * hash(vec2(id.y, seed)), r);
	float shape = smoothstep(0.12, 0.2, f.x) * smoothstep(0.88, 0.8, f.x) * smoothstep(0.25, 0.3, f.y) * smoothstep(0.8, 0.75, f.y);
	shape = mix(shape, 0.33, clamp(max(px.x, px.y) * 1.2 - 0.3, 0.0, 1.0));
	vec3 warm = mix(vec3(1.0, 0.62, 0.28), vec3(0.45, 0.75, 1.0), step(0.72, hash(id + 3.0)));
	vec3 c = vec3(0.012, 0.014, 0.030) + warm * lit * shape * (0.25 + 0.55 * hash(id + 9.0));
	c += tint * smoothstep(0.492, 0.496, top) * 1.8;
	c = mix(c, vec3(0.012, 0.014, 0.03), step(0.5, abs(wn.y)));
	float haze = clamp(length(wpos.xz) / 380.0, 0.0, 0.85) * smoothstep(110.0, 0.0, wpos.y);
	ALBEDO = mix(c, mix(vec3(0.05, 0.14, 0.30), vec3(0.34, 0.05, 0.28), 0.5 + 0.5 * normalize(wpos.xz).x), haze);
}
