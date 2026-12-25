class_name FakeRobot
extends Robot
## Stands in for Robot in match tests: a box that drives and replicates its transform.

static func make(bp: RobotBlueprint, id: int, robot_name: String, simulated: bool) -> Robot:
	var robot := FakeRobot.new()
	robot.name = "Robot_%d" % id if id >= 0 else "Bot_%d" % -id
	robot.blueprint = bp
	robot.robot_id = id
	robot.display_name = robot_name
	robot.simulate = simulated
	robot.collision_layer = Layers.ROBOTS
	robot.collision_mask = Layers.WORLD | Layers.ROBOTS
	robot.freeze = not simulated
	robot.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	robot.mass = 50.0
	for i in bp.parts.size():
		var part := PartState.new()
		part.index = i
		part.placement = bp.parts[i]
		part.def = part.placement.def()
		part.hp = part.def.hp
		robot.parts.append(part)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.5, 1.0, 1.5)
	shape.shape = box
	shape.position.y = Match.standing_height(bp) * -1.0 + 0.5
	robot.add_child(shape)
	return robot


## The real robot's _ready and _process expect a body built by Robot.create.
func _ready() -> void:
	pass


func _process(_delta: float) -> void:
	pass


func _physics_process(_delta: float) -> void:
	if simulate and alive and controls_enabled:
		linear_velocity = -global_basis.z * input.throttle * 5.0 + Vector3(0, linear_velocity.y, 0)


func apply_damage(part_index: int, amount: float, source_id: int, pos: Vector3) -> void:
	var part := parts[part_index]
	if not alive or not part.alive:
		return
	GameEvents.hit.emit(robot_id, part_index, minf(amount, part.hp), pos, source_id)
	part.hp -= amount
	if part.hp > 0.0:
		return
	destroy_parts(PackedInt32Array([part_index]))
	GameEvents.parts_destroyed.emit(robot_id, PackedInt32Array([part_index]), source_id)
	if part_index == blueprint.core_index():
		GameEvents.robot_destroyed.emit(robot_id, source_id, pos)


func destroy_parts(indices: PackedInt32Array) -> void:
	for index in indices:
		parts[index].alive = false
		parts[index].hp = 0.0
		if index == blueprint.core_index():
			alive = false


func health_fraction() -> float:
	var left := 0.0
	var total := 0.0
	for part in parts:
		left += part.hp
		total += part.def.hp
	return left / total


func get_snapshot() -> Array:
	return [global_transform, input.aim]


func apply_snapshot(data: Array, _time: float, _answered_tick := 0) -> void:
	global_transform = data[0]
	input.aim = data[1]
