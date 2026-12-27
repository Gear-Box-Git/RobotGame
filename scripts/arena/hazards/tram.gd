class_name Tram
extends ArenaHazard
## Tram that crosses the arena in one go and waits outside its walls until it comes back the other way.

const WARN := 3.5
const SPEED := 20.0
const EASE := 1.0
const DAMAGE := 45.0
## Seconds ahead of its nose that count as dangerous.
const LOOK := 1.6

var size := Vector3(3.0, 3.2, 16.0)
var lamp: ShaderMaterial
var _home: Transform3D
var _reach := BoxShape3D.new()
var _half_way := 70.0


## Runs along local Z of `at`, from `half_way` metres on one side to as many on the other.
static func create(at: Transform3D, car: Vector3, half_way: float, start: float, cycle: float, model_node: Node3D) -> Tram:
	var tram := Tram.new()
	tram.name = "Tram"
	tram._home = at
	tram.size = car
	tram._half_way = half_way
	tram.offset = start
	tram.period = cycle
	tram.warning_event = &"tram_warning"
	tram.strike_event = &"tram_pass"
	# Pointed at both ends, so that it shoves robots aside instead of pinning them.
	var hull := PackedVector3Array()
	for y: float in [-0.5, 0.5]:
		for z: float in [-1.0, 1.0]:
			hull.append(Vector3(0, y * car.y, z * car.z * 0.5))
			for x: float in [-0.5, 0.5]:
				hull.append(Vector3(x * car.x, y * car.y, z * (car.z * 0.5 - 1.6)))
	var shape := ConvexPolygonShape3D.new()
	shape.points = hull
	tram.add_shape(shape)
	tram._reach.size = car + Vector3(0.6, 0.0, 1.2)
	tram.add_child(model_node)
	return tram


func run_time() -> float:
	return _half_way * 2.0 / SPEED + EASE


func stage_at(clock: float) -> Stage:
	var t := phase(clock)
	if t < 0.0 or t >= WARN + run_time():
		return Stage.IDLE
	return Stage.WARNING if t < WARN else Stage.ACTIVE


## +1 or -1: the way along local Z that it goes in this cycle.
func heading(clock: float) -> float:
	return 1.0 if floori(maxf(clock - offset, 0.0) / period) % 2 == 0 else -1.0


## Where its middle is along local Z.
func place(clock: float) -> float:
	var t := clampf(phase(clock) - WARN, 0.0, run_time())
	var left := run_time() - t
	var gone := t - EASE * 0.5
	if t < EASE:
		gone = t * t / (2.0 * EASE)
	elif left < EASE:
		gone = run_time() - EASE - left * left / (2.0 * EASE)
	return heading(clock) * (gone * SPEED - _half_way)


func apply_clock(clock: float) -> void:
	transform = _home * Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.5 + 0.12, place(clock)))
	if lamp:
		var level := 0.1
		if stage_at(clock) != Stage.IDLE:
			level = 1.0 if fmod(phase(clock), 0.5) < 0.28 else 0.12
		lamp.set_shader_parameter(&"level", level)


func strike() -> void:
	for robot in hurt(_reach, global_transform, DAMAGE, 1.0):
		var local := global_transform.affine_inverse() * robot.global_position
		var side := global_basis.x * (1.0 if local.x >= 0.0 else -1.0)
		var along := global_basis.z * heading(arena.clock)
		robot.apply_central_impulse((side * 9.0 + along * 3.0 + Vector3.UP * 3.5) * robot.mass)


func event_position() -> Vector3:
	return arena.global_transform * _home.origin


func danger(pos: Vector3, clock: float) -> float:
	var local := _home.affine_inverse() * pos
	var gap := absf(local.x) - size.x * 0.5
	if gap > 3.0 or local.y > size.y + 1.0:
		return 0.0
	var near := 1.0 - smoothstep(0.8, 2.6, gap)
	if stage_at(clock) == Stage.IDLE:
		return 0.1 * near
	var ahead := (local.z - place(clock)) * heading(clock) - size.z * 0.5
	return near * (1.0 if ahead > -size.z - 1.0 and ahead < SPEED * LOOK else 0.1)
