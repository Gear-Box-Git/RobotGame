class_name IceSlab
extends ArenaHazard
## Six-sided piece of the floor that cracks, sinks away and floats up again later.

const WARN := 3.0
const SINK := 0.9
const GONE := 6.0
const RETURN := 1.8
const DEPTH := 7.0

## Glowing cracks and the light trace around the slab.
var ice: ShaderMaterial
var _rest: Vector3
var _radius := 4.0


## `corners` are the outline around the slab's middle, counter-clockwise seen from above.
static func create(at: Vector3, corners: PackedVector2Array, thickness: float, start: float, cycle: float, model_node: Node3D) -> IceSlab:
	var slab := IceSlab.new()
	slab.name = "IceSlab"
	slab.is_floor = true
	slab._rest = at
	slab._radius = corners[0].length()
	slab.position = at
	slab.offset = start
	slab.period = cycle
	slab.warning_event = &"ice_warning"
	slab.strike_event = &"ice_break"
	var points := PackedVector3Array()
	for c in corners:
		points.append(Vector3(c.x, 0, c.y))
		points.append(Vector3(c.x, -thickness, c.y))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	slab.add_shape(shape)
	var physics := PhysicsMaterial.new()
	physics.friction = 0.4
	slab.physics_material_override = physics
	slab.add_child(model_node)
	return slab


func stage_at(clock: float) -> Stage:
	var t := phase(clock)
	if t < 0.0 or t >= WARN + SINK + GONE + RETURN:
		return Stage.IDLE
	return Stage.WARNING if t < WARN else Stage.ACTIVE


func depth(clock: float) -> float:
	var t := phase(clock) - WARN
	if t < 0.0:
		return 0.0
	if t < SINK:
		return DEPTH * pow(t / SINK, 2.0)
	return DEPTH * (1.0 - smoothstep(SINK + GONE, SINK + GONE + RETURN, t))


func apply_clock(clock: float) -> void:
	var t := phase(clock)
	var warning := stage_at(clock) == Stage.WARNING
	# Trembles, but by so little that wheels do not notice.
	var shudder := 0.012 * sin(t * 47.0) * smoothstep(0.5, WARN, t) if warning else 0.0
	position = _rest + Vector3.DOWN * (depth(clock) + absf(shudder))
	if ice == null:
		return
	var stress := 0.0
	if warning:
		stress = smoothstep(0.0, 0.5, t) * (0.6 + 0.4 * cos(t * t * 4.0))
	elif stage_at(clock) == Stage.ACTIVE:
		stress = 1.0 - smoothstep(WARN + SINK, WARN + SINK + 1.0, t)
	ice.set_shader_parameter(&"stress", stress)


func event_position() -> Vector3:
	return _rest


func danger(pos: Vector3, clock: float) -> float:
	if stage_at(clock) == Stage.IDLE:
		return 0.0
	var gap := Vector2(pos.x - _rest.x, pos.z - _rest.z).length() - _radius
	return 1.0 - smoothstep(0.0, 1.4, gap)
