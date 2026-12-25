class_name Workshop
extends Node3D
## The room around the robot: platform with grid and FRONT marker, walls, benches and lamps.

const ROOM := 11.0
const WALL := 5.6
const TOP := -0.25 ## Bottom of the lowest build layer.

const GRID_SHADER := """
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, shadows_disabled;
uniform vec4 line_color : source_color = vec4(0.45, 0.6, 0.85, 1.0);
uniform vec4 axis_color : source_color = vec4(1.0, 0.48, 0.1, 1.0);
uniform vec2 half_size = vec2(2.25, 2.75);
uniform float mirror = 1.0;
varying vec2 spot;
void vertex() { spot = VERTEX.xz; }
float line(float at, float width, float px) { return 1.0 - smoothstep(width, width + px, at); }
void fragment() {
	vec2 px = fwidth(spot);
	// Cells are centred on multiples of 0.5, so lines run between them.
	vec2 to_line = abs(fract((spot + 0.25) * 2.0 - 0.5) - 0.5) * 0.5;
	float grid = max(line(to_line.x, 0.004, px.x), line(to_line.y, 0.004, px.y));
	vec2 to_edge = abs(half_size - abs(spot));
	float edge = max(line(to_edge.x, 0.018, px.x), line(to_edge.y, 0.018, px.y));
	float dash = step(0.35, fract(spot.y * 4.0));
	float axis = line(abs(spot.x), 0.012, px.x) * dash * mirror;
	ALBEDO = mix(line_color.rgb, axis_color.rgb, max(axis, 0.0));
	ALPHA = max(max(grid * 0.28, edge * 0.8), axis * 0.95);
}
"""

const FLOOR_SHADER := """
shader_type spatial;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
void fragment() {
	vec2 at = UV * 22.0;
	float grain = texture(noise, at * 0.17).r;
	float stain = texture(noise, at * 0.031).r;
	vec2 slab = abs(fract(at / 2.75) - 0.5) * 2.75;
	vec2 px = fwidth(at);
	float seam = max(1.0 - smoothstep(0.0, 0.02 + px.x, 1.375 - slab.x), 1.0 - smoothstep(0.0, 0.02 + px.y, 1.375 - slab.y));
	ALBEDO = mix(vec3(0.115, 0.12, 0.13), vec3(0.17, 0.175, 0.185), grain * 0.65 + stain * 0.35) * (1.0 - seam * 0.55);
	ROUGHNESS = mix(0.6, 0.85, stain);
	METALLIC = 0.1;
	SPECULAR = 0.4;
}
"""

const STRIPE_SHADER := """
shader_type spatial;
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	float band = step(0.5, fract((at.x + at.y + at.z) * 3.0));
	ALBEDO = mix(vec3(0.05), vec3(0.95, 0.55, 0.06), band);
	ROUGHNESS = 0.6;
}
"""

var _grid: ShaderMaterial
var _front: Label3D
var _pole: Node3D
var _pole_tube: MeshInstance3D
var _pole_target := 0.0


var _platform := Node3D.new()


func _ready() -> void:
	add_child(_platform)
	_build_environment()
	_build_room()
	_build_props()
	# The key light shines in from outside, so walls and lamps must not block it.
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_build_platform()


func set_mirror(on: bool) -> void:
	_grid.set_shader_parameter(&"mirror", 1.0 if on else 0.0)


## Keeps the FRONT lettering readable from wherever the camera stands, and takes the platform
## out of the way when the player looks at the robot from below.
func face_camera(yaw: float, height: float) -> void:
	_platform.visible = height > TOP - 0.1
	_front.rotation = Vector3(-PI / 2.0, 0.0 if cos(yaw) > 0.0 else PI, 0.0)


## The lift holds the robot by the lowest part in the core's column.
func support(bp: RobotBlueprint) -> void:
	var core := bp.core_index()
	_pole.visible = core >= 0
	if core < 0:
		return
	var column := bp.parts[core].cell
	var lowest := column.y
	for cell: Vector3i in bp.occupancy():
		if cell.x == column.x and cell.z == column.z:
			lowest = mini(lowest, cell.y)
	_pole.position = Vector3(column.x, 0, column.z) * RobotBlueprint.CELL
	_pole.position.y = TOP
	_pole_target = lowest * RobotBlueprint.CELL
	_pole.visible = _pole_target > 0.01
	_pole_tube.scale.y = maxf(_pole_target - 0.03, 0.01)
	(_pole.get_node(^"Plate") as Node3D).position.y = _pole_target - 0.03


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0b0d12")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("a3abbd")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.4
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color("0b0d12")
	env.fog_density = 0.018
	var holder := WorldEnvironment.new()
	holder.environment = env
	add_child(holder)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-52, 148, 0)
	key.light_color = Color("fff0dc")
	key.light_energy = 1.25
	key.shadow_enabled = Settings.value("shadows")
	key.directional_shadow_max_distance = 22.0
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.shadow_blur = 1.5
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-25, -50, 0)
	fill.light_color = Color("a9c0ff")
	fill.light_energy = 0.35
	fill.light_specular = 0.2
	add_child(fill)


