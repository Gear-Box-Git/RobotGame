class_name BlastCharge
extends ArenaHazard
## Buried charge: a ring on the ground blinks faster and faster, then the ground goes up.

const WARN := 3.0
const RADIUS := 4.2

var lamp: ShaderMaterial
var _at: Vector3
var _sphere := SphereShape3D.new()
var _blown := false


static func create(at: Vector3, start: float, cycle: float) -> BlastCharge:
	var charge := BlastCharge.new()
	charge.name = "BlastCharge"
	charge._at = at
	charge.position = at
	charge.offset = start
	charge.period = cycle
	charge.collision_layer = 0
	charge.warning_event = &"blast_warning"
	charge.strike_event = &"blast"
	charge._sphere.radius = RADIUS
	return charge


func stage_at(clock: float) -> Stage:
	var t := phase(clock)
	if t < 0.0 or t >= WARN + 0.4:
		return Stage.IDLE
	return Stage.WARNING if t < WARN else Stage.ACTIVE


func apply_clock(clock: float) -> void:
	if lamp == null:
		return
	var level := 0.12
	var t := phase(clock)
	if stage_at(clock) == Stage.WARNING:
		# Blink rate climbs from 2 to 9 per second.
		var beats := 2.0 * t + 7.0 * t * t / (2.0 * WARN)
		level = 1.0 if fmod(beats, 1.0) < 0.55 else 0.12
	lamp.set_shader_parameter(&"level", level)


func tick(delta: float) -> void:
	super(delta)
	if _stage != Stage.ACTIVE:
		_blown = false


func strike() -> void:
	if _blown:
		return
	_blown = true
	GameEvents.explosion.emit(global_position + Vector3.UP * 0.4, RADIUS, &"shell")
	var touched := robots_in(_sphere, global_transform)
	for robot in touched:
		var part := touched[robot]
		var at := robot.parts[part].shape.global_position
		var fall := clampf(1.25 - at.distance_to(global_position) / RADIUS, 0.25, 1.0)
		robot.apply_damage(part, 80.0 * fall, 0, at)
		var away := robot.global_position - global_position
		away.y = 0.0
		robot.apply_central_impulse((away.normalized() * 4.0 + Vector3.UP * 5.5) * fall * robot.mass)


func danger(pos: Vector3, clock: float) -> float:
	var near := 1.0 - smoothstep(RADIUS, RADIUS + 3.0, pos.distance_to(_at))
	return near * (1.0 if stage_at(clock) != Stage.IDLE else 0.1)
