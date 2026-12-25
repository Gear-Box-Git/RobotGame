class_name MenuStage
extends Node3D
## The workshop behind the main menu: one robot on a lit turntable. Drag to spin it.

const TURN_SPEED := 0.35
const DECK_RADIUS := 3.1

const FLOOR_SHADER := "
shader_type spatial;
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 uv = world.xz / 2.0;
	vec2 cell = floor(uv);
	vec2 edge = min(fract(uv), 1.0 - fract(uv));
	vec2 width = max(fwidth(uv), vec2(0.0005));
	float seam = 1.0 - min(smoothstep(vec2(0.008), vec2(0.008) + width, edge).x, smoothstep(vec2(0.008), vec2(0.008) + width, edge).y);
	float bolt = 1.0 - smoothstep(0.018, 0.024 + width.x, length(edge - vec2(0.07)));
	float tone = mix(0.055, 0.085, hash(cell));
	float ring = length(world.xz);
	float band = smoothstep(0.02, 0.0, abs(ring - 4.6) - 0.16);
	float stripes = step(0.5, fract((atan(world.z, world.x) / 6.28318) * 48.0));
	vec3 paint = mix(vec3(0.02), vec3(0.85, 0.34, 0.05), stripes);
	vec3 base = vec3(0.92, 0.98, 1.1) * tone * (1.0 - seam * 0.75) + bolt * 0.05;
	ALBEDO = mix(base, paint * 0.6, band * 0.8);
	METALLIC = 0.55 * (1.0 - band);
	ROUGHNESS = 0.38 + 0.25 * hash(cell + 3.0);
}"

var _deck: Node3D
var _turntable: Node3D
var _robot: Node3D
var _camera: Camera3D
var _spin := TURN_SPEED
var _dragging := false
var _radius := 2.0
var _height := 1.5
var _time := 0.0
var _beacons: Array[OmniLight3D] = []


func _ready() -> void:
	# The spin is per frame, not per physics tick.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_build_environment()
	_build_room()
	_build_lights()
	_camera = Camera3D.new()
	_camera.fov = 34.0
	add_child(_camera)
	_camera.make_current()
	_frame()


func show_robot(bp: RobotBlueprint) -> void:
	if _robot != null:
		_robot.queue_free()
	_robot = PartVisuals.build_robot(bp)
	_turntable.add_child(_robot)
	var bounds := _bounds(_robot)
	_robot.position = Vector3(-bounds.get_center().x, -bounds.position.y, -bounds.get_center().z)
	_radius = maxf(Vector2(bounds.size.x, bounds.size.z).length() * 0.5, 1.0)
	_height = maxf(bounds.size.y, 1.0)
	var spread := Vector3(1, 0, 1) * clampf((_radius + 0.55) / DECK_RADIUS, 0.55, 1.3) + Vector3.UP
	_deck.scale = spread
	(_turntable.get_node("Plates") as Node3D).scale = spread
	_frame()


func handle_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		var turn: float = event.relative.x * 0.008
		_turntable.rotate_y(turn)
		_spin = clampf(turn * 30.0, -4.0, 4.0)


func _process(delta: float) -> void:
	_time += delta
	if not _dragging:
		_turntable.rotate_y(_spin * delta)
		_spin = lerpf(_spin, TURN_SPEED, minf(delta * 1.2, 1.0))
	for i in _beacons.size():
		_beacons[i].light_energy = 1.4 + 1.2 * maxf(0.0, sin(_time * 2.2 + i * PI))
	_frame()


func _frame() -> void:
	if _camera == null:
		return
	var view := get_viewport().get_visible_rect().size
	var aspect := maxf(view.x / maxf(view.y, 1.0), 0.5)
	var reach := maxf(_radius, _height * 0.75)
	var distance := reach / tan(deg_to_rad(_camera.fov * 0.5)) * 1.55 + 0.8
	var target := Vector3(0, _height * 0.5 + 0.12, 0)
	_camera.position = target + Vector3(0, 0.3, 1).normalized() * distance
	_camera.look_at(target)
	# The menu column fills the left third, so the robot sits in the middle of the rest.
	_camera.h_offset = -0.17 * 2.0 * distance * tan(deg_to_rad(_camera.fov * 0.5)) * aspect
	_camera.v_offset = -0.09 * 2.0 * distance * tan(deg_to_rad(_camera.fov * 0.5))


static func _bounds(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null:
			continue
		var local := Transform3D.IDENTITY
		var at: Node = mesh
		while at != root and at is Node3D:
			local = (at as Node3D).transform * local
			at = at.get_parent()
		var box := local * mesh.get_aabb()
		out = box if first else out.merge(box)
		first = false
	return out


func _build_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("2a3344")
	sky_material.sky_horizon_color = Color("5a4c46")
	sky_material.ground_horizon_color = Color("2a2220")
	sky_material.ground_bottom_color = Color("08090c")
	sky_material.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0b0d12")
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color("10141c")
	env.fog_density = 0.022
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.9
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)


func _build_lights() -> void:
	var key := _spot(Vector3(3.6, 7.0, 5.5), Color("ffe6cc"), 4.6, 34.0)
	key.shadow_enabled = true
	key.shadow_bias = 0.04
	_spot(Vector3(-6.0, 4.0, -4.5), Color("4a90ff"), 3.6, 40.0)
	_spot(Vector3(6.0, 3.0, -4.5), Color("ff7a2a"), 2.8, 40.0)
	# Washes over the back wall, which the key light does not reach.
	for x: float in [-7.0, 0.0, 7.0]:
		var wash := OmniLight3D.new()
		wash.position = Vector3(x, 5.2, -10.6)
		wash.light_color = Color("8fb0e6")
		wash.light_energy = 2.4
		wash.omni_range = 8.0
		add_child(wash)
	for x: float in [-9.0, 9.0]:
		var beacon := OmniLight3D.new()
		beacon.position = Vector3(x, 3.4, -8.0)
		beacon.light_color = UiTheme.ACCENT
		beacon.omni_range = 9.0
		add_child(beacon)
		_beacons.append(beacon)


