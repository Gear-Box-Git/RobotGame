class_name Sweeper
extends ArenaHazard
## Two-ended arm on a central tower. It rests overhead, drops, sweeps some turns and lifts again.

const WARN := 3.0
const SPIN := 17.0
const EASE := 2.5
const TURNS := 1.75
const LIFT := 1.6
const REST_HEIGHT := 5.6

var length := 13.0
var low := 0.85
var lamp: ShaderMaterial
var _reach := BoxShape3D.new()


static func create(arm_length: float, sweep_height: float, start: float, cycle: float, model_node: Node3D) -> Sweeper:
	var arm := Sweeper.new()
	arm.name = "Sweeper"
	arm.length = arm_length
	arm.low = sweep_height
	arm.offset = start
	arm.period = cycle
	arm.warning_event = &"sweeper_warning"
	arm.strike_event = &"sweeper_start"
	var shape := BoxShape3D.new()
	shape.size = Vector3(arm_length * 2.0, 0.8, 0.8)
	arm.add_shape(shape)
	arm._reach.size = Vector3(arm_length * 2.0, 1.0, 1.3)
	arm.add_child(model_node)
	return arm


func stage_at(clock: float) -> Stage:
	var t := phase(clock)
	if t < 0.0 or t >= WARN + SPIN:
		return Stage.IDLE
	return Stage.WARNING if t < WARN else Stage.ACTIVE


## Integral of a trapezoid speed curve, 0..1 over the spin.
static func _swept(t: float) -> float:
	t = clampf(t, 0.0, SPIN)
	var top := SPIN - EASE
	if t < EASE:
		return t * t / (2.0 * EASE) / top
	if t < SPIN - EASE:
		return (t - EASE * 0.5) / top
	var left := SPIN - t
	return 1.0 - left * left / (2.0 * EASE) / top


## Heading in radians. Every other cycle turns the other way.
func angle(clock: float) -> float:
	var cycle := floori(maxf(clock - offset, 0.0) / period)
	var done := TURNS if cycle % 2 else 0.0
	var part := _swept(phase(clock) - WARN) * TURNS if clock >= offset else 0.0
	return TAU * (done - part if cycle % 2 else done + part)


func height(clock: float) -> float:
	var t := phase(clock)
	if t < 0.0:
		return REST_HEIGHT
	var down := smoothstep(WARN - LIFT, WARN, t) * (1.0 - smoothstep(WARN + SPIN, WARN + SPIN + LIFT, t))
	return lerpf(REST_HEIGHT, low, down)


func apply_clock(clock: float) -> void:
	transform = Transform3D(Basis(Vector3.UP, angle(clock)), Vector3(0, height(clock), 0))
	if lamp:
		var stage := stage_at(clock)
		var level := 0.25
		if stage == Stage.WARNING:
			level = 1.0 if fmod(phase(clock), 0.4) < 0.22 else 0.15
		elif stage == Stage.ACTIVE:
			level = 1.0
		lamp.set_shader_parameter(&"level", level)


func strike() -> void:
	var speed := (angle(arena.clock + 0.05) - angle(arena.clock)) / 0.05
	if absf(speed) < 0.15:
		return
	for robot in hurt(_reach, global_transform, 14.0, 0.8):
		var arm := robot.global_position - global_position
		arm.y = 0.0
		var push := Vector3.UP.cross(arm) * speed
		robot.apply_central_impulse((push * 0.5 + Vector3.UP * 1.5) * robot.mass)


func danger(pos: Vector3, clock: float) -> float:
	var flat := Vector2(pos.x, pos.z)
	if flat.length() > length + 3.0 or pos.y > 4.0:
		return 0.0
	var inside := 1.0 - smoothstep(length, length + 3.0, flat.length())
	if stage_at(clock) == Stage.IDLE:
		return 0.1 * inside
	# Worst just ahead of the arm, less behind it.
	var turn := signf(angle(clock + WARN + 0.1) - angle(clock + WARN)) if stage_at(clock) == Stage.WARNING else signf(angle(clock + 0.05) - angle(clock))
	var heading := atan2(-pos.z, pos.x)
	var ahead := fposmod((heading - angle(clock)) * (turn if turn != 0.0 else 1.0), PI)
	return inside * maxf(1.0 - smoothstep(0.35, 1.3, ahead), 0.3)
