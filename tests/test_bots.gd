extends TestCase
## Bots drive a simple stand-in for the physics here, stepped by hand, so that these tests
## check decisions only and do not run in real time.

const TICK := 1.0 / 60.0
const FAR := Vector3(0, 0.4, -16)


## A square floor over nothing, with a painted hazard.
class Platform:
	extends Arena
	var hazard := AABB()

	func danger_at(pos: Vector3, _with_hazards := true) -> float:
		return 1.0 if hazard.has_volume() and hazard.has_point(pos) else 0.0


var _bodies: Array[Robot] = []
var _brains: Array[BotBrain] = []
var _arena: Platform
var _mode: Variant


func _ready() -> void:
	_mode = Net.config.get("mode")
	Net.config["mode"] = "ffa"


func _exit_tree() -> void:
	Net.config["mode"] = _mode


func _platform(size: float) -> void:
	_arena = Platform.new()
	add_child(_arena)
	_box(Vector3(0, -0.5, 0), Vector3(size, 1, size))


func _box(pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = pos
	_arena.add_child(body)


func _preset(robot_name: String) -> RobotBlueprint:
	for bp in Presets.all():
		if bp.name == robot_name:
			return bp
	return null


func _robot(bp: RobotBlueprint, id: int, pos: Vector3, yaw := 0.0, team := 0) -> Robot:
	var robot := Robot.create(bp, id, bp.name, true)
	robot.set_physics_process(false)
	robot.freeze = true
	robot.team = team
	robot.controls_enabled = true
	robot.energy_max = 200.0
	robot.energy = 200.0
	add_child(robot)
	robot.global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	robot.force_update_transform()
	_bodies.append(robot)
	return robot


func _brain(robot: Robot, difficulty := BotBrain.Difficulty.HARD, seed_value := 7) -> BotBrain:
	var brain := BotBrain.new()
	brain.robot = robot
	brain.difficulty = difficulty
	brain.rng.seed = seed_value
	add_child(brain)
	_brains.append(brain)
	return brain


func _think() -> void:
	for brain in _brains:
		brain.think(TICK, _bodies, _arena)


## One tick of tank driving without mass or collisions.
func _step() -> void:
	_think()
	for brain in _brains:
		var robot := brain.robot
		var turn := move_toward(robot.angular_velocity.y, -robot.input.steer * 2.6, 12.0 * TICK)
		var facing := -robot.global_basis.z
		var speed := move_toward(robot.linear_velocity.dot(facing), robot.input.throttle * 14.0, 14.0 * TICK)
		var pose := robot.global_transform
		pose.basis = pose.basis.rotated(Vector3.UP, turn * TICK).orthonormalized()
		pose.origin += -pose.basis.z * speed * TICK
		robot.global_transform = pose
		robot.force_update_transform()
		robot.angular_velocity = Vector3(0, turn, 0)
		robot.linear_velocity = -pose.basis.z * speed


func test_steers_towards_the_target() -> void:
	_platform(80)
	for side: float in [-1.0, 1.0]:
		var robot := _robot(_preset("Ripsaw"), 1, Vector3(0, 0.4, 0))
		_robot(_preset("Starter"), 2, Vector3(12 * side, 0.4, -4))
		_brain(robot)
		_think()
		check(signf(robot.input.steer) == side, "steer %.2f for a target at %.0f" % [robot.input.steer, side])
		for body in _bodies:
			body.free()
		_bodies.clear()
		_brains.clear()


func test_styles_follow_the_parts() -> void:
	_platform(80)
	var expected := {"Starter": BotBrain.Style.CIRCLE, "Breaker": BotBrain.Style.CHARGE, "Spatula": BotBrain.Style.CHARGE,
		"Bulwark": BotBrain.Style.RANGE, "Phantom": BotBrain.Style.CIRCLE, "Hellmouth": BotBrain.Style.CHARGE,
		"Ripsaw": BotBrain.Style.CHARGE, "Stormcaller": BotBrain.Style.RANGE}
	for robot_name: String in expected:
		var brain := _brain(_robot(_preset(robot_name), 1, Vector3.ZERO))
		brain.think(TICK, _bodies, _arena)
		check_eq(brain.style, expected[robot_name], robot_name)


func test_every_preset_gets_into_its_position_and_attacks() -> void:
	_platform(120)
	for bp in Presets.all():
		var robot := _robot(bp, 1, Vector3(0, 0.4, 10), 2.0)
		var enemy := _robot(_preset("Bulwark"), 2, FAR)
		var brain := _brain(robot)
		var closest := INF
		var attacked := false
		var in_place := 0
		for i in 900:
			_step()
			var distance := robot.core_position().distance_to(enemy.core_position())
			closest = minf(closest, distance)
			attacked = attacked or robot.input.primary or robot.input.secondary
			if i >= 600 and distance > brain._preferred_range * 0.5 and distance < brain._preferred_range * 1.6 + 2.0:
				in_place += 1
		if brain.style == BotBrain.Style.CHARGE:
			check(closest < 2.5, "%s only got to %.1f m" % [bp.name, closest])
		else:
			check(in_place > 270, "%s kept its distance for %d of 300 ticks" % [bp.name, in_place])
		check(attacked or bp.name == "Ripsaw", "%s never attacked" % bp.name)
		check(robot.global_position.is_finite(), bp.name)
		robot.free()
		enemy.free()
		_bodies.clear()
		_brains.clear()


func test_never_drives_off_the_edge() -> void:
	_platform(30)
	for bp in Presets.all():
		var robot := _robot(bp, 1, Vector3(3, 0.4, 8), 1.0)
		# Bait beyond the edge, out of reach for the chargers.
		_robot(_preset("Starter"), 2, Vector3(4, 0.4, -24))
		_brain(robot, BotBrain.Difficulty.EASY)
		var farthest := 0.0
		for i in 900:
			_step()
			farthest = maxf(farthest, maxf(absf(robot.position.x), absf(robot.position.z)))
		check(farthest < 14.9, "%s reached %.1f of 15 m" % [bp.name, farthest])
		for body in _bodies:
			body.free()
		_bodies.clear()
		_brains.clear()


func test_goes_around_marked_danger() -> void:
	_platform(80)
	_arena.hazard = AABB(Vector3(-4, -1, -10), Vector3(8, 3, 6))
	var robot := _robot(_preset("Ripsaw"), 1, Vector3(0.5, 0.4, 8))
	var enemy := _robot(_preset("Bulwark"), 2, Vector3(0, 0.4, -20))
	_brain(robot)
	var closest := INF
	var inside := 0
	for i in 900:
		_step()
		inside += int(_arena.hazard.has_point(robot.position))
		closest = minf(closest, robot.position.distance_to(enemy.position))
	check_eq(inside, 0, "ticks inside the hazard")
	check(closest < 4.0, "came within %.1f m" % closest)


func test_drives_around_a_pole_and_out_of_a_dead_end() -> void:
	# A thin pole right in the way, then a pocket that opens away from the enemy.
	for walls: Array in [[AABB(Vector3(-0.2, 0, -4.2), Vector3(0.4, 4, 0.4))],
			[AABB(Vector3(-7, 0, -5), Vector3(14, 4, 1)), AABB(Vector3(-7, 0, -4), Vector3(1, 4, 9)), AABB(Vector3(6, 0, -4), Vector3(1, 4, 9))]]:
		_platform(60)
		for wall: AABB in walls:
			_box(wall.get_center(), wall.size)
		await physics_frames(2)
		_arena.routes.finish()
		for robot_name: String in ["Ripsaw", "Starter", "Bulwark"]:
			var robot := _robot(_preset(robot_name), 1, Vector3(0, 0.4, 3))
			var enemy := _robot(_preset("Bulwark"), 2, Vector3(0, 0.4, -24))
			var brain := _brain(robot, BotBrain.Difficulty.NORMAL)
			var nearest := INF
			var arrived := false
			for i in 900:
				_step()
				for wall: AABB in walls:
					var flat := Vector3(robot.position.x, wall.get_center().y, robot.position.z)
					nearest = minf(nearest, flat.distance_to(flat.clamp(wall.position, wall.end)))
				if brain._sight and robot.position.distance_to(enemy.position) < maxf(brain._preferred_range * 1.4, 4.0):
					arrived = true
					break
			check(arrived, "%s ended at %.1v behind %d walls" % [robot_name, robot.position, walls.size()])
			check(nearest > 0.9, "%s came within %.1f m of one of %d walls" % [robot_name, nearest, walls.size()])
			robot.free()
			enemy.free()
			_bodies.clear()
			_brains.clear()
		_arena.free()


func test_holds_fire_out_of_range_and_behind_walls() -> void:
	_platform(300)
	var robot := _robot(_preset("Starter"), 1, Vector3(0, 0.4, 0))
	var enemy := _robot(_preset("Starter"), 2, Vector3(0, 0.4, -100))
	_brain(robot)
	for i in 60:
		_think()
		check(not robot.input.primary, "fired from 100 m")
	enemy.global_position = Vector3(0, 0.4, -20)
	enemy.force_update_transform()
	var fired := false
	for i in 60:
		_think()
		fired = fired or robot.input.primary
	check(fired, "did not fire at 20 m")
	_box(Vector3(0, 2, -10), Vector3(20, 6, 1))
	await physics_frames(2)
	for i in 30:
		_think()
	for i in 60:
		_think()
		check(not robot.input.primary, "fired at a wall")


func test_leads_a_moving_target() -> void:
	_platform(120)
	var robot := _robot(_preset("Bulwark"), 1, Vector3(0, 0.4, 0))
	var enemy := _robot(_preset("Starter"), 2, Vector3(0, 0.4, -20))
	enemy.linear_velocity = Vector3(10, 0, 0)
	var brain := _brain(robot)
	_think()
	brain._error = Vector2.ZERO
	var cannon := brain._leading_gun()
	check_eq(cannon.def.id, &"cannon")
	var aim := brain._aim_point(cannon)
	# About 20 m at 55 m/s: the target moves on by some 3.8 m.
	check(aim.x > 3.0 and aim.x < 4.6, "leads by %.1f m" % aim.x)


func test_difficulty_changes_the_aim() -> void:
	_platform(120)
	var spread: Array[float] = []
	for level in 3:
		var robot := _robot(_preset("Starter"), 1, Vector3(0, 0.4, 0))
		var enemy := _robot(_preset("Bulwark"), 2, Vector3(0, 0.4, -20))
		_brain(robot, level as BotBrain.Difficulty)
		var sum := 0.0
		for i in 900:
			_think()
			sum += robot.input.aim.distance_to(enemy.core_position())
		spread.append(sum / 900.0)
		robot.free()
		enemy.free()
		_bodies.clear()
		_brains.clear()
	check(spread[0] > spread[1] * 1.5 and spread[1] > spread[2] * 1.5, "average miss %s" % [spread])


func test_rights_itself() -> void:
	_platform(60)
	var robot := _robot(_preset("Starter"), 1, Vector3(0, 1, 0))
	_robot(_preset("Bulwark"), 2, FAR)
	_brain(robot)
	_think()
	check(not robot.input.self_right, "righting while upright")
	robot.global_basis = Basis(Vector3.BACK, PI)
	robot.force_update_transform()
	var pressed := 0
	for i in 60:
		_think()
		pressed += int(robot.input.self_right)
	check(pressed > 10, "pressed for %d ticks" % pressed)


func test_backs_out_when_stuck() -> void:
	_platform(80)
	var robot := _robot(_preset("Ripsaw"), 1, Vector3(0, 0.4, 0))
	_robot(_preset("Bulwark"), 2, FAR)
	_brain(robot)
	var reversed := 0
	for i in 180:
		_think() # the robot does not move at all
		reversed += int(robot.input.throttle < -0.3)
	check(reversed > 20, "reversed for %d ticks" % reversed)


func test_contact_weapons_wait_for_contact() -> void:
	_platform(80)
	var robot := _robot(_preset("Spatula"), 1, Vector3(0, 0.4, 0))
	var enemy := _robot(_preset("Bulwark"), 2, Vector3(0, 0.4, -12))
	_brain(robot)
	for i in 60:
		_think()
		check(not robot.input.secondary, "flipped at nothing")
	enemy.global_position.z = -4.2
	enemy.force_update_transform()
	var flipped := false
	for i in 60:
		_think()
		flipped = flipped or robot.input.secondary
	check(flipped, "did not flip")


func test_drum_spins_up_on_approach() -> void:
	_platform(200)
	var robot := _robot(_preset("Breaker"), 1, Vector3(0, 0.4, 0))
	var enemy := _robot(_preset("Bulwark"), 2, Vector3(0, 0.4, -80))
	_brain(robot)
	_think()
	check(not robot.input.secondary, "spinning from 80 m away")
	enemy.global_position.z = -10
	enemy.force_update_transform()
	for i in 60:
		_think()
	check(robot.input.secondary, "not spinning at 10 m")


func test_teams() -> void:
	Net.config["mode"] = "teams"
	_platform(120)
	var robot := _robot(_preset("Starter"), 1, Vector3(0, 0.4, 0), 0.0, 1)
	var ally := _robot(_preset("Bulwark"), 2, Vector3(0, 0.4, -6), 0.0, 1)
	var enemy := _robot(_preset("Starter"), 3, Vector3(0, 0.4, -22), 0.0, 0)
	var brain := _brain(robot)
	await physics_frames(2)
	for i in 60:
		_think()
		check(not robot.input.primary, "fired through an ally")
	check(brain.target == enemy, "picked %s" % brain.target)
	ally.global_position.x = 15
	ally.force_update_transform()
	await physics_frames(2)
	var fired := false
	for i in 60:
		_think()
		fired = fired or robot.input.primary
	check(fired, "did not fire with the ally out of the way")


func test_goes_for_whoever_hurt_it() -> void:
	_platform(120)
	var robot := _robot(_preset("Starter"), 1, Vector3(0, 0.4, 0))
	var near := _robot(_preset("Starter"), 2, Vector3(0, 0.4, -14))
	var sniper := _robot(_preset("Phantom"), 3, Vector3(16, 0.4, 0))
	var brain := _brain(robot)
	_think()
	check(brain.target == near, "starts with the closest")
	GameEvents.hit.emit(1, 0, 10.0, Vector3.ZERO, 3)
	for i in 90:
		_think()
	check(brain.target == sniper, "ignores the attacker")


func test_changes_plan_when_its_guns_are_gone() -> void:
	_platform(80)
	var robot := _robot(_preset("Starter"), 1, Vector3(0, 0.4, 0))
	_robot(_preset("Bulwark"), 2, FAR)
	var brain := _brain(robot)
	_think()
	for part in robot.parts:
		if part.def.category == PartDef.Category.WEAPON:
			part.alive = false
	for i in 30:
		_think()
		if i > 0:
			check(not robot.input.primary, "fires a lost gun")
	check_eq(brain.style, BotBrain.Style.CHARGE)


func test_survives_freed_and_dead_robots() -> void:
	_platform(80)
	var robot := _robot(_preset("Starter"), 1, Vector3(0, 0.4, 0))
	var enemy := _robot(_preset("Bulwark"), 2, FAR)
	var brain := _brain(robot)
	_think()
	check(brain.target == enemy, "has a target")
	enemy.free()
	for i in 30:
		_think()
	check(brain.target == null, "keeps a freed target")
	check(not robot.input.primary, "fires at nothing")
	robot.controls_enabled = false
	_think()
	check_eq(robot.input.throttle, 0.0)
	robot.alive = false
	_think()
	robot.free()
	_think()
	brain.think(TICK, [] as Array[Robot], null)


func test_same_seed_same_fight() -> void:
	_platform(60)
	var runs: Array[String] = []
	for run in 2:
		var a := _robot(_preset("Phantom"), 1, Vector3(0, 0.4, 14))
		var b := _robot(_preset("Hellmouth"), 2, Vector3(0, 0.4, -14), PI)
		_brain(a, BotBrain.Difficulty.NORMAL, 3)
		_brain(b, BotBrain.Difficulty.NORMAL, 4)
		var trace := ""
		for i in 400:
			_step()
			if i % 40 == 0:
				trace += "%s %s %s;" % [a.global_position, b.global_position, a.input.to_array()]
		runs.append(trace)
		a.free()
		b.free()
		_bodies.clear()
		for brain in _brains:
			brain.free()
		_brains.clear()
	check_eq(runs[0], runs[1])
