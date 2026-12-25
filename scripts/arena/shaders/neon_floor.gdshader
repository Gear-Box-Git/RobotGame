shader_type spatial;
// Wet black floor with a luminous grid. Partly see-through so the mirrored lights below show.
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float opacity = 0.74;
uniform vec3 line_a : source_color = vec3(0.0, 0.75, 1.0);
uniform vec3 line_b : source_color = vec3(1.0, 0.08, 0.65);
uniform float extent = 32.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	vec2 g = p / 4.0;
	vec2 px = fwidth(g);
	vec2 d = abs(fract(g) - 0.5);
	d = 0.5 - d;
	vec2 thin = (1.0 - smoothstep(vec2(0.006), vec2(0.006) + px * 1.2, d)) * min(vec2(1.0), 0.012 / px);
	vec2 halo = exp(-d * 26.0) * 0.16;
	float line = max(thin.x, thin.y) + halo.x + halo.y;
	vec3 tint = mix(line_a, line_b, smoothstep(-0.7, 0.7, (p.x + p.y) / extent));
	float puddle = smoothstep(0.42, 0.60, texture(clouds, p * 0.035).r * 0.7 + texture(clouds, p * 0.11).r * 0.3);
	float fine = texture(grain, p * 0.3).r;
	float ring = length(p);
	float wave = exp(-pow(fract(ring / 40.0 - TIME * 0.11) * 40.0 - 20.0, 2.0) * 0.12);
	vec2 tile = fract(p / 2.0);
	vec2 td = min(tile, 1.0 - tile);
	float joint = 1.0 - smoothstep(0.004, 0.012, min(td.x, td.y));
	ALBEDO = vec3(0.085, 0.095, 0.15) * (0.7 + 0.6 * fine) * (1.0 - joint * 0.6);
	ROUGHNESS = mix(0.45, 0.2, puddle);
	METALLIC = 0.2;
	SPECULAR = 0.7;
	EMISSION = tint * line * (0.55 + 1.1 * wave);
	ALPHA = mix(opacity + 0.12, opacity - 0.14, puddle);
}
