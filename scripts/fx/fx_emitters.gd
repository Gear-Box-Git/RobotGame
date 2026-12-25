class_name FxEmitters
extends Node3D
## Fixed pools of CPUParticles3D. A burst takes a free emitter or reuses the oldest;
## a stream is held by its owner until released, then finishes its last particles.

enum { SPARK, SPARK_BIG, FIRE, SMOKE, DEBRIS, DUST, STEAM, MOTES, FLAME, EXHAUST, TRAIL, WHEEL_DUST, PLUME }

## Emitters per kind: the hard cap.
const CAPS: Array[int] = [18, 8, 8, 8, 8, 10, 5, 5, 8, 10, 12, 8, 10]


class Slot:
	extends RefCounted
	var node: CPUParticles3D
	var held := false
	var busy_until := 0.0
	var speed := Vector2.ZERO
	var size := Vector2.ZERO
	var amount := 0


var _pools: Array[Array] = []
var _clock := 0.0
## Share of the emitters that may be used, at least one of each kind.
var _share := 1.0
var _puff: Texture2D
var _add_puff: StandardMaterial3D
var _mix_puff: StandardMaterial3D
var _spark_mesh: ArrayMesh
var _quad := QuadMesh.new()


func _init() -> void:
	_puff = _make_puff()
	_add_puff = _material(true, true)
	_mix_puff = _material(false, true)
	_spark_mesh = _make_spark_mesh()
	for kind in CAPS.size():
		var pool: Array[Slot] = []
		for i in CAPS[kind]:
			var slot := Slot.new()
			slot.node = _make(kind)
			slot.speed = Vector2(slot.node.initial_velocity_min, slot.node.initial_velocity_max)
			slot.size = Vector2(slot.node.scale_amount_min, slot.node.scale_amount_max)
			slot.amount = slot.node.amount
			add_child(slot.node)
			pool.append(slot)
		_pools.append(pool)


## Fires a one-shot effect. The emitter's -Z points along `direction`.
func burst(kind: int, pos: Vector3, direction := Vector3.UP, size := 1.0, tint := Color.WHITE, speed := 1.0) -> void:
	var slot: Slot = null
	for candidate: Slot in _usable(kind):
		if slot == null or candidate.busy_until < slot.busy_until:
			slot = candidate
	var node := slot.node
	node.transform = Transform3D(aim(direction), pos)
	node.initial_velocity_min = slot.speed.x * speed
	node.initial_velocity_max = slot.speed.y * speed
	node.scale_amount_min = slot.size.x * size
	node.scale_amount_max = slot.size.y * size
	node.color = tint
	node.visible = true
	node.restart()
	node.emitting = true
	slot.busy_until = _clock + node.lifetime * 1.05 + 0.05


## Claims a continuous emitter, or null when all are in use.
func hold(kind: int, at: Transform3D, size := 1.0, tint := Color.WHITE) -> Slot:
	for slot: Slot in _usable(kind):
		if slot.held or slot.busy_until > _clock:
			continue
		slot.held = true
		slot.node.transform = at
		slot.node.scale_amount_min = slot.size.x * size
		slot.node.scale_amount_max = slot.size.y * size
		slot.node.color = tint
		slot.node.visible = true
		slot.node.restart()
		slot.node.emitting = true
		return slot
	return null


## Fewer emitters and fewer particles in each. Drops what is running.
func set_share(share: float) -> void:
	if is_equal_approx(share, _share):
		return
	_share = share
	for pool in _pools:
		for slot: Slot in pool:
			if not slot.held:
				slot.busy_until = 0.0
				slot.node.emitting = false
				slot.node.visible = false
			slot.node.amount = maxi(roundi(slot.amount * share), 3)


func _usable(kind: int) -> Array:
	return _pools[kind] if _share >= 1.0 else _pools[kind].slice(0, maxi(ceili(CAPS[kind] * _share), 1))


func release(slot: Slot) -> void:
	if slot != null and slot.held:
		slot.held = false
		slot.node.emitting = false
		slot.busy_until = _clock + slot.node.lifetime


func step(delta: float) -> void:
	_clock += delta
	for pool in _pools:
		for slot: Slot in pool:
			if slot.node.visible and not slot.held and slot.busy_until <= _clock:
				slot.node.visible = false


func clear() -> void:
	for pool in _pools:
		for slot: Slot in pool:
			slot.held = false
			slot.busy_until = 0.0
			slot.node.emitting = false
			slot.node.visible = false


func active_count() -> int:
	var count := 0
	for pool in _pools:
		for slot: Slot in pool:
			count += int(slot.node.visible)
	return count


static func aim(direction: Vector3) -> Basis:
	if not direction.is_finite() or direction.length_squared() < 0.000001:
		return Basis.IDENTITY
	var forward := direction.normalized()
	return Basis.looking_at(forward, Vector3.RIGHT if absf(forward.y) > 0.98 else Vector3.UP)


