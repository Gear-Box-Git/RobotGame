class_name Presets
## Built-in robots, used by bots and as starting points in the builder.
##
## Heights: a small wheel hangs lower than the cell it sits in by 9 cm and a track by 5 cm, so
## they share a level with the chassis. A large wheel reaches 50 cm below its chassis level.

const UP := Vector3i(0, 1, 0)
const DOWN := Vector3i(0, -1, 0)
const RIGHT := Vector3i(1, 0, 0)
const FRONT := Vector3i(0, 0, -1)
const BACK := Vector3i(0, 0, 1)


## Fresh copies each call, so callers may edit them. The starter is always first.
static func all() -> Array[RobotBlueprint]:
	return [_starter(), _breaker(), _spatula(), _bulwark(), _phantom(), _hellmouth(), _ripsaw(), _stormcaller(),
		_longshot(), _dynamo(), _warthog()]


## Adds one part standing on the surface that `normal` points away from.
## With normal UP and spin 0 it faces the robot's front.
static func put(bp: RobotBlueprint, id: StringName, cell: Vector3i, normal := UP, paint := 0, spin := 0) -> void:
	bp.parts.append(RobotBlueprint.Placement.new(id, cell, RobotBlueprint.rot_from_normal(normal, spin), paint))


## Adds a part and its mirror image across the robot's middle plane.
static func pair(bp: RobotBlueprint, id: StringName, cell: Vector3i, normal := UP, paint := 0, spin := 0) -> void:
	assert(cell.x != 0, "A mirrored part must be off the middle")
	put(bp, id, cell, normal, paint, spin)
	var other := mirrored(RobotBlueprint.Placement.new(id, cell, RobotBlueprint.rot_from_normal(normal, spin), paint))
	bp.parts.append(other)


## The same part on the other side of the robot.
static func mirrored(part: RobotBlueprint.Placement) -> RobotBlueprint.Placement:
	var normal := RobotBlueprint.NORMALS[(part.rot >> 2) % 6]
	return RobotBlueprint.Placement.new(part.id, Vector3i(-part.cell.x, part.cell.y, part.cell.z),
		RobotBlueprint.rot_from_normal(Vector3i(-normal.x, normal.y, normal.z), -(part.rot & 3)), part.paint)


static func _new(robot_name: String, primary: String, secondary: String, accent: String, core: Vector3i) -> RobotBlueprint:
	var bp := RobotBlueprint.new()
	bp.name = robot_name
	bp.colors = [Color(primary), Color(secondary), Color(accent)]
	put(bp, &"core", core, UP, 2)
	return bp


## Cheap wheeled gunner with room to grow.
static func _starter() -> RobotBlueprint:
	var bp := _new("Starter", "d9472b", "2b2f36", "f2b632", Vector3i(0, 0, 0))
	put(bp, &"block", Vector3i(0, 0, -1))
	put(bp, &"block", Vector3i(0, 0, 1), UP, 1)
	pair(bp, &"beam", Vector3i(1, 0, 0))
	pair(bp, &"wheel_small", Vector3i(2, 0, -1), RIGHT, 1)
	pair(bp, &"wheel_small", Vector3i(2, 0, 1), RIGHT, 1)
	pair(bp, &"wedge", Vector3i(1, 0, -2), FRONT, 2)
	put(bp, &"wedge", Vector3i(0, 0, -2), FRONT, 2)
	pair(bp, &"machine_gun", Vector3i(1, 1, -1), UP, 1)
	put(bp, &"battery", Vector3i(0, 1, 1), UP, 2)
	return bp


## Two stacked drums between four big wheels. Spins them up on the way in and hits very hard.
static func _breaker() -> RobotBlueprint:
	var bp := _new("Breaker", "f07818", "23262b", "f4e9d8", Vector3i(0, 1, 0))
	for y: int in [1, 2]:
		put(bp, &"drum", Vector3i(0, y, -4), FRONT, 2)
		put(bp, &"block", Vector3i(0, y, -3), UP, 1)
	pair(bp, &"beam", Vector3i(1, 1, -2))
	pair(bp, &"beam", Vector3i(1, 1, 1))
	for z: int in [-2, -1, 1, 2]:
		put(bp, &"block", Vector3i(0, 1, z), UP, 1)
	pair(bp, &"wheel_large", Vector3i(2, 1, -2), RIGHT, 1)
	pair(bp, &"wheel_large", Vector3i(2, 1, 2), RIGHT, 1)
	pair(bp, &"wedge", Vector3i(1, 2, -3))
	put(bp, &"shield", Vector3i(0, 2, -1), UP, 2)
	pair(bp, &"battery", Vector3i(1, 2, 1), UP, 1)
	put(bp, &"gyro", Vector3i(0, 2, 1), UP, 1)
	pair(bp, &"thruster", Vector3i(1, 1, 3), BACK, 2)
	return bp


