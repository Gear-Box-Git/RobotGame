class_name FxBatch
extends MultiMeshInstance3D
## Many short-lived quads or meshes in one draw call. Items fade, move and grow, then make
## room for others; at the cap the slot reused longest ago is overwritten.

const BEAM_SHADER := "
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
varying vec4 tint;
varying float taper;
void vertex() {
	tint = COLOR;
	taper = INSTANCE_CUSTOM.y;
	vec3 along = MODEL_MATRIX[1].xyz;
	vec3 at = MODEL_MATRIX[3].xyz + along * VERTEX.y;
	vec3 eye = CAMERA_POSITION_WORLD - at;
	float width = max(INSTANCE_CUSTOM.x, length(eye) * 0.0045);
	vec3 side = cross(normalize(along), normalize(eye));
	at += side / max(length(side), 0.05) * VERTEX.x * width;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	float d = abs(UV.x * 2.0 - 1.0);
	float halo = pow(1.0 - d, 2.5);
	float core = smoothstep(0.32, 0.08, d);
	float fade = mix(1.0, UV.y * UV.y, taper);
	fade *= smoothstep(0.0, 0.04, 1.0 - UV.y);
	ALBEDO = tint.rgb * halo + vec3(core) * (tint.rgb * 0.6 + 0.5);
	ALPHA = tint.a * fade * max(halo, core);
}"
const GLOW_SHADER := "
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
varying vec4 tint;
varying float star;
void vertex() {
	tint = COLOR;
	star = INSTANCE_CUSTOM.y;
	float c = cos(INSTANCE_CUSTOM.x);
	float s = sin(INSTANCE_CUSTOM.x);
	vec2 p = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xy * length(MODEL_MATRIX[0].xyz);
	vec3 centre = (VIEW_MATRIX * MODEL_MATRIX[3]).xyz;
	// Pulled toward the eye so the flash is not cut by the surface it sits on.
	centre *= 1.0 - min(0.3 / max(length(centre), 0.6), 0.5);
	VERTEX = centre + vec3(p, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float glow = pow(max(1.0 - r, 0.0), 2.4);
	float a = atan(p.y, p.x);
	float rays = 0.2 + 0.72 * max(pow(abs(cos(a * 1.5)), 9.0), 0.6 * pow(abs(cos(a * 2.5 + 1.3)), 7.0));
	float spikes = smoothstep(rays, rays * 0.15, r);
	float shape = mix(glow, spikes * 0.9 + glow * 0.5, star);
	ALBEDO = tint.rgb * shape + vec3(pow(shape, 3.0));
	ALPHA = tint.a * clamp(shape, 0.0, 1.0);
}"
const RING_SHADER := "
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
varying vec4 tint;
varying float thickness;
void vertex() {
	tint = COLOR;
	thickness = INSTANCE_CUSTOM.x;
}
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float edge = smoothstep(1.0 - thickness, 0.97, r) * smoothstep(1.0, 0.97, r);
	ALBEDO = tint.rgb;
	ALPHA = tint.a * edge * edge;
}"
const SCORCH_SHADER := "
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D soot : filter_linear_mipmap, repeat_enable;
varying vec4 tint;
varying vec2 spot;
void vertex() {
	tint = COLOR;
	spot = INSTANCE_CUSTOM.xy;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float grain = texture(soot, UV * 0.8 + spot.x).r;
	float streak = texture(soot, vec2(a * 0.9549 + spot.x, r * 0.12)).r;
	float body = smoothstep(0.95, 0.0, r + (streak - 0.5) * 0.42 + (grain - 0.5) * 0.7);
	float hot = tint.r * smoothstep(0.5, 0.0, r + (grain - 0.5) * 0.7);
	ALBEDO = mix(vec3(0.018, 0.016, 0.015), vec3(1.6, 0.42, 0.06), hot);
	ALPHA = clamp(body * 0.8 * tint.a + hot * 0.6, 0.0, 1.0);
}"
const BUBBLE_SHADER := "
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
varying vec4 tint;
varying vec3 local;
varying vec3 struck;
// 0 in the middle of a hexagon, 0.5 on its border.
float hex_edge(vec2 p) {
	vec2 grid = vec2(1.0, 1.7320508);
	vec2 a = mod(p, grid) - grid * 0.5;
	vec2 b = mod(p - grid * 0.5, grid) - grid * 0.5;
	vec2 q = abs(dot(a, a) < dot(b, b) ? a : b);
	return max(q.x, dot(q, grid * 0.5));
}
void vertex() {
	tint = COLOR;
	local = VERTEX;
	struck = INSTANCE_CUSTOM.xyz;
}
void fragment() {
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.6);
	vec3 n = normalize(local);
	vec3 m = abs(n);
	vec2 plane = m.y > m.x && m.y > m.z ? n.xz : (m.x > m.z ? n.zy : n.xy);
	float grid = smoothstep(0.4, 0.5, hex_edge(plane * 6.5));
	float near = length(struck) > 0.1 ? smoothstep(1.1, 0.0, distance(n, struck)) : 0.35;
	ALBEDO = tint.rgb;
	ALPHA = tint.a * clamp(rim * 0.5 + near * (0.16 + grid * 0.7), 0.0, 1.0);
}"