func _spot(from: Vector3, color: Color, energy: float, angle: float) -> SpotLight3D:
	var light := SpotLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.spot_range = 22.0
	light.spot_angle = angle
	light.spot_attenuation = 0.7
	add_child(light)
	light.look_at_from_position(from, Vector3(0, 1.0, 0))
	return light


func _build_room() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(70, 60)
	var shader := Shader.new()
	shader.code = FLOOR_SHADER
	var ground := ShaderMaterial.new()
	ground.shader = shader
	_mesh(self, plane, ground, Vector3(0, -0.32, 0))

	var steel := _metal(Color("2c323d"), 0.45)
	var dark := _metal(Color("14171d"), 0.6)
	var accent := _glow(Color("ff5a0a"), 0.95)
	var cold := _glow(Color("7fb0ff"), 1.0)

	var base := CylinderMesh.new()
	base.top_radius = DECK_RADIUS + 0.35
	base.bottom_radius = DECK_RADIUS + 0.6
	base.height = 0.2
	base.radial_segments = 64
	_deck = Node3D.new()
	add_child(_deck)
	_mesh(_deck, base, dark, Vector3(0, -0.22, 0))
	var glow_ring := CylinderMesh.new()
	glow_ring.top_radius = DECK_RADIUS + 0.12
	glow_ring.bottom_radius = DECK_RADIUS + 0.12
	glow_ring.height = 0.05
	glow_ring.radial_segments = 64
	_mesh(_deck, glow_ring, accent, Vector3(0, -0.1, 0))

	_turntable = Node3D.new()
	add_child(_turntable)
	_turntable.rotation.y = 0.6
	var deck := CylinderMesh.new()
	deck.top_radius = DECK_RADIUS
	deck.bottom_radius = DECK_RADIUS
	deck.height = 0.12
	deck.radial_segments = 64
	var plates := Node3D.new()
	plates.name = "Plates"
	_turntable.add_child(plates)
	_mesh(plates, deck, steel, Vector3(0, -0.06, 0))
	for i in 12:
		var plate := BoxMesh.new()
		plate.size = Vector3(0.09, 0.02, 0.55)
		var mark := _mesh(plates, plate, _metal(Color("d9731f") if i % 3 == 0 else Color("4a5364"), 0.5),
			Vector3(0, 0.002, 0))
		mark.transform = Transform3D(Basis(Vector3.UP, TAU * i / 12.0), Vector3.ZERO) \
			* Transform3D(Basis.IDENTITY, Vector3(0, 0.002, -DECK_RADIUS + 0.4))

	var wall := BoxMesh.new()
	wall.size = Vector3(60, 14, 0.5)
	_mesh(self, wall, _metal(Color("1c212a"), 0.75), Vector3(0, 6.6, -13.5))
	for i in 11:
		var x := (i - 5) * 4.4
		var pillar := BoxMesh.new()
		pillar.size = Vector3(0.7, 14, 1.1)
		_mesh(self, pillar, steel, Vector3(x, 6.6, -12.9))
		if i % 2 == 0:
			var tube := BoxMesh.new()
			tube.size = Vector3(0.09, 3.6, 0.09)
			_mesh(self, tube, cold, Vector3(x + 0.55, 3.0, -12.4))
		for y: float in [1.2, 5.4]:
			var panel := BoxMesh.new()
			panel.size = Vector3(3.3, 3.6, 0.16)
			_mesh(self, panel, _metal(Color("232935") if (i + int(y)) % 3 else Color("2b2422"), 0.65),
				Vector3(x + 2.2, y + 0.6, -13.2))
	var beam := BoxMesh.new()
	beam.size = Vector3(60, 0.5, 0.5)
	for z: float in [-10.0, -5.0]:
		_mesh(self, beam, steel, Vector3(0, 7.4, z))
	var strip := BoxMesh.new()
	strip.size = Vector3(60, 0.06, 0.06)
	_mesh(self, strip, accent, Vector3(25.5, -0.1, -12.2))
	# Crates, so the hall has a scale.
	for crate: Array in [[Vector3(-8.5, 0.4, -9), 1.45, 0.3], [Vector3(-6.7, 0.18, -9.6), 1.0, -0.2],
			[Vector3(-8.3, 1.6, -9.1), 0.9, 0.7], [Vector3(8.6, 0.55, -9.4), 1.75, -0.35], [Vector3(10.6, 0.3, -8.4), 1.2, 0.15]]:
		var cube := BoxMesh.new()
		cube.size = Vector3.ONE * float(crate[1])
		var node := _mesh(self, cube, _metal(Color("3a3f49"), 0.7), crate[0])
		node.rotation.y = crate[2]
		var band := BoxMesh.new()
		band.size = Vector3(1.02, 0.12, 1.02) * float(crate[1])
		_mesh(node, band, _metal(Color("a8551a"), 0.55), Vector3.ZERO)


static func _metal(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.5
	material.roughness = roughness
	return material


static func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.BLACK
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


static func _mesh(parent: Node, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node
