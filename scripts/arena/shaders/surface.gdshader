shader_type spatial;
// Machined plates. UV is metres from the face corner, UV2 the face size in metres,
// so seams, bolts and worn edges line up with the geometry. COLOR.a is a per-face seed.

uniform sampler2D clouds : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec2 panel = vec2(0.0);
uniform float seam = 0.013;
uniform float bolts = 0.0;
uniform float bevel = 0.05;
uniform float metallic = 0.6;
uniform float roughness = 0.55;
uniform float wear = 0.5;
uniform float grime = 0.5;
uniform vec3 wear_color : source_color = vec3(0.62, 0.62, 0.64);
uniform vec3 grime_color : source_color = vec3(0.05, 0.04, 0.035);
uniform float stripe = 0.0;
uniform vec3 stripe_color : source_color = vec3(0.03, 0.03, 0.035);
// Darkens faces near this height, a cheap stand-in for contact shading. Negative turns it off.
uniform float ground_shade = 0.0;
uniform float tread = 0.0;

varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	vec2 size = UV2;
	vec2 offset = vec2(COLOR.a * 37.0, COLOR.a * 91.0);
	float cloud = texture(clouds, uv * 0.045 + offset).r;
	float cloud2 = texture(clouds, uv.yx * 0.19 + offset).r;
	float fine = texture(grain, uv * 0.35 + offset).r;
	float px = max(length(fwidth(uv)), 0.0005);
	vec3 base = COLOR.rgb;
	vec2 tilt = vec2(0.0);
	float rough = roughness + (fine - 0.5) * 0.25 + (cloud - 0.5) * 0.3;
	float metal = metallic;

	if (stripe > 0.0) {
		float s = fract((uv.x + uv.y) / stripe);
		float aa = px / stripe * 1.5;
		base = mix(base, stripe_color, smoothstep(0.5 - aa, 0.5, s) * (1.0 - smoothstep(1.0 - aa, 1.0, s)));
	}

	float line = 0.0;
	if (panel.x > 0.0) {
		vec2 count = max(round(size / panel), vec2(1.0));
		vec2 cell = size / count;
		vec2 id = floor(uv / cell);
		vec2 p = uv - id * cell;
		vec2 d = min(p, cell - p);
		float dist = min(d.x, d.y);
		float w = seam + px * 0.7;
		line = (1.0 - smoothstep(w * 0.6, w, dist)) * min(1.0, seam * 1.6 / px);
		base *= 0.88 + 0.24 * hash(id + floor(offset));
		rough += (hash(id + 7.0) - 0.5) * 0.12;
		float near = 1.0 - smoothstep(0.0, seam * 3.0, dist);
		tilt += near * 0.5 * (d.x < d.y ? vec2(sign(p.x - cell.x * 0.5), 0.0) : vec2(0.0, sign(p.y - cell.y * 0.5)));
		if (bolts > 0.0) {
			vec2 q = d - vec2(0.17);
			float r = length(q);
			float radius = 0.05 * bolts;
			float head = (1.0 - smoothstep(radius, radius + px, r)) * smoothstep(0.02, 0.006, px);
			tilt += head * q / radius * 0.8;
			base = mix(base, base * 1.35, head);
			line = max(line, (1.0 - smoothstep(0.0, 0.03, abs(r - radius - 0.012))) * 0.5 * smoothstep(0.02, 0.006, px));
		}
	}

	if (tread > 0.0) {
		// Raised diamond plate.
		vec2 g = uv / 0.22;
		vec2 id = floor(g);
		vec2 f = fract(g) - 0.5;
		float flip = mod(id.x + id.y, 2.0) * 2.0 - 1.0;
		vec2 r = vec2(f.x + f.y * flip, f.y - f.x * flip) * 0.707;
		float fade = smoothstep(0.03, 0.008, px) * tread;
		float m = 1.0 - smoothstep(0.7, 1.0, length(r / vec2(0.36, 0.11)));
		base *= 1.0 + m * 0.45 * fade - 0.08 * fade;
		tilt += m * fade * r * 2.0;
	}

	vec2 e = min(uv, size - uv);
	float edge = min(e.x, e.y);
	if (bevel > 0.0) {
		float b = 1.0 - smoothstep(0.0, bevel, edge);
		tilt += b * 0.8 * (e.x < e.y ? vec2(-sign(size.x * 0.5 - uv.x), 0.0) : vec2(0.0, -sign(size.y * 0.5 - uv.y)));
		float chipped = smoothstep(0.35, 0.75, fine * 0.6 + cloud2 * 0.6 + (1.0 - smoothstep(0.0, bevel * 2.2, edge)) * 0.45 - 0.25);
		chipped *= 1.0 - smoothstep(bevel, bevel * 3.0, edge);
		base = mix(base, wear_color, chipped * wear);
		metal = mix(metal, 0.8, chipped * wear);
	}

	float scratches = smoothstep(0.62, 0.8, texture(grain, vec2(uv.x * 0.9 + uv.y * 0.15, uv.y * 0.07) + offset).r);
	base = mix(base, wear_color, scratches * wear * 0.22);
	float dirt = smoothstep(0.35, 0.75, cloud * 0.7 + cloud2 * 0.45);
	base = mix(base, grime_color, dirt * grime * 0.6);
	rough += dirt * grime * 0.2;
	base *= 1.0 - line * 0.78;
	base *= 0.93 + fine * 0.14;

	float vertical = 1.0 - abs(wnormal.y);
	float low = 1.0 - smoothstep(0.0, 1.3, wpos.y - ground_shade);
	base *= 1.0 - 0.5 * low * low * step(0.5, vertical) * step(0.0, ground_shade);

	ALBEDO = base;
	ROUGHNESS = clamp(rough, 0.12, 1.0);
	METALLIC = metal;
	SPECULAR = 0.5;
	NORMAL = normalize(NORMAL + TANGENT * tilt.x + BINORMAL * tilt.y);
}