var cap := 0
var live := 0

var _cursor := 0
var _transforms: Array[Transform3D] = []
var _colors := PackedColorArray()
var _customs := PackedColorArray()
var _velocities := PackedVector3Array()
var _growth := PackedFloat32Array()
var _ages := PackedFloat32Array()
var _lives := PackedFloat32Array()
## Share of the life during which the item stays at full strength.
var _hold := 0.0


func _init(shape: Mesh, shader_code: String, count: int, hold := 0.0) -> void:
	var shader := Shader.new()
	shader.code = shader_code
	var look := ShaderMaterial.new()
	look.shader = shader
	material_override = look
	cap = count
	_hold = hold
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = shape
	multimesh.instance_count = count
	multimesh.visible_instance_count = 0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	_transforms.resize(count)
	_colors.resize(count)
	_customs.resize(count)
	_velocities.resize(count)
	_growth.resize(count)
	_ages.resize(count)
	_lives.resize(count)


static func beam_mesh() -> ArrayMesh:
	return _quad(PackedVector3Array([Vector3(-1, 0, 0), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(-1, 1, 0)]))


static func flat_mesh() -> ArrayMesh:
	return _quad(PackedVector3Array([Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]))


static func glow_mesh() -> ArrayMesh:
	return _quad(PackedVector3Array([Vector3(-1, -1, 0), Vector3(1, -1, 0), Vector3(1, 1, 0), Vector3(-1, 1, 0)]))


static func _quad(corners: PackedVector3Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## life 0 shows the item for one frame. `growth` is added to the scale per second, as a
## share of the starting size.
func add(at: Transform3D, color: Color, custom: Color, life: float, velocity := Vector3.ZERO, growth := 0.0) -> void:
	var i := live
	if live < cap:
		live += 1
	else:
		i = _cursor
		_cursor = (_cursor + 1) % cap
	_transforms[i] = at
	_colors[i] = color
	_customs[i] = custom
	_velocities[i] = velocity
	_growth[i] = growth
	_ages[i] = 0.0
	_lives[i] = life
	multimesh.set_instance_transform(i, at)
	multimesh.set_instance_color(i, color)
	multimesh.set_instance_custom_data(i, custom)


func add_beam(from: Vector3, to: Vector3, width: float, color: Color, life: float, taper := 0.0, velocity := Vector3.ZERO) -> void:
	var along := to - from
	if along.length_squared() < 0.0001:
		return
	add(Transform3D(Vector3.RIGHT, along, Vector3.BACK, from), color, Color(width, taper, 0, 0), life, velocity)


func clear() -> void:
	live = 0
	_cursor = 0
	multimesh.visible_instance_count = 0


## Call once per frame before adding this frame's one-frame items.
func step(delta: float) -> void:
	var i := 0
	while i < live:
		_ages[i] += delta
		if _ages[i] >= _lives[i]:
			live -= 1
			if i < live:
				_transforms[i] = _transforms[live]
				_colors[i] = _colors[live]
				_customs[i] = _customs[live]
				_velocities[i] = _velocities[live]
				_growth[i] = _growth[live]
				_ages[i] = _ages[live]
				_lives[i] = _lives[live]
				multimesh.set_instance_custom_data(i, _customs[i])
			continue
		i += 1
	for k in live:
		var t := _ages[k] / _lives[k] if _lives[k] > 0.0 else 0.0
		var at := _transforms[k]
		at.origin += _velocities[k] * _ages[k]
		if _growth[k] != 0.0:
			# Fast at first, then easing out.
			at.basis = at.basis.scaled(Vector3.ONE * (1.0 + _growth[k] * _lives[k] * (1.0 - (1.0 - t) * (1.0 - t))))
		var color := _colors[k]
		var fade := 1.0 - clampf((t - _hold) / (1.0 - _hold), 0.0, 1.0)
		color.a *= fade
		multimesh.set_instance_transform(k, at)
		multimesh.set_instance_color(k, color)


func show_live() -> void:
	multimesh.visible_instance_count = live
	visible = live > 0