## Ground-hugging scoop: wedges lift the enemy onto two flippers, a scattergun covers them.
static func _spatula() -> RobotBlueprint:
	var bp := _new("Spatula", "2fa86a", "1f2d2a", "f3e04b", Vector3i(0, 0, 0))
	for x: int in [-1, 0, 1]:
		put(bp, &"wedge", Vector3i(x, 0, -4), FRONT, 2)
	pair(bp, &"beam", Vector3i(1, 0, -2))
	pair(bp, &"beam", Vector3i(1, 0, 1))
	pair(bp, &"flipper", Vector3i(1, 1, -3), UP, 2)
	for z: int in [-3, -2, -1, 1, 2]:
		put(bp, &"block", Vector3i(0, 0, z), UP, 1)
	for z: int in [-3, 0, 2]:
		pair(bp, &"wheel_small", Vector3i(2, 0, z), RIGHT, 1)
	put(bp, &"block", Vector3i(0, 1, 0))
	put(bp, &"shotgun", Vector3i(0, 2, 0), UP, 1)
	pair(bp, &"armor_block", Vector3i(1, 1, 0))
	put(bp, &"battery", Vector3i(0, 1, 1), UP, 1)
	put(bp, &"repair", Vector3i(0, 1, 2), UP, 2)
	pair(bp, &"thruster", Vector3i(1, 0, 3), BACK, 2)
	put(bp, &"gyro", Vector3i(0, 1, -1), UP, 1)
	return bp


## Slow armoured tank: a cannon on a turret mast with two machine guns beside it.
static func _bulwark() -> RobotBlueprint:
	var bp := _new("Bulwark", "6b7f3a", "33372c", "d8c48a", Vector3i(0, 0, 0))
	pair(bp, &"track", Vector3i(2, 0, 0), RIGHT, 1)
	pair(bp, &"armor_block", Vector3i(1, 0, -2))
	pair(bp, &"beam", Vector3i(1, 0, 0))
	put(bp, &"armor_block", Vector3i(0, 0, -2))
	put(bp, &"block", Vector3i(0, 0, -1), UP, 1)
	put(bp, &"block", Vector3i(0, 0, 1), UP, 1)
	put(bp, &"armor_block", Vector3i(0, 0, 2), UP, 1)
	pair(bp, &"wedge", Vector3i(1, 0, -3), FRONT)
	put(bp, &"wedge", Vector3i(0, 0, -3), FRONT)
	put(bp, &"armor_block", Vector3i(0, 1, 0))
	pair(bp, &"block", Vector3i(1, 1, 0))
	pair(bp, &"machine_gun", Vector3i(1, 2, 0), UP, 1)
	put(bp, &"cannon", Vector3i(0, 2, 0), UP, 2)
	pair(bp, &"battery", Vector3i(1, 1, 1), UP, 1)
	return bp


## Hover pods on swept arms, a laser on each front pod and one on the spine.
static func _phantom() -> RobotBlueprint:
	var bp := _new("Phantom", "5a4fd0", "1d1b33", "5ff0e6", Vector3i(0, 1, 0))
	for z: int in [-2, -1, 1, 2]:
		put(bp, &"block", Vector3i(0, 1, z), UP, 1 if z > 0 else 0)
	put(bp, &"wedge", Vector3i(0, 1, -3), FRONT, 2)
	for z: int in [-1, 2]:
		pair(bp, &"block", Vector3i(1, 1, z))
		pair(bp, &"block", Vector3i(2, 1, z))
	pair(bp, &"block", Vector3i(3, 1, -2))
	pair(bp, &"block", Vector3i(2, 1, -2))
	pair(bp, &"block", Vector3i(3, 1, 2))
	pair(bp, &"hover_pad", Vector3i(3, 0, -2), DOWN, 2)
	pair(bp, &"hover_pad", Vector3i(3, 0, 2), DOWN, 2)
	pair(bp, &"hover_pad", Vector3i(1, 0, -1), DOWN, 2)
	pair(bp, &"laser", Vector3i(3, 2, -2), UP, 1)
	put(bp, &"laser", Vector3i(0, 2, -1), UP, 1)
	pair(bp, &"battery", Vector3i(1, 2, 2), UP, 1)
	put(bp, &"battery", Vector3i(0, 2, 1), UP, 1)
	pair(bp, &"thruster", Vector3i(2, 1, 3), BACK, 2)
	return bp


