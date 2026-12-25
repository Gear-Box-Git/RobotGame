class_name FloorSaw
extends ArenaHazard
## Disc that rises through a slot in the floor, runs along it and sinks again.

const RADIUS := 1.5
const RISE := 1.15
const WARN := 1.6
const UP := 3.4
const MOVE := 0.35

var slot := 6.0
var lamp: ShaderMaterial
var _home: Transform3D
var _disc: Node3D
var _reach := BoxShape3D.new()


## `at` lies on the floor; the slot runs along its local X.
static func create(at: Transform3D, slot_length: float, start: float, cycle: float, steel: Material) -> FloorSaw:
	var saw := FloorSaw.new()
	saw.name = "FloorSaw"
	saw._home = at
	saw.slot = slot_length
	saw.offset = start
	saw.period = cycle
	saw.warning_event = &"saw_warning"
	saw.strike_event = &"saw_up"
	var shape := CylinderShape3D.new()
	shape.radius = RADIUS
	shape.height = 0.16
	saw.add_shape(shape, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
	saw._reach.size = Vector3(RADIUS * 1.75, RISE + 0.1, 0.5)
	saw._disc = ArenaKit.model(func(kit: ArenaKit) -> void: _build_disc(kit, steel))
	saw.add_child(saw._disc)
	return saw


static func _build_disc(kit: ArenaKit, steel: Material) -> void:
	var flat := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	kit.cylinder(steel, flat, RADIUS - 0.14, RADIUS - 0.14, 0.09, Color(0.75, 0.76, 0.8), 32)
	kit.cylinder(steel, flat, 0.42, 0.42, 0.2, Color(0.25, 0.25, 0.28), 16)
	const TEETH := 20
	for i in TEETH:
		var a := TAU * i / TEETH
		var at := func(r: float, angle: float, z: float) -> Vector3: return Vector3(cos(angle) * r, sin(angle) * r, z)
		var step := TAU / TEETH
		for side: float in [0.05, -0.05]:
			var p: Vector3 = at.call(RADIUS - 0.16, a, side)
			var q: Vector3 = at.call(RADIUS - 0.16, a + step, side)
			var tip: Vector3 = at.call(RADIUS + 0.05, a + step * 0.15, 0.0)
			if side > 0.0:
				kit.quad(steel, p, q, tip, tip, Color(0.95, 0.95, 1.0))
			else:
				kit.quad(steel, q, p, tip, tip, Color(0.95, 0.95, 1.0))


func stage_at(clock: float) -> Stage:
	var t := phase(clock)
	if t < 0.0 or t >= WARN + UP:
		return Stage.IDLE
	return Stage.WARNING if t < WARN else Stage.ACTIVE


func apply_clock(clock: float) -> void:
	var t := phase(clock)
	var height := 0.0
	if t >= 0.0 and t < WARN:
		# The tips show through the slot as the motor starts.
		height = 0.1 * smoothstep(0.0, 0.6, t)
	elif t >= WARN and t < WARN + UP:
		var s := t - WARN
		height = lerpf(0.1, RISE, smoothstep(0.0, MOVE, s)) * (1.0 - smoothstep(UP - MOVE, UP, s))
	var travel := (slot - RADIUS * 2.0) * 0.5
	var run := 0.0
	if t >= WARN:
		run = clampf((t - WARN - MOVE) / (UP - MOVE * 2.0), 0.0, 1.0)
	var along := -cos(run * TAU) * travel
	transform = _home * Transform3D(Basis.IDENTITY, Vector3(along, height - RADIUS - 0.06, 0))
	_disc.rotation.z = -fmod(clock * 23.0, TAU)
	_disc.visible = height > 0.0
	if lamp:
		var level := 0.12
		if t >= 0.0 and t < WARN:
			level = 1.0 if fmod(t, 0.3) < 0.17 else 0.15
		elif t >= WARN and t < WARN + UP:
			level = 1.0
		lamp.set_shader_parameter(&"level", level)


func strike() -> void:
	var at := Transform3D(transform.basis, transform.origin)
	at.origin.y = _home.origin.y + RISE * 0.5
	if phase(arena.clock) > WARN + UP - MOVE:
		return
	for robot in hurt(_reach, arena.global_transform * at, 26.0, 0.3):
		var away := robot.global_position - global_position
		away.y = 0.0
		robot.apply_central_impulse((away.normalized() * 1.6 + Vector3.UP * 1.4) * robot.mass)


func event_position() -> Vector3:
	return arena.global_transform * _home.origin


func danger(pos: Vector3, clock: float) -> float:
	var local := _home.affine_inverse() * pos
	if absf(local.y) > 4.0:
		return 0.0
	var gap := Vector2(maxf(absf(local.x) - slot * 0.5, 0.0), local.z).length()
	var near := 1.0 - smoothstep(1.2, 4.0, gap)
	var t := phase(clock)
	# Look ahead long enough to drive off the slot before it opens.
	var soon := t >= 0.0 and t < WARN + UP or t > period - 0.8 or (t < 0.0 and t > -0.8)
	return near * (1.0 if soon else 0.25)
