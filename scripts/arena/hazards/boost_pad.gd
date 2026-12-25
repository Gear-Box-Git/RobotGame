class_name BoostPad
extends ArenaHazard
## Pad that shoves robots along its local -Z. Always on.

const TOP_SPEED := 23.0
const PUSH := 42.0

var _shape := BoxShape3D.new()


static func create(at: Transform3D, size: Vector2) -> BoostPad:
	var pad := BoostPad.new()
	pad.name = "BoostPad"
	pad.transform = at
	pad.collision_layer = 0
	pad._shape.size = Vector3(size.x, 2.4, size.y)
	return pad


func tick(delta: float) -> void:
	_time += delta
	var forward := -global_basis.z
	for robot in robots_in(_shape, global_transform * Transform3D(Basis.IDENTITY, Vector3.UP * 1.2)):
		var speed := robot.linear_velocity.dot(forward)
		# Robots driving against the arrows are not stopped, only slowed.
		if speed < TOP_SPEED:
			robot.apply_central_impulse(forward * minf(PUSH * delta, TOP_SPEED - speed) * robot.mass)
		if may_hit(robot, 1.2):
			GameEvents.arena_event.emit(&"boost", global_position)