## Three flame nozzles in a row under a raised hammer, on big wheels.
static func _hellmouth() -> RobotBlueprint:
	var bp := _new("Hellmouth", "b3261e", "2a1f1c", "ff9a2e", Vector3i(0, 1, 0))
	for z: int in [-3, -2]:
		put(bp, &"block", Vector3i(0, 1, z), UP, 1)
	pair(bp, &"beam", Vector3i(1, 1, -2))
	pair(bp, &"beam", Vector3i(1, 1, 1))
	put(bp, &"block", Vector3i(0, 1, -1), UP, 1)
	put(bp, &"block", Vector3i(0, 1, 1), UP, 1)
	put(bp, &"block", Vector3i(0, 1, 2), UP, 1)
	pair(bp, &"spike", Vector3i(1, 1, -4), FRONT, 2)
	put(bp, &"spike", Vector3i(0, 1, -4), FRONT, 2)
	for x: int in [-1, 0, 1]:
		put(bp, &"flamethrower", Vector3i(x, 2, -3), UP, 1)
	pair(bp, &"wheel_large", Vector3i(2, 1, -2), RIGHT, 1)
	pair(bp, &"wheel_large", Vector3i(2, 1, 2), RIGHT, 1)
	put(bp, &"block", Vector3i(0, 2, -2))
	put(bp, &"hammer", Vector3i(0, 3, -2), UP, 2)
	pair(bp, &"block", Vector3i(1, 2, -1))
	pair(bp, &"battery", Vector3i(1, 2, 1), UP, 1)
	put(bp, &"battery", Vector3i(0, 2, 1), UP, 1)
	return bp


## A dart with three saws around its nose, spikes below them and three thrusters behind.
static func _ripsaw() -> RobotBlueprint:
	var bp := _new("Ripsaw", "f2c81e", "26282c", "e5383b", Vector3i(0, 0, 0))
	for z: int in [-3, -2, -1, 1, 2]:
		put(bp, &"block", Vector3i(0, 0, z), UP, 1 if absi(z) == 2 else 0)
	put(bp, &"block", Vector3i(0, 0, -4))
	pair(bp, &"beam", Vector3i(1, 0, -2))
	pair(bp, &"beam", Vector3i(1, 0, 1))
	pair(bp, &"spike", Vector3i(1, 0, -4), FRONT, 2)
	# The saws stick out past the bumper, or the spikes would keep them off the enemy.
	pair(bp, &"block", Vector3i(1, 1, -3))
	pair(bp, &"block", Vector3i(1, 1, -4))
	pair(bp, &"saw", Vector3i(2, 1, -4), RIGHT, 2)
	put(bp, &"saw", Vector3i(0, 1, -4), UP, 2)
	for z: int in [-2, 0, 2]:
		pair(bp, &"wheel_small", Vector3i(2, 0, z), RIGHT, 1)
	put(bp, &"armor_block", Vector3i(0, 1, -2))
	pair(bp, &"thruster", Vector3i(1, 0, 3), BACK, 2)
	put(bp, &"thruster", Vector3i(0, 0, 3), BACK, 2)
	pair(bp, &"battery", Vector3i(1, 1, 1), UP, 1)
	put(bp, &"shield", Vector3i(0, 1, 1), UP, 1)
	return bp


## Rockets from a raised rack at the back, one machine gun for whoever gets close.
static func _stormcaller() -> RobotBlueprint:
	var bp := _new("Stormcaller", "e8e6df", "39424e", "2f8fe0", Vector3i(0, 0, 0))
	for z: int in [-2, -1, 1, 2]:
		put(bp, &"block", Vector3i(0, 0, z), UP, 1)
	pair(bp, &"beam", Vector3i(1, 0, -1))
	pair(bp, &"beam", Vector3i(1, 0, 2))
	for z: int in [-2, 1, 3]:
		pair(bp, &"wheel_small", Vector3i(2, 0, z), RIGHT, 1)
	pair(bp, &"wedge", Vector3i(1, 0, -3), FRONT, 2)
	put(bp, &"wedge", Vector3i(0, 0, -3), FRONT, 2)
	put(bp, &"machine_gun", Vector3i(0, 1, -2), UP, 1)
	pair(bp, &"block", Vector3i(1, 1, 2))
	put(bp, &"block", Vector3i(0, 1, 2))
	put(bp, &"block", Vector3i(0, 2, 2))
	pair(bp, &"rocket_pod", Vector3i(1, 2, 2), UP, 2)
	put(bp, &"rocket_pod", Vector3i(0, 3, 2), UP, 2)
	pair(bp, &"battery", Vector3i(1, 1, 0), UP, 1)
	put(bp, &"battery", Vector3i(0, 1, 0), UP, 1)
	put(bp, &"shield", Vector3i(0, 1, 1), UP, 2)
	return bp


