shader_type spatial;
// One shader for every robot part; see part_mesh_kit.gd for the vertex layout.

uniform vec3 main_color : source_color = vec3(0.8, 0.2, 0.1);
uniform vec3 trim_color : source_color = vec3(0.9, 0.7, 0.1);
// 0 intact, 1 wrecked.
uniform float damage : hint_range(0.0, 1.0) = 0.0;
// R broad blotches, G fine speckle.
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;

varying vec3 tint;
// metallic, roughness, emission, paint slot
varying flat vec4 props;

void vertex() {
	vec3 own = pow(COLOR.rgb, vec3(2.2));
	props = vec4(floor(UV2.x) / 16.0, fract(UV2.x), mod(UV2.y, 16.0), floor(UV2.y / 16.0));
	tint = props.a > 1.5 ? main_color : (props.a > 0.5 ? trim_color : own);
}

void fragment() {
	vec2 noise = texture(grime, UV * 1.7).rg;
	float fine = texture(grime, UV * 2.6 + 0.37).g;
	float painted = step(0.5, props.a);
	float edge = COLOR.a;
	vec3 color = tint * (0.86 + 0.28 * noise.r);
	float metal = props.r;
	float rough = clamp(props.g + (noise.r - 0.5) * 0.25, 0.08, 1.0);

	// Bevels catch the light; their paint is chipped to primer and steel in places.
	color = mix(color, color * 1.25 + 0.02, edge * (1.0 - step(0.9, props.g)));
	float chip = painted * edge * smoothstep(0.67 - 0.25 * damage, 0.72 - 0.25 * damage, fine);
	color = mix(color, vec3(0.38, 0.39, 0.41), chip);
	metal = mix(metal, 0.6, chip);

	float soot = damage * smoothstep(0.80 - damage * 0.5, 1.0 - damage * 0.45, noise.r * 0.7 + noise.g * 0.3);
	soot = clamp(soot + damage * damage * 0.4, 0.0, 0.93);
	color = mix(color, vec3(0.012, 0.010, 0.009), soot);
	rough = mix(rough, 0.95, soot);

	// Lights stutter once a part is badly hurt.
	float beat = fract(sin(floor(TIME * 11.0)) * 43758.5);
	float power = damage < 0.6 ? 1.0 - damage * 0.5 : 0.15 + 0.6 * step(0.45, beat);
	float glow = props.b;
	float ember = smoothstep(0.035, 0.0, abs(noise.r - 0.5)) * smoothstep(0.55, 1.0, damage) * smoothstep(0.5, 0.62, noise.g);

	ALBEDO = color;
	METALLIC = metal * (1.0 - soot);
	ROUGHNESS = rough;
	SPECULAR = 0.5;
	EMISSION = tint * glow * power + vec3(1.0, 0.22, 0.03) * ember * 1.3 * (0.7 + 0.3 * sin(TIME * 3.0 + UV.x * 20.0));
}
