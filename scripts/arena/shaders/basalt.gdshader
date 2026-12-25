shader_type spatial;
// Cooled lava: dark stone with a net of cracks. The cracks below `glow_below` light up with `heat`,
// which shows how far the next flood will reach. World triplanar like rock.gdshader.

uniform sampler2D clouds : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 stone : source_color = vec3(0.14, 0.135, 0.145);
uniform vec3 ash : source_color = vec3(0.27, 0.25, 0.25);
uniform vec3 rust : source_color = vec3(0.29, 0.19, 0.15);
uniform float heat = 0.0;
uniform float glow_below = -100.0;

varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

// Distance to the nearest edge between random cells.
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
	vec3 n = normalize(wnormal);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 p = wpos;
	float big = texture(clouds, p.xz * 0.015).r;
	float mid = texture(clouds, p.xz * 0.09).r * w.y + texture(clouds, p.xy * 0.09).r * w.z + texture(clouds, p.zy * 0.09).r * w.x;
	float fine = texture(grain, p.xz * 0.24).r * w.y + texture(grain, p.xy * 0.24).r * w.z + texture(grain, p.zy * 0.24).r * w.x;
	float level = smoothstep(0.75, 0.95, n.y);

	vec3 col = stone * (0.55 + 0.9 * mid) * mix(0.75, 1.15, smoothstep(0.25, 0.6, fine));
	// Columns on the cliffs.
	float column = texture(grain, vec2((p.x + p.z) * 0.13, p.y * 0.012)).r;
	col *= mix(1.0, 0.65 + 0.7 * column, 1.0 - level);
	col = mix(col, rust * (0.6 + 0.6 * fine), smoothstep(0.55, 0.75, mid) * 0.45);
	col = mix(col, ash * (0.75 + 0.4 * fine), level * smoothstep(0.42, 0.7, big * 0.6 + mid * 0.4) * 0.6);

	vec2 bend = vec2(texture(clouds, p.xz * 0.05).r, texture(clouds, p.zx * 0.05 + 0.4).r) * 1.0;
	float gap = cracks(p.xz * 0.34 + bend);
	float px = fwidth(gap);
	float line = (1.0 - smoothstep(0.015, 0.06 + px, gap)) * level;
	float halo = (1.0 - smoothstep(0.0, 0.32, gap)) * level;
	float low = 1.0 - smoothstep(glow_below - 0.25, glow_below + 0.05, p.y);
	col *= 1.0 - line * 0.75;
	float flicker = 0.8 + 0.2 * sin(TIME * 2.3 + p.x * 0.7 + p.z * 0.5);
	float hot = low * heat * flicker;
	ALBEDO = col * COLOR.rgb;
	EMISSION = (vec3(2.6, 0.75, 0.10) * line + vec3(0.65, 0.09, 0.01) * halo * halo) * hot;
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;

	vec2 tx = texture(bumps, p.zy * 0.24).xy * 2.0 - 1.0;
	vec2 ty = texture(bumps, p.xz * 0.24).xy * 2.0 - 1.0;
	vec2 tz = texture(bumps, p.xy * 0.24).xy * 2.0 - 1.0;
	float strength = mix(0.85, 0.40, level);
	vec3 bent = n + strength * (vec3(0.0, tx.y, tx.x) * w.x + vec3(ty.x, 0.0, ty.y) * w.y + vec3(tz.x, tz.y, 0.0) * w.z);
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
}