## Floating sniper: a railgun on the spine, plasma on the front pods for anyone who comes near.
static func _longshot() -> RobotBlueprint:
	var bp := _new("Longshot", "3d6f8e", "1b2329", "ffb13d", Vector3i(0, 1, 0))
	for z: int in [-3, -2, -1, 1, 2]:
		put(bp, &"block", Vector3i(0, 1, z), UP, 1 if z > 0 else 0)
	for x: int in [1, 2, 3]:
		pair(bp, &"block", Vector3i(x, 1, 1))
	pair(bp, &"block", Vector3i(1, 1, -3))
	pair(bp, &"lift_fan", Vector3i(3, 0, 1), DOWN, 1)
	pair(bp, &"hover_pad", Vector3i(1, 0, -3), DOWN, 1)
	put(bp, &"plow", Vector3i(0, 1, -4), FRONT, 2)
	put(bp, &"railgun", Vector3i(0, 2, -1), UP, 0)
	pair(bp, &"plasma", Vector3i(1, 2, -3), UP, 1)
	put(bp, &"reactor", Vector3i(0, 2, 1), UP, 2)
	put(bp, &"battery", Vector3i(0, 2, 2), UP, 1)
	return bp


## A spinning bar on the nose and two coils behind it. Everything near it suffers.
static func _dynamo() -> RobotBlueprint:
	var bp := _new("Dynamo", "1fa3a3", "20262e", "e9f27a", Vector3i(0, 0, 0))
	for z: int in [-3, -2, -1, 1, 2]:
		put(bp, &"block", Vector3i(0, 0, z), UP, 1)
	pair(bp, &"beam", Vector3i(1, 0, -2))
	pair(bp, &"beam", Vector3i(1, 0, 1))
	put(bp, &"plow", Vector3i(0, 0, -4), FRONT, 0)
	for z: int in [-3, 0, 2]:
		pair(bp, &"wheel_small", Vector3i(2, 0, z), RIGHT, 1)
	put(bp, &"blade", Vector3i(0, 1, -3), UP, 2)
	pair(bp, &"tesla", Vector3i(1, 1, 0), UP, 0)
	put(bp, &"gyro", Vector3i(0, 1, 0), UP, 1)
	put(bp, &"reactor", Vector3i(0, 1, 1), UP, 1)
	put(bp, &"battery", Vector3i(0, 1, 2), UP, 1)
	pair(bp, &"thruster", Vector3i(1, 0, 3), BACK, 2)
	return bp


## Tracked minelayer behind thick plates. Its mortar reaches those who hide.
static func _warthog() -> RobotBlueprint:
	var bp := _new("Warthog", "8a6a45", "2e2a26", "c9d64f", Vector3i(0, 0, 0))
	pair(bp, &"track", Vector3i(2, 0, 0), RIGHT, 1)
	put(bp, &"slab", Vector3i(0, 0, -2))
	put(bp, &"slab", Vector3i(0, 0, 2))
	pair(bp, &"beam", Vector3i(1, 0, 0))
	put(bp, &"block", Vector3i(0, 0, -1), UP, 1)
	put(bp, &"block", Vector3i(0, 0, 1), UP, 1)
	put(bp, &"plow", Vector3i(0, 0, -3), FRONT, 2)
	put(bp, &"shotgun", Vector3i(0, 1, -2), UP, 1)
	pair(bp, &"mine_layer", Vector3i(1, 1, -1))
	put(bp, &"block", Vector3i(0, 1, 0))
	put(bp, &"mortar", Vector3i(0, 2, 0), UP, 2)
	pair(bp, &"battery", Vector3i(1, 1, 1), UP, 1)
	put(bp, &"battery", Vector3i(0, 1, 1), UP, 1)
	put(bp, &"repair", Vector3i(0, 1, 2), UP, 2)
	return bp
