class_name Presets
## Built-in robots, used by bots and as starting points in the builder.

static func all() -> Array[RobotBlueprint]:
	var bp := RobotBlueprint.create_default()
	bp.name = "Starter"
	for x in [-1, 1]:
		var normal := Vector3i(x, 0, 0)
		bp.parts.append(RobotBlueprint.Placement.new(&"block", Vector3i(0, 2, x), 0))
		bp.parts.append(RobotBlueprint.Placement.new(&"machine_gun", Vector3i(0, 3, x), 0))
		for z in [-1, 1]:
			bp.parts.append(RobotBlueprint.Placement.new(&"wheel_small", Vector3i(x, 2, z), RobotBlueprint.rot_from_normal(normal, 0), 1))
	return [bp]
