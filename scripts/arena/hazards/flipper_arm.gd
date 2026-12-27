class_name FlipperArm
extends ArenaHazard
## Pinball flipper as long as a truck. It snaps round and throws whoever is in front of it up the table.

const WARN := 1.6
const SWING := 0.18
const HOLD := 0.5
const BACK := 1.0
const DAMAGE := 14.0
const KICK := 15.0

var length := 8.5
var lamp: ShaderMaterial
var _home: Transform3D
## Radians from local -X towards local +Z at rest, and how far it snaps back from there.
var _rest := 0.45
var _turn := 0.9
var _side := 1.0
var _reach := CylinderShape3D.new()


## `at` is the pivot on the floor, local -Z is where it throws. The arm points along local X times -`side`.
static func create(at: Transform3D, side: float, arm_length: float, start: float, cycle: float, model_node: Node3D) -> FlipperArm:
	var arm := FlipperArm.new()
	arm.name = "FlipperArm"
	arm._home = at
	arm._side = side
	arm.length = arm_length
	arm.offset = start
	arm.period = cycle
	arm.warning_event = &"flipper_warning"
	arm.strike_event = &"flipper_flip"
	var shape := BoxShape3D.new()
	shape.size = Vector3(arm_length, 1.1, 1.0)
	arm.add_shape(shape, Transform3D(Basis.IDENTITY, Vector3(-side * arm_length * 0.5, 0.57, 0)))
	arm._reach.radius = arm_length + 0.6
	arm._reach.height = 2.0
	arm.add_child(model_node)
	return arm


func stage_at(clock: float) -> Stage:
	var t := phase(clock)
	if t < 0.0 or t >= WARN + SWING + HOLD:
		return Stage.IDLE
	return Stage.WARNING if t < WARN else Stage.ACTIVE


## 0 at rest, 1 when thrown.
func swing(clock: float) -> float:
	var t := phase(clock) - WARN
	if t < 0.0:
		return 0.0
	return clampf(t / SWING, 0.0, 1.0) * (1.0 - smoothstep(SWING + HOLD, SWING + HOLD + BACK, t))


func apply_clock(clock: float) -> void:
	transform = _home * Transform3D(Basis(Vector3.UP, _side * (_rest - _turn * swing(clock))), Vector3.ZERO)
	# A solid arm this fast would shoot robots through walls; strike() throws them instead.
	collision_layer = 0 if stage_at(clock) == Stage.ACTIVE else Layers.WORLD
	if lamp:
		var level := 0.15
		if stage_at(clock) == Stage.WARNING:
			level = 1.0 if fmod(phase(clock), 0.32) < 0.18 else 0.15
		elif stage_at(clock) == Stage.ACTIVE:
			level = 1.0
		lamp.set_shader_parameter(&"level", level)


## Distance outside the area the arm sweeps, 0 inside.
func _gap(pos: Vector3) -> float:
	var local := _home.affine_inverse() * pos
	var flat := Vector2(-local.x * _side, local.z)
	var heading := clampf(flat.angle(), _rest - _turn, _rest)
	var along := Vector2.from_angle(heading)
	return flat.distance_to(along * clampf(flat.dot(along), 0.0, length))


func strike() -> void:
	if phase(arena.clock) > WARN + SWING + 0.05:
		return
	var here := arena.global_transform * _home
	var touched := robots_in(_reach, here.translated_local(Vector3.UP))
	for robot in touched:
		var pos := arena.global_transform.affine_inverse() * robot.global_position
		if _gap(pos) > robot.reach * 0.6 + 0.5 or not may_hit(robot, 1.5):
			continue
		var part := touched[robot]
		robot.apply_damage(part, DAMAGE, 0, robot.parts[part].shape.global_position)
		# The tip moves faster than the pivot.
		var far := clampf(robot.global_position.distance_to(here.origin) / length, 0.4, 1.0)
		robot.apply_central_impulse((-here.basis.z * KICK * far + Vector3.UP * 3.0) * robot.mass)


func event_position() -> Vector3:
	return arena.global_transform * (_home * Vector3(-_side * length * 0.6, 0, 0))


func danger(pos: Vector3, clock: float) -> float:
	if pos.y > 3.0:
		return 0.0
	var near := 1.0 - smoothstep(1.2, 3.4, _gap(pos))
	var t := phase(clock)
	var soon := (t >= 0.0 and t < WARN + SWING + HOLD) or t > period - 0.8 or (t < 0.0 and t > -0.8)
	return near * (1.0 if soon else 0.25)
