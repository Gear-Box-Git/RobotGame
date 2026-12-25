class_name Crusher
extends ArenaHazard
## Piston that rams out of a wall and draws back slowly.

const WARN := 1.8
const OUT := 0.32
const HOLD := 0.5
const BACK := 1.6

var size := Vector3(6, 2.6, 1.6)
var stroke := 4.0
var lamp: ShaderMaterial
var _home: Transform3D
var _reach := BoxShape3D.new()


## `at` is on the floor in the wall plane; local -Z points into the arena.
static func create(at: Transform3D, head: Vector3, reach: float, start: float, cycle: float, model_node: Node3D) -> Crusher:
	var crusher := Crusher.new()
	crusher.name = "Crusher"
	crusher._home = at
	crusher.size = head
	crusher.stroke = reach
	crusher.offset = start
	crusher.period = cycle
	crusher.warning_event = &"crusher_warning"
	crusher.strike_event = &"crusher_slam"
	var shape := BoxShape3D.new()
	shape.size = head
	crusher.add_shape(shape)
	crusher._reach.size = Vector3(head.x, head.y, 0.9)
	crusher.add_child(model_node)
	return crusher


func stage_at(clock: float) -> Stage:
	var t := phase(clock)
	if t < 0.0 or t >= WARN + OUT + HOLD:
		return Stage.IDLE
	return Stage.WARNING if t < WARN else Stage.ACTIVE


func extension(clock: float) -> float:
	var t := phase(clock)
	if t < 0.0:
		return 0.0
	if t < WARN:
		# Draws back a touch and shudders while pressure builds.
		return -0.04 - 0.03 * sin(t * 40.0) * smoothstep(0.0, WARN, t)
	t -= WARN
	if t < OUT:
		return pow(t / OUT, 1.7)
	t -= OUT
	if t < HOLD:
		return 1.0
	return 1.0 - smoothstep(0.0, BACK, t - HOLD)


func apply_clock(clock: float) -> void:
	var out := extension(clock) * stroke
	transform = _home * Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.5 + 0.03, size.z * 0.5 - 0.1 - out))
	if lamp:
		var stage := stage_at(clock)
		var level := 0.1
		if stage == Stage.WARNING:
			level = 1.0 if fmod(phase(clock), 0.36) < 0.2 else 0.12
		elif stage == Stage.ACTIVE:
			level = 1.0
		lamp.set_shader_parameter(&"level", level)


func strike() -> void:
	if phase(arena.clock) > WARN + OUT + 0.1:
		return
	var front := global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0, -size.z * 0.5 - 0.2))
	# One blow per stroke.
	hurt(_reach, front, 70.0, 1.0)


func danger(pos: Vector3, clock: float) -> float:
	var local := _home.affine_inverse() * pos
	if local.y > size.y + 1.5:
		return 0.0
	var gap := Vector2(maxf(absf(local.x) - size.x * 0.5, 0.0), maxf(-local.z - stroke, 0.0)).length()
	var near := 1.0 - smoothstep(0.8, 3.5, gap)
	var t := phase(clock)
	var soon := (t >= 0.0 and t < WARN + OUT + HOLD + 0.3) or t > period - 0.8 or (t < 0.0 and t > -0.8)
	return near * (1.0 if soon else 0.25)
