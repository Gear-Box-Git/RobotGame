shader_type spatial;
render_mode unshaded;
// Light strips and lamps. `level` lets one material blink.
uniform float energy = 2.0;
uniform float level = 1.0;
uniform float pulse = 0.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float wave = 1.0 - pulse * 0.5 * (1.0 - sin(TIME * 4.0 - length(wpos.xz) * 0.7));
	ALBEDO = COLOR.rgb * energy * level * wave;
}
