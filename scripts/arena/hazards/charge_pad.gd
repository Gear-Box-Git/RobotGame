class_name ChargePad
extends ArenaHazard
## Refills a robot's energy while its light column burns. It works on a timetable instead of
## being picked up, so every machine shows the same state without extra network traffic.

const RATE := 45.0

var lamp: ShaderMaterial
var column: Node3D
var burn := 7.0
var _shape := CylinderShape3D.new()


static func create(at: Vector3, radius: float, start: float, cycle: float) -> ChargePad:
	var pad := ChargePad.new()
	pad.name = "ChargePad"
	pad.position = at
	pad.offset = start
	pad.period = cycle
	pad.collision_layer = 0
	pad.strike_event = &"charge_pad_on"
	pad._shape.radius = radius
	pad._shape.height = 2.4
	return pad


func stage_at(clock: float) -> Stage:
	var t := phase(clock)
	return Stage.ACTIVE if t >= 0.0 and t < burn else Stage.IDLE


func apply_clock(clock: float) -> void:
	var t := phase(clock)
	var on := smoothstep(0.0, 0.4, t) * (1.0 - smoothstep(burn - 0.8, burn, t)) if t >= 0.0 else 0.0
	if lamp:
		lamp.set_shader_parameter(&"level", 0.12 + 0.88 * on)
	if column:
		column.visible = on > 0.01
		column.scale = Vector3(1, maxf(on, 0.01), 1)


func strike() -> void:
	for robot in robots_in(_shape, global_transform * Transform3D(Basis.IDENTITY, Vector3.UP * 1.2)):
		if robot.energy < robot.energy_max:
			robot.energy = minf(robot.energy + RATE * get_physics_process_delta_time(), robot.energy_max)
			if may_hit(robot, 1.5):
				GameEvents.arena_event.emit(&"charge", global_position)