func _make(kind: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.visible = false
	p.local_coords = false
	p.direction = Vector3.FORWARD
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.mesh = _quad
	p.angle_max = 360.0
	p.one_shot = kind < FLAME
	p.explosiveness = 0.95 if kind < FLAME else 0.0
	match kind:
		SPARK:
			_shape(p, 7, 0.32, 65, Vector2(4, 11), Vector2(0.5, 1.1), 14.0)
			_sparks(p)
		SPARK_BIG:
			_shape(p, 24, 0.75, 85, Vector2(6, 19), Vector2(0.9, 1.9), 16.0)
			_sparks(p)
		FIRE:
			_shape(p, 16, 0.62, 180, Vector2(1.5, 7.5), Vector2(1.0, 2.0), -2.5)
			p.damping_min = 7.0
			p.damping_max = 11.0
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 0.35
			p.lifetime_randomness = 0.45
			_look(p, _mix_puff, [0.0, Color(3.0, 2.4, 1.3, 1.0), 0.18, Color(2.6, 1.25, 0.25, 1.0), 0.5, Color(1.1, 0.26, 0.04, 0.85),
				0.75, Color(0.12, 0.07, 0.05, 0.55), 1.0, Color(0.05, 0.05, 0.05, 0.0)], 0.45, 1.25)
		SMOKE:
			_shape(p, 10, 1.9, 75, Vector2(0.8, 3.4), Vector2(1.5, 2.8), -1.4)
			p.damping_min = 1.2
			p.damping_max = 2.4
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 0.6
			p.lifetime_randomness = 0.35
			_look(p, _mix_puff, [0.0, Color(0.1, 0.09, 0.08, 0.0), 0.12, Color(0.12, 0.11, 0.1, 0.62), 0.5, Color(0.2, 0.19, 0.18, 0.34),
				1.0, Color(0.3, 0.29, 0.28, 0.0)], 0.4, 1.3)
		DEBRIS:
			_shape(p, 9, 1.15, 70, Vector2(3.5, 9.5), Vector2(0.5, 1.3), 18.0)
			p.angular_velocity_min = -720.0
			p.angular_velocity_max = 720.0
			p.particle_flag_rotate_y = true
			var chunk := BoxMesh.new()
			chunk.size = Vector3(0.16, 0.07, 0.11)
			var metal := StandardMaterial3D.new()
			metal.vertex_color_use_as_albedo = true
			metal.metallic = 0.4
			metal.roughness = 0.6
			chunk.material = metal
			p.mesh = chunk
			p.scale_amount_curve = _curve([0.0, 1.0, 0.75, 1.0, 1.0, 0.0])
		DUST:
			_shape(p, 9, 1.0, 88, Vector2(0.8, 2.8), Vector2(0.6, 1.4), -0.5)
			p.damping_min = 2.0
			p.damping_max = 3.5
			_look(p, _mix_puff, [0.0, Color(0.55, 0.5, 0.43, 0.0), 0.1, Color(0.62, 0.58, 0.52, 0.4), 1.0, Color(0.45, 0.42, 0.38, 0.0)], 0.35, 1.3)
		STEAM:
			_shape(p, 16, 0.75, 28, Vector2(4, 9), Vector2(0.5, 1.1), -1.5)
			p.explosiveness = 0.7
			p.damping_min = 8.0
			p.damping_max = 12.0
			_look(p, _mix_puff, [0.0, Color(1, 1, 1, 0.75), 0.3, Color(0.9, 0.93, 0.96, 0.42), 1.0, Color(0.85, 0.88, 0.9, 0.0)], 0.3, 1.5)
		MOTES:
			_shape(p, 14, 1.0, 35, Vector2(0.6, 1.8), Vector2(0.14, 0.28), -0.6)
			p.explosiveness = 0.4
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 0.7
			_look(p, _add_puff, [0.0, Color(1, 1, 1, 0.0), 0.15, Color(1, 1, 1, 1), 0.7, Color(1, 1, 1, 0.8), 1.0, Color(1, 1, 1, 0.0)], 1.0, 0.5)
		FLAME:
			_shape(p, 34, 0.48, 7.5, Vector2(14, 17.5), Vector2(0.75, 1.5), -3.0)
			p.damping_min = 4.0
			p.damping_max = 10.0
			p.lifetime_randomness = 0.25
			_look(p, _add_puff, [0.0, Color(0.5, 0.8, 1.9, 0.5), 0.08, Color(1.9, 1.4, 0.7, 0.8), 0.35, Color(1.7, 0.7, 0.13, 0.75),
				0.7, Color(0.95, 0.2, 0.03, 0.5), 1.0, Color(0.2, 0.03, 0.01, 0.0)], 0.16, 1.45)
		EXHAUST:
			_shape(p, 24, 0.2, 7, Vector2(8, 11), Vector2(0.34, 0.5), 0.0)
			_look(p, _add_puff, [0.0, Color(0.9, 1.3, 2.0, 0.8), 0.3, Color(1.6, 0.85, 0.3, 0.6), 1.0, Color(0.6, 0.12, 0.02, 0.0)], 1.0, 0.5)
		TRAIL:
			_shape(p, 44, 0.85, 180, Vector2(0.1, 0.6), Vector2(0.45, 0.8), -0.6)
			p.lifetime_randomness = 0.3
			_look(p, _mix_puff, [0.0, Color(2.0, 1.0, 0.3, 0.9), 0.06, Color(0.75, 0.6, 0.5, 0.62), 0.3, Color(0.55, 0.54, 0.53, 0.4),
				1.0, Color(0.5, 0.5, 0.5, 0.0)], 0.35, 1.6)
		WHEEL_DUST:
			_shape(p, 14, 0.9, 40, Vector2(0.5, 1.6), Vector2(0.5, 1.1), -0.6)
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			p.emission_box_extents = Vector3(0.8, 0.05, 0.5)
			_look(p, _mix_puff, [0.0, Color(0.5, 0.46, 0.4, 0.0), 0.15, Color(0.48, 0.44, 0.38, 0.24), 1.0, Color(0.45, 0.42, 0.38, 0.0)], 0.35, 1.5)
		PLUME:
			_shape(p, 16, 1.7, 14, Vector2(1.2, 2.6), Vector2(0.7, 1.4), -0.7)
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 0.25
			_look(p, _mix_puff, [0.0, Color(1.6, 0.6, 0.12, 0.7), 0.1, Color(0.14, 0.11, 0.1, 0.55), 0.5, Color(0.16, 0.15, 0.15, 0.34),
				1.0, Color(0.25, 0.25, 0.25, 0.0)], 0.35, 1.7)
	return p


func _shape(p: CPUParticles3D, amount: int, life: float, spread: float, speed: Vector2, size: Vector2, fall: float) -> void:
	p.amount = amount
	p.lifetime = life
	p.spread = spread
	p.initial_velocity_min = speed.x
	p.initial_velocity_max = speed.y
	p.scale_amount_min = size.x
	p.scale_amount_max = size.y
	p.gravity = Vector3.DOWN * fall


func _sparks(p: CPUParticles3D) -> void:
	p.mesh = _spark_mesh
	p.angle_max = 0.0
	p.particle_flag_align_y = true
	p.lifetime_randomness = 0.5
	p.color_ramp = _gradient([0.0, Color(2.2, 1.7, 0.9, 1), 0.2, Color(1.9, 0.95, 0.25, 1), 0.7, Color(1.6, 0.5, 0.1, 0.9), 1.0, Color(0.6, 0.1, 0.02, 0)])
	p.scale_amount_curve = _curve([0.0, 1.0, 0.6, 0.75, 1.0, 0.15])


func _look(p: CPUParticles3D, material: Material, ramp: Array, small: float, big: float) -> void:
	p.material_override = material
	p.color_ramp = _gradient(ramp)
	p.scale_amount_curve = _curve([0.0, small, 0.35, lerpf(small, big, 0.7), 1.0, big])


static func _gradient(stops: Array) -> Gradient:
	var offsets := PackedFloat32Array()
	var colors := PackedColorArray()
	for i in range(0, stops.size(), 2):
		offsets.append(stops[i])
		colors.append(stops[i + 1])
	var gradient := Gradient.new()
	gradient.offsets = offsets
	gradient.colors = colors
	return gradient


static func _curve(points: Array) -> Curve:
	var curve := Curve.new()
	curve.max_value = 2.0
	for i in range(0, points.size(), 2):
		curve.add_point(Vector2(points[i], points[i + 1]), 0, 0, Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
	return curve


func _material(additive: bool, billboard: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	m.disable_fog = additive
	if billboard:
		m.albedo_texture = _puff
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
	return m


## A soft, lumpy round cloud in white, with the lumps in alpha.
static func _make_puff() -> ImageTexture:
	const SIZE := 64
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.045
	noise.fractal_octaves = 4
	var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var p := Vector2(x + 0.5, y + 0.5) / SIZE * 2.0 - Vector2.ONE
			var n := noise.get_noise_2d(x, y)
			var edge := smoothstep(0.98, 0.15, p.length() + n * 0.55)
			var shade := clampf(0.82 + n * 0.5 - p.y * 0.12, 0.0, 1.0)
			image.set_pixel(x, y, Color(shade, shade, shade, edge * clampf(1.0 - p.length(), 0.0, 0.35) / 0.35))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## Two crossed slivers along Y, visible from any side.
func _make_spark_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		for corner: Vector3 in [Vector3(0, -0.24, 0), side * 0.016, Vector3(0, 0.16, 0), Vector3(0, -0.24, 0), Vector3(0, 0.16, 0), side * -0.016]:
			tool.add_vertex(corner)
	tool.set_material(_material(true, false))
	return tool.commit()
