class_name Conveyor
extends ArenaHazard
## Belt that carries whatever stands on it along its local -Z. Always on and harmless by itself:
## wheels and loose parts feel the speed of the ground they touch.

const LIP := 0.03


static func create(at: Transform3D, size: Vector2, speed: float) -> Conveyor:
	var belt := Conveyor.new()
	belt.name = "Conveyor"
	belt.transform = at
	belt.constant_linear_velocity = -at.basis.z * speed
	var shape := BoxShape3D.new()
	shape.size = Vector3(size.x, 0.4, size.y)
	belt.add_shape(shape, Transform3D(Basis.IDENTITY, Vector3(0, LIP - 0.2, 0)))
	return belt
