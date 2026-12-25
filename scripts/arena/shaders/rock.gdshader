shader_type spatial;
// Layered desert stone: strata by height on steep faces, sand on flat ones. World triplanar.

uniform sampler2D clouds : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 sand : source_color = vec3(0.72, 0.47, 0.29);
uniform vec3 sand_dark : source_color = vec3(0.55, 0.32, 0.19);
uniform vec3 rock_a : source_color = vec3(0.60, 0.29, 0.17);
uniform vec3 rock_b : source_color = vec3(0.76, 0.47, 0.30);
uniform vec3 rock_c : source_color = vec3(0.36, 0.17, 0.13);
uniform float sand_level = 1.0;

varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 n = normalize(wnormal);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 p = wpos;
	float big = texture(clouds, p.xz * 0.013).r;
	float mid = texture(clouds, p.xz * 0.09).r * w.y + texture(clouds, p.xy * 0.09).r * w.z + texture(clouds, p.zy * 0.09).r * w.x;
	float fine = texture(grain, p.xz * 0.24).r * w.y + texture(grain, p.xy * 0.24).r * w.z + texture(grain, p.zy * 0.24).r * w.x;

	float h = p.y + (big - 0.5) * 5.0 + (mid - 0.5) * 1.6;
	float band = texture(clouds, vec2(h * 0.055, 0.31)).r;
	float thin = texture(grain, vec2(h * 0.11, 0.77)).r;
	vec3 rock = mix(rock_a, rock_b, smoothstep(0.35, 0.7, band));
	rock = mix(rock, rock_c, smoothstep(0.52, 0.72, thin) * 0.65);
	rock *= 0.72 + 0.5 * mid;
	rock *= mix(0.78, 1.06, smoothstep(0.25, 0.55, fine));

	vec3 ground = mix(sand_dark, sand, smoothstep(0.3, 0.7, mid * 0.6 + big * 0.4));
	ground *= 0.90 + 0.20 * fine;
	// Gravel and dried cracks.
	float pebble = texture(grain, p.xz * 0.9 + 0.5).r;
	ground = mix(ground, rock_c * 1.4, smoothstep(0.60, 0.68, pebble) * smoothstep(0.42, 0.62, mid) * 0.55);
	float flat_amount = smoothstep(0.72, 0.9, n.y + (fine - 0.5) * 0.25) * sand_level;
	vec3 col = mix(rock, ground, flat_amount);
	ALBEDO = col * COLOR.rgb;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;

	vec2 tx = texture(bumps, p.zy * 0.24).xy * 2.0 - 1.0;
	vec2 ty = texture(bumps, p.xz * 0.24).xy * 2.0 - 1.0;
	vec2 tz = texture(bumps, p.xy * 0.24).xy * 2.0 - 1.0;
	float strength = mix(0.75, 0.30, flat_amount);
	vec3 bent = n + strength * (vec3(0.0, tx.y, tx.x) * w.x + vec3(ty.x, 0.0, ty.y) * w.y + vec3(tz.x, tz.y, 0.0) * w.z);
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
}
