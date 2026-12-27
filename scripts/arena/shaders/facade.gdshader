shader_type spatial;
// House front: rows of windows, some of them lit. UV is metres from the corner of the face, UV2 its size,
// COLOR.a a seed per face. Roofs and undersides stay plain.

uniform sampler2D clouds : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec2 window = vec2(2.4, 3.2);
uniform float lit = 0.3;
uniform vec3 warm : source_color = vec3(1.0, 0.70, 0.36);
uniform vec3 cold : source_color = vec3(0.55, 0.78, 1.0);

varying float upright;

void vertex() {
	upright = 1.0 - abs(normalize(mat3(MODEL_MATRIX) * NORMAL).y);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	// Whole numbers, because the smallest error in here would flip windows from pixel to pixel.
	float seed = floor(COLOR.a * 255.0 + 0.5);
	vec2 offset = vec2(seed * 3.0, mod(seed * 7.0, 64.0));
	float cloud = texture(clouds, UV * 0.05 + offset * 0.137).r;
	float fine = texture(grain, UV * 0.3 + offset * 0.137).r;
	vec3 wall = COLOR.rgb * (0.72 + 0.35 * cloud + 0.16 * fine);
	vec2 count = max(floor(UV2 / window), vec2(1.0));
	vec2 cell = UV2 / count;
	vec2 id = floor(UV / cell);
	vec2 p = fract(UV / cell);
	vec2 px = max(fwidth(UV / cell), vec2(0.001));
	vec2 low = smoothstep(vec2(0.2, 0.26) - px, vec2(0.2, 0.26) + px, p);
	vec2 high = 1.0 - smoothstep(vec2(0.8, 0.84) - px, vec2(0.8, 0.84) + px, p);
	float glass = low.x * low.y * high.x * high.y * step(0.5, upright);
	// Far away the windows blur into an even tone instead of flickering.
	glass = mix(glass, 0.35 * step(0.5, upright), smoothstep(0.35, 0.9, max(px.x, px.y)));
	float h = hash(id + offset);
	float on = step(1.0 - lit, h);
	vec3 light = mix(warm, cold, step(0.8, hash(id * 1.7 + offset))) * (0.45 + 0.8 * hash(id * 2.3 + offset));
	// Sills catch the dirt that runs down the wall.
	wall *= 1.0 - 0.25 * upright * smoothstep(0.26, 0.0, p.y) * fine;
	ALBEDO = mix(wall, vec3(0.03, 0.04, 0.055), glass);
	EMISSION = light * glass * on * 1.1;
	ROUGHNESS = mix(0.9, 0.12, glass);
	SPECULAR = mix(0.25, 0.7, glass);
}