func _build_room() -> void:
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2.ONE * ROOM * 2.0
	var noise := FastNoiseLite.new()
	noise.seed = 4
	noise.frequency = 0.02
	noise.fractal_octaves = 5
	var noise_texture := NoiseTexture2D.new()
	noise_texture.seamless = true
	noise_texture.generate_mipmaps = true
	noise_texture.noise = noise
	var concrete := ShaderMaterial.new()
	concrete.shader = _shader(FLOOR_SHADER)
	concrete.set_shader_parameter(&"noise", noise_texture)
	_mesh(self, floor_mesh, concrete, Vector3(0, TOP - 0.3, 0))

	var wall := _material(Color("222936"), 0.0, 0.85)
	var rib := _material(Color("2f3949"), 0.35, 0.55)
	var trim := _material(UiTheme.ACCENT.darkened(0.25), 0.1, 0.6)
	var tube := _glow(Color("bfd8ff"), 1.5)
	var base := TOP - 0.3
	for side in 4:
		var holder := Node3D.new()
		holder.rotation.y = side * PI / 2.0
		add_child(holder)
		_box(holder, Vector3(ROOM * 2.0, WALL, 0.3), wall, Vector3(0, base + WALL / 2.0, -ROOM))
		_box(holder, Vector3(ROOM * 2.0, 0.16, 0.12), trim, Vector3(0, base + 1.35, -ROOM + 0.2))
		_box(holder, Vector3(ROOM * 2.0, 0.35, 0.2), rib, Vector3(0, base + 0.175, -ROOM + 0.22))
		for i in range(-4, 5):
			_box(holder, Vector3(0.28, WALL, 0.34), rib, Vector3(i * 2.5, base + WALL / 2.0, -ROOM + 0.2))
		for i in [-1, 1]:
			_box(holder, Vector3(2.0, 0.07, 0.07), tube, Vector3(i * 3.75, base + 4.3, -ROOM + 0.24))


