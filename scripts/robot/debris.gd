class_name RobotDebris
extends RigidBody3D
## A piece knocked off a robot. Looks only: it touches the world and nothing else, so every
## machine may simulate its own.

const LIFETIME := 4.5
const SHRINK := 0.6
const MAX_PIECES := 72

static var _pieces: Array[RobotDebris] = []

var _age := 0.0
var _life := LIFETIME
var _visual: Node3D


## Spawns a piece looking like `part` next to the robot. Safe during physics callbacks.
static func spawn(robot: Robot, part: Robot.PartState, velocity: Vector3, spin: Vector3) -> void:
	var piece := RobotDebris.new()
	piece.collision_layer = Layers.DEBRIS
	piece.collision_mask = Layers.WORLD
	piece.mass = part.def.mass
	piece.linear_velocity = velocity
	piece.angular_velocity = spin
	piece.angular_damp = 0.6
	piece._life = LIFETIME * randf_range(0.75, 1.15)
	# The original stays, hidden, because weapon and HUD code may still hold on to it.
	piece._visual = part.visual.duplicate(0) as Node3D
	piece._visual.transform = Transform3D.IDENTITY
	piece._visual.visible = true
	piece.add_child(piece._visual)
	var shape := CollisionShape3D.new()
	shape.shape = part.shape.shape
	var pose := part.placement.transform()
	shape.transform = pose.affine_inverse() * part.shape.transform
	piece.add_child(shape)
	piece.transform = robot.transform * pose
	robot.get_parent().add_child.call_deferred(piece)


func _enter_tree() -> void:
	reset_physics_interpolation()
	_pieces.append(self)
	if _pieces.size() > MAX_PIECES:
		_pieces.pop_front().queue_free()


func _exit_tree() -> void:
	_pieces.erase(self)


func _process(delta: float) -> void:
	_age += delta
	if _age >= _life:
		queue_free()
	elif _age > _life - SHRINK:
		_visual.scale = Vector3.ONE * maxf((_life - _age) / SHRINK, 0.01)
