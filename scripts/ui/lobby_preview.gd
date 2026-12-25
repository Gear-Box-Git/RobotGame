class_name LobbyPreview
extends SubViewportContainer
## A small turning model of a robot. Rebuilds only when the design changes.

const TURN_SPEED := 0.5
const FOV := 32.0

var _shown: Dictionary = {}
var _viewport: SubViewport
var _pivot: Node3D
var _camera: Camera3D


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.gui_disable_input = true
	add_child(_viewport)
	_pivot = Node3D.new()
	_pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_pivot.rotation.y = PI * 0.8
	_viewport.add_child(_pivot)
	_camera = Camera3D.new()
	_camera.fov = FOV
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.TRANSPARENT
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("a9b8d6")
	environment.ambient_light_energy = 0.65
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_camera.environment = environment
	_viewport.add_child(_camera)
	_add_light(Vector3(-40, 35, 0), Color("fff1e0"), 1.5)
	_add_light(Vector3(-15, -140, 0), Color("7fb4ff"), 0.9)


func _add_light(angles: Vector3, color: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = angles
	light.light_color = color
	light.light_energy = energy
	_viewport.add_child(light)


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_pivot.rotate_y(delta * TURN_SPEED)


func show_robot(data: Dictionary) -> void:
	if data == _shown:
		return
	_shown = data.duplicate(true)
	for child in _pivot.get_children():
		child.queue_free()
	var bp := RobotBlueprint.from_dict(data)
	if bp == null or bp.parts.is_empty():
		return
	var bounds := bp.parts[0].transform() * bp.parts[0].def().local_aabb()
	for part in bp.parts:
		bounds = bounds.merge(part.transform() * part.def().local_aabb())
	var model := PartVisuals.build_robot(bp)
	model.position = -bounds.get_center()
	_pivot.add_child(model)
	var flat_radius := Vector2(bounds.size.x, bounds.size.z).length() * 0.5
	var radius := maxf(maxf(flat_radius * 0.92, bounds.size.y * 0.62), 0.6)
	var distance := radius / tan(deg_to_rad(FOV * 0.5)) + flat_radius * 0.4
	_camera.position = Vector3(0, 0.42, 1).normalized() * distance
	_camera.basis = Basis.looking_at(-_camera.position)