func _build_platform() -> void:
	var size := Vector3(RobotBlueprint.BOUNDS_MAX - RobotBlueprint.BOUNDS_MIN + Vector3i.ONE) * RobotBlueprint.CELL
	var deck := _material(Color("2c3038"), 0.2, 0.65)
	var stripe := ShaderMaterial.new()
	stripe.shader = _shader(STRIPE_SHADER)
	_box(_platform, Vector3(size.x + 0.5, 0.2, size.z + 0.5), deck, Vector3(0, TOP - 0.1, 0))
	_box(_platform, Vector3(size.x + 0.9, 0.16, size.z + 0.9), stripe, Vector3(0, TOP - 0.21, 0))
	var glow := _glow(Color("41b9ff"), 1.6)
	for x: float in [-1, 1]:
		_box(_platform, Vector3(0.05, 0.02, size.z + 0.3), glow, Vector3(x * (size.x / 2.0 + 0.16), TOP + 0.002, 0))

	var grid := PlaneMesh.new()
	grid.size = Vector2(size.x + 0.1, size.z + 0.1)
	_grid = ShaderMaterial.new()
	_grid.shader = _shader(GRID_SHADER)
	_grid.set_shader_parameter(&"half_size", Vector2(size.x, size.z) / 2.0)
	_mesh(_platform, grid, _grid, Vector3(0, TOP + 0.006, 0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# FRONT marker: a painted arrow and lettering inside the front edge of the platform.
	var paint := _glow(UiTheme.ACCENT, 0.95)
	var front := Node3D.new()
	front.position = Vector3(0, TOP + 0.012, -1.2)
	_platform.add_child(front)
	var arrow := SurfaceTool.new()
	arrow.begin(Mesh.PRIMITIVE_TRIANGLES)
	arrow.set_normal(Vector3.UP)
	for corner: Vector3 in [Vector3(0, 0, -1.45), Vector3(0.62, 0, -0.98), Vector3(-0.62, 0, -0.98),
			Vector3(-0.95, 0, -0.9), Vector3(0.95, 0, -0.9), Vector3(0.95, 0, -0.84),
			Vector3(-0.95, 0, -0.9), Vector3(0.95, 0, -0.84), Vector3(-0.95, 0, -0.84)]:
		arrow.add_vertex(corner)
	_mesh(front, arrow.commit(), paint, Vector3.ZERO)
	_front = Label3D.new()
	_front.text = "FRONT"
	_front.font_size = 128
	_front.pixel_size = 0.0042
	_front.outline_size = 0
	_front.modulate = UiTheme.ACCENT
	_front.position = Vector3(0, 0.004, -0.52)
	front.add_child(_front)

	_pole = Node3D.new()
	add_child(_pole)
	var tube := CylinderMesh.new()
	tube.top_radius = 0.07
	tube.bottom_radius = 0.09
	tube.height = 1.0
	_pole_tube = _mesh(_pole, tube, _material(Color("9aa4b5"), 0.9, 0.25), Vector3.ZERO)
	# Scaling from the bottom needs the mesh above its origin.
	var arrays := tube.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		points[i].y += 0.5
	arrays[Mesh.ARRAY_VERTEX] = points
	var raised := ArrayMesh.new()
	raised.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_pole_tube.mesh = raised
	var foot := CylinderMesh.new()
	foot.top_radius = 0.2
	foot.bottom_radius = 0.26
	foot.height = 0.1
	_mesh(_pole, foot, _material(Color("3a4352"), 0.6, 0.4), Vector3(0, 0.05, 0))
	var plate := CylinderMesh.new()
	plate.top_radius = 0.19
	plate.bottom_radius = 0.12
	plate.height = 0.06
	_mesh(_pole, plate, _material(Color("3a4352"), 0.6, 0.4), Vector3.ZERO).name = "Plate"


func _build_props() -> void:
	var base := TOP - 0.3
	var random := RandomNumberGenerator.new()
	random.seed = 11
	var steel := _material(Color("3c4657"), 0.5, 0.45)
	var red := _material(Color("a5382a"), 0.2, 0.5)
	var blue := _material(Color("2f5f8f"), 0.2, 0.5)
	var dark := _material(Color("171b23"), 0.2, 0.7)
	var crate := _material(Color("6b5a3f"), 0.0, 0.85)
	var screen := _glow(Color("41b9ff"), 0.9)
	for side in 4:
		var holder := Node3D.new()
		holder.rotation.y = side * PI / 2.0
		add_child(holder)
		# Shelf with boxes.
		var shelf := Node3D.new()
		shelf.position = Vector3(-5.6, base, -ROOM + 0.95)
		holder.add_child(shelf)
		for x: float in [-1.5, 1.5]:
			for z: float in [-0.4, 0.4]:
				_box(shelf, Vector3(0.08, 2.9, 0.08), steel, Vector3(x, 1.45, z))
		for level in 3:
			var y := 0.35 + level * 1.1
			_box(shelf, Vector3(3.1, 0.06, 0.9), steel, Vector3(0, y, 0))
			var x := -1.35
			while x < 1.0:
				var width := random.randf_range(0.35, 0.75)
				var height := random.randf_range(0.25, 0.75)
				var material: Material = [crate, red, blue, dark, steel][random.randi_range(0, 4)]
				_box(shelf, Vector3(width, height, 0.6), material, Vector3(x + width / 2.0, y + 0.03 + height / 2.0, 0))
				x += width + random.randf_range(0.05, 0.35)
		# Workbench with a drawer cabinet and a monitor.
		var bench := Node3D.new()
		bench.position = Vector3(4.6, base, -ROOM + 0.95)
		holder.add_child(bench)
		_box(bench, Vector3(3.6, 0.1, 1.1), crate, Vector3(0, 1.0, 0))
		for i in 4:
			_box(bench, Vector3(0.95, 0.2, 0.05), red, Vector3(-1.2, 0.2 + i * 0.22, 0.52))
			_box(bench, Vector3(0.4, 0.03, 0.05), steel, Vector3(-1.2, 0.24 + i * 0.22, 0.56))
		_box(bench, Vector3(1.05, 0.95, 0.95), dark, Vector3(-1.2, 0.5, 0))
		_box(bench, Vector3(0.1, 0.95, 0.9), steel, Vector3(1.6, 0.5, 0))
		_box(bench, Vector3(1.0, 0.62, 0.06), dark, Vector3(0.7, 1.55, -0.2))
		_box(bench, Vector3(0.9, 0.52, 0.02), screen, Vector3(0.7, 1.55, -0.16))
		_box(bench, Vector3(0.1, 0.3, 0.1), steel, Vector3(0.7, 1.2, -0.22))
	# Hanging lamps, high enough to stay out of the way of the camera.
	var lamp := _glow(Color("fff1d6"), 2.0)
	for x: float in [-3.4, 3.4]:
		_box(self, Vector3(0.7, 0.12, 5.4), dark, Vector3(x, 6.6, 0))
		_box(self, Vector3(0.5, 0.04, 5.2), lamp, Vector3(x, 6.53, 0))


static func _shader(code: String) -> Shader:
	var shader := Shader.new()
	shader.code = code
	return shader


static func _material(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material


static func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(color.r * energy, color.g * energy, color.b * energy)
	return material


static func _box(parent: Node3D, size: Vector3, material: Material, at: Vector3) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _mesh(parent, box, material, at)


static func _mesh(parent: Node3D, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node
