shader_type spatial;
// Lake ice. `stress` runs from 0 to 1 before a slab gives way: red light wells up along its cracks.

uniform sampler2D clouds : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 deep : source_color = vec3(0.09, 0.22, 0.30);
uniform vec3 pale : source_color = vec3(0.46, 0.63, 0.70);
uniform vec3 snow : source_color = vec3(0.86, 0.91, 0.97);
uniform float snow_amount = 0.35;
uniform float stress = 0.0;

varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	// Slabs move, so the pattern hangs on where they rest.
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wpos.y = VERTEX.y;
	wnormal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

float cracks(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	float first = 8.0;
	float second = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			float d = length(o + hash2(cell + o) - f);
			if (d < first) {
				second = first;
				first = d;
			} else if (d < second) {
				second = d;
			}
		}
	}
	return second - first;
}

void fragment() {
	vec3 p = wpos;
	float level = smoothstep(0.6, 0.9, wnormal.y);
	float big = texture(clouds, p.xz * 0.03).r;
	float mid = texture(clouds, p.xz * 0.12 + 0.3).r;
	float fine = texture(grain, p.xz * 0.3).r;
	vec3 side = mix(deep * 1.3, pale, smoothstep(-0.9, 0.0, p.y)) * (0.8 + 0.4 * texture(grain, vec2((p.x + p.z) * 0.3, p.y * 0.1)).r);
	vec3 top = mix(deep, pale, smoothstep(0.3, 0.75, big * 0.6 + mid * 0.4) * 0.75);
	float px = length(fwidth(p.xz)) * 0.3;
	float wide = cracks(p.xz * 0.30 + mid * 0.3);
	float thin = cracks(p.xz * 0.85 + 7.0 + mid * 0.5);
	float vein = (1.0 - smoothstep(0.0, 0.05 + px, wide)) * 0.7 + (1.0 - smoothstep(0.0, 0.035 + px, thin)) * 0.3;
	top = mix(top, vec3(0.80, 0.92, 1.0), vein * 0.6);
	float drift = smoothstep(0.62 - snow_amount * 0.4, 0.78 - snow_amount * 0.4, mid * 0.55 + big * 0.35 + fine * 0.12);
	top = mix(top, snow * (0.9 + 0.12 * fine), drift);
	ALBEDO = mix(side, top, level) * COLOR.rgb;
	float glow = 1.0 - smoothstep(0.0, 0.10, wide);
	float halo = 1.0 - smoothstep(0.0, 0.5, wide);
	EMISSION = (vec3(3.0, 0.35, 0.12) * glow + vec3(0.85, 0.06, 0.03) * halo) * stress * level + side * (1.0 - level) * 0.25;
	ROUGHNESS = mix(mix(0.16, 0.35, fine), 0.9, max(drift, 1.0 - level));
	SPECULAR = 0.6;
}
