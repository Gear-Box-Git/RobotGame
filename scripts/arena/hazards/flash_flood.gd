class_name FlashFlood
extends ArenaHazard
## Water that shoots down a straight channel along +X and sweeps robots into the grating at its end.

const WARN := 5.0
const RISE := 1.6
const HOLD := 7.0
const DRAIN := 3.0
const PULL := 45.0
const BITE := 12.0

var low := -0.5
var high := 1.5
var stream := 12.0
var lamp: ShaderMaterial
var spray: Node3D
## Half the length of the channel and where its banks rise above the water.
var _half_length := 60.0
var _half_width := 14.0
var _grate := 6.0
var _reach := BoxShape3D.new()
var _teeth := BoxShape3D.new()


## `grate` is how many metres before the end the grating begins to bite.
static func create(half_length: float, half_width: float, grate: float, start: float, cycle: float, model_node: Node3D) -> FlashFlood:
	var flood := FlashFlood.new()
	flood.name = "FlashFlood"
	flood.collision_layer = 0
	flood._half_length = half_length
	flood._half_width = half_width
	flood._grate = grate
	flood.offset = start
	flood.period = cycle
	flood.warning_event = &"flood_warning"
	flood.strike_event = &"flood_vent"
	flood._teeth.size = Vector3(grate, 2.4, half_width * 2.0)
	flood.add_child(model_node)
	return flood


func stage_at(clock: float) -> Stage:
	var t := phase(clock)
	if t < 0.0 or t >= WARN + RISE + HOLD + DRAIN:
		return Stage.IDLE
	return Stage.WARNING if t < WARN else Stage.ACTIVE


func level(clock: float) -> float:
	var t := phase(clock) - WARN
	if t < 0.0:
		return low
	return lerpf(low, high, smoothstep(0.0, RISE, t) * (1.0 - smoothstep(RISE + HOLD, RISE + HOLD + DRAIN, t)))


func apply_clock(clock: float) -> void:
	position.y = level(clock)
	visible = position.y > low + 0.01
	if spray:
		spray.visible = stage_at(clock) == Stage.ACTIVE and phase(clock) < WARN + RISE + HOLD
	if lamp:
		var glow := 0.12
		if stage_at(clock) == Stage.WARNING:
			glow = 1.0 if fmod(phase(clock), 0.6) < 0.34 else 0.15
		elif stage_at(clock) == Stage.ACTIVE:
			glow = 1.0
		lamp.set_shader_parameter(&"level", glow)


func strike() -> void:
	var depth := global_position.y
	if depth < 0.4:
		return
	_reach.size = Vector3(_half_length * 2.0, depth, _half_width * 2.0)
	var here := arena.global_transform
	var along := here.basis.x
	var delta := get_physics_process_delta_time()
	for robot in robots_in(_reach, here.translated_local(Vector3.UP * depth * 0.5)):
		var missing := stream - robot.linear_velocity.dot(along)
		robot.apply_central_impulse(along * clampf(missing, 0.0, PULL * delta) * robot.mass)
	hurt(_teeth, here.translated_local(Vector3(_half_length - _grate * 0.5, 1.2, 0)), BITE, 0.5)


func event_position() -> Vector3:
	return Vector3(_half_length - _grate * 0.5, 0, 0)


func danger(pos: Vector3, clock: float) -> float:
	if pos.y > high + 0.2 or absf(pos.z) > _half_width + 1.0:
		return 0.0
	var at_grate := smoothstep(_half_length - _grate - 4.0, _half_length - _grate, pos.x)
	if stage_at(clock) == Stage.IDLE:
		return 0.05 + 0.15 * at_grate
	if phase(clock) > WARN + RISE + HOLD + DRAIN * 0.5:
		return 0.3
	return maxf(lerpf(0.95, 0.6, clampf(absf(pos.z) / _half_width, 0.0, 1.0)), at_grate)


## Straight up the nearer bank.
func way_out(pos: Vector3, clock: float) -> Vector3:
	if danger(pos, clock) < 0.5:
		return Vector3.ZERO
	return Vector3(0, 0, 1.0 if pos.z >= 0.0 else -1.0)
