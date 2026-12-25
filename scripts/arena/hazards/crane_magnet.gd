class_name CraneMagnet
extends ArenaHazard
## Magnet on a gantry crane. It waits over a marked spot, lifts the robots that stay below it,
## carries them away and lets go.

const WARN := 2.8
const LIFT := 1.6
const CARRY := 3.2
const PAUSE := 1.2
const TRAVEL := 7.0
const RADIUS := 4.2
const HEIGHT := 9.0

## Where it grabs, in turn, and where it lets go.
var spots: Array[Vector3] = []
var drop := Vector3.ZERO
## One ring on the ground per spot, and the light on the magnet itself.
var rings: Array[ShaderMaterial] = []
var lamp: ShaderMaterial
var beam: Node3D
## Follows along the hall but not across it.
var bridge: Node3D
var _held: Dictionary[Robot, bool] = {}
var _shape := CylinderShape3D.new()


static func create(grab: Array[Vector3], release: Vector3, start: float, cycle: float, model_node: Node3D) -> CraneMagnet:
	var magnet := CraneMagnet.new()
	magnet.name = "CraneMagnet"
	magnet.spots = grab
	magnet.drop = release
	magnet.offset = start
	magnet.period = cycle
	magnet.collision_layer = 0
	magnet.warning_event = &"magnet_warning"
	magnet.strike_event = &"magnet_zap"
	magnet._shape.radius = RADIUS
	magnet._shape.height = HEIGHT
	magnet.add_child(model_node)
	return magnet


func stage_at(clock: float) -> Stage:
	var t := phase(clock)
	if t < 0.0 or t >= WARN + LIFT + CARRY:
		return Stage.IDLE
	return Stage.WARNING if t < WARN else Stage.ACTIVE


func _turn(clock: float) -> int:
	return floori(maxf(clock - offset, 0.0) / period)


## Where on the floor it grabs in the current cycle.
func spot(clock: float) -> Vector3:
	return spots[_turn(clock) % spots.size()]


## Point on the floor below the magnet.
func ground_point(clock: float) -> Vector3:
	var from := spot(clock)
	var t := phase(clock) - WARN - LIFT
	if t < 0.0:
		return from
	if t < CARRY + PAUSE:
		return from.lerp(drop, smoothstep(0.0, CARRY, t))
	return drop.lerp(spots[(_turn(clock) + 1) % spots.size()], smoothstep(0.0, TRAVEL, t - CARRY - PAUSE))


func apply_clock(clock: float) -> void:
	var stage := stage_at(clock)
	position = ground_point(clock) + Vector3.UP * HEIGHT
	if bridge:
		bridge.position.x = -position.x
	var level := 0.12
	if stage == Stage.WARNING:
		level = 1.0 if fmod(phase(clock), 0.4) < 0.22 else 0.15
	elif stage == Stage.ACTIVE:
		level = 1.0
	if lamp:
		lamp.set_shader_parameter(&"level", level)
	for i in rings.size():
		rings[i].set_shader_parameter(&"level", level if i == _turn(clock) % spots.size() else 0.12)
	if beam:
		beam.visible = stage != Stage.IDLE


func event_position() -> Vector3:
	return spot(arena.clock)


func tick(delta: float) -> void:
	super(delta)
	if _stage != Stage.ACTIVE:
		_held.clear()


func strike() -> void:
	var delta := get_physics_process_delta_time()
	if phase(arena.clock) < WARN + LIFT:
		for robot in robots_in(_shape, global_transform.translated(Vector3.DOWN * HEIGHT * 0.5)):
			_held[robot] = true
	var along := (ground_point(arena.clock + 0.05) - ground_point(arena.clock)) / 0.05
	for robot: Variant in _held.keys():
		if not is_instance_valid(robot) or not (robot as Robot).alive:
			_held.erase(robot)
			continue
		var body := robot as Robot
		var gap := global_position + Vector3.DOWN * (1.0 + body.reach) - body.core_position()
		var wanted := (gap * 3.0).limit_length(8.0) + along
		var pull := ((wanted - body.linear_velocity) * 8.0).limit_length(34.0) + Vector3.UP * 9.8
		body.apply_central_impulse(pull * body.mass * delta)
		body.angular_velocity *= 1.0 - minf(3.0 * delta, 1.0)


func danger(pos: Vector3, clock: float) -> float:
	var t := phase(clock)
	if t < 0.0 or t >= WARN + LIFT:
		return 0.0
	var at := spot(clock)
	return 1.0 - smoothstep(RADIUS, RADIUS + 2.3, Vector2(pos.x - at.x, pos.z - at.z).length())
