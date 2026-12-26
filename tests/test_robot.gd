extends TestCase

const SPEEDUP := 8

var _events: Array[Array] = []


func _enter_tree() -> void:
	# The step stays 1/60 s, only more of them run per real second.
	Engine.physics_ticks_per_second = 60 * SPEEDUP
	Engine.time_scale = SPEEDUP
	Engine.max_physics_steps_per_frame = 64
	add_child(Arena.create(&"test"))
	GameEvents.parts_destroyed.connect(_on_parts_destroyed)
	GameEvents.robot_destroyed.connect(_on_robot_destroyed)
	GameEvents.hit.connect(_on_hit)


func _exit_tree() -> void:
	Engine.physics_ticks_per_second = 60
	Engine.time_scale = 1.0
	Engine.max_physics_steps_per_frame = 8
	GameEvents.parts_destroyed.disconnect(_on_parts_destroyed)
	GameEvents.robot_destroyed.disconnect(_on_robot_destroyed)
	GameEvents.hit.disconnect(_on_hit)


func _on_parts_destroyed(id: int, indices: PackedInt32Array, source: int) -> void:
	_events.append(["parts", id, indices, source])


func _on_robot_destroyed(id: int, killer: int, _pos: Vector3) -> void:
	_events.append(["dead", id, killer])


func _on_hit(id: int, part: int, amount: float, _pos: Vector3, source: int) -> void:
	_events.append(["hit", id, part, amount, source])


func _count(kind: String) -> int:
	return _events.filter(func(e: Array) -> bool: return e[0] == kind).size()


static func _part(id: StringName, cell: Vector3i, normal := Vector3i.UP) -> RobotBlueprint.Placement:
	return RobotBlueprint.Placement.new(id, cell, RobotBlueprint.rot_from_normal(normal, 0))


## Core 0, frame 1 and 2, wheels 3 to 6, then a tower: block 7, block 8, battery 9.
static func _car() -> RobotBlueprint:
	var bp := RobotBlueprint.create_default()
	for z: int in [-1, 1]:
		bp.parts.append(_part(&"block", Vector3i(0, 2, z)))
	for z: int in [-1, 1]:
		for x: int in [-1, 1]:
			bp.parts.append(_part(&"wheel_small", Vector3i(x, 2, z), Vector3i(x, 0, 0)))
	bp.parts.append(_part(&"block", Vector3i(0, 3, 0)))
	bp.parts.append(_part(&"block", Vector3i(0, 4, 0)))
	bp.parts.append(_part(&"battery", Vector3i(0, 5, 0)))
	return bp


static func _hover() -> RobotBlueprint:
	var bp := RobotBlueprint.create_default()
	for x: int in [-1, 1]:
		bp.parts.append(_part(&"block", Vector3i(x, 2, 0)))
		for z: int in [-1, 1]:
			bp.parts.append(_part(&"block", Vector3i(x, 2, z)))
			bp.parts.append(_part(&"hover_pad", Vector3i(x, 1, z), Vector3i.DOWN))
	return bp


func _spawn(bp: RobotBlueprint, id := 1, simulated := true, at := Transform3D.IDENTITY) -> Robot:
	check_eq(bp.validate(), PackedStringArray(), "test design")
	var robot := Robot.create(bp, id, "Test", simulated)
	add_child(robot)
	robot.place_on_ground(at)
	robot.controls_enabled = true
	return robot


func test_rests_level_and_still() -> void:
	var robot := _spawn(_car())
	await physics_frames(90)
	var before := robot.position
	await physics_frames(60)
	check(robot.basis.y.y > 0.999, "level, up is %s" % robot.basis.y)
	check(robot.position.distance_to(before) < 0.005, "moved %s" % (robot.position - before))
	check_eq(robot.drive.grounded_feet, 4, "wheels on the ground")
	check(absf(robot.drive.units[0].feet[0].ground_distance - 0.34) < 0.02, "wheel height")


func test_drives_forward_and_stops() -> void:
	var robot := _spawn(_car())
	await physics_frames(30)
	robot.input.throttle = 1.0
	await physics_frames(90)
	check(-robot.linear_velocity.z > 9.0, "speed after 1.5 s: %s" % robot.linear_velocity)
	check(robot.basis.y.y > 0.98, "stays level")
	robot.controls_enabled = false
	await physics_frames(150)
	check(robot.linear_velocity.length() < 0.1, "brakes without controls: %s" % robot.linear_velocity)
	robot.controls_enabled = true
	robot.input.throttle = -1.0
	await physics_frames(60)
	check(robot.linear_velocity.z > 4.0, "reverses: %s" % robot.linear_velocity)


func test_positive_steer_turns_right_without_flipping() -> void:
	var robot := _spawn(_car())
	robot.input.steer = 1.0
	await physics_frames(30)
	check((-robot.basis.z).x > 0.4, "on the spot, facing %s" % -robot.basis.z)
	robot.input.steer = 0.0
	robot.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, robot.position.y, 20))
	robot.angular_velocity = Vector3.ZERO
	robot.input.throttle = 1.0
	await physics_frames(75)
	robot.input.steer = 1.0
	var level := 1.0
	for i in 60:
		await physics_frames(1)
		level = minf(level, robot.basis.y.y)
	check(robot.position.x > 2.0, "at speed, position %s" % robot.position)
	check(level > 0.85, "lowest up.y %f" % level)


func test_hover_floats_and_moves() -> void:
	var robot := _spawn(_hover())
	await physics_frames(120)
	check(robot.basis.y.y > 0.99, "level")
	check(absf(robot.linear_velocity.y) < 0.05, "steady")
	check(absf(robot.position.y + 0.5 - 0.9) < 0.1, "pads at %f" % (robot.position.y + 0.5))
	robot.input.throttle = 1.0
	await physics_frames(90)
	check(-robot.linear_velocity.z > 9.0, "speed %s" % robot.linear_velocity)
	check(robot.basis.y.y > 0.95, "level while moving")


func test_thruster_uses_energy() -> void:
	var bp := _car()
	bp.parts.append(_part(&"thruster", Vector3i(0, 2, 2), Vector3i(0, 0, 1)))
	var robot := _spawn(bp)
	robot.input.boost = true
	await physics_frames(60)
	check(robot.boosting, "boosting")
	check(robot.linear_velocity.z < -5.0, "pushes forward: %s" % robot.linear_velocity)
	check(robot.energy < robot.energy_max - 3.0, "energy %f" % robot.energy)


func test_self_right_from_upside_down() -> void:
	var robot := _spawn(_car())
	robot.global_transform = Transform3D(Basis(Vector3.BACK, PI), Vector3(0, 3.5, 0))
	await physics_frames(120)
	check(robot.basis.y.y < 0.6, "starts tipped over")
	robot.input.self_right = true
	await physics_frames(2)
	robot.input.self_right = false
	check(robot.drive.righting_cooldown > 1.0, "cooldown runs")
	await physics_frames(150)
	check(robot.basis.y.y > 0.99, "upright, up is %s" % robot.basis.y)


func test_mass_properties_follow_the_parts() -> void:
	var robot := _spawn(_car())
	check_eq(robot.mass, robot.blueprint.total_mass())
	check_eq(robot.energy_max, 160.0)
	robot.destroy_parts(PackedInt32Array([9]))
	check_eq(robot.energy_max, 100.0)
	check(is_equal_approx(robot.mass, robot.blueprint.total_mass() - 24.0), "mass %f" % robot.mass)
	check(robot.center_of_mass.y < 1.25, "centre drops to %s" % robot.center_of_mass)


func test_damage_detaches_what_is_cut_off() -> void:
	var robot := _spawn(_car())
	robot.apply_damage(7, 30.0, 2, Vector3.ZERO)
	check(robot.parts[7].alive and is_equal_approx(robot.parts[7].hp, 40.0), "damaged only")
	robot.apply_damage(7, 100.0, 2, Vector3.ZERO)
	check_eq(_events[0], ["hit", 1, 7, 30.0, 2])
	check_eq(_events[1], ["hit", 1, 7, 40.0, 2])
	check_eq(_events[2], ["parts", 1, PackedInt32Array([7, 8, 9]), 2])
	check(robot.alive and not robot.parts[9].alive and robot.parts[1].alive, "only the tower is gone")
	robot.destroy_parts(PackedInt32Array([7, 8, 99, -1]))
	check_eq(_count("parts"), 1, "repeating announces nothing")
	await physics_frames(3)
	check(robot.parts[8].shape.disabled, "shape is off")
	check_eq(get_children().filter(func(n: Node) -> bool: return n is RobotDebris).size(), 3, "debris")


func test_core_death_happens_once_and_credits_the_attacker() -> void:
	var robot := _spawn(_car())
	var deaths: Array[int] = []
	robot.died.connect(func(killer: int) -> void: deaths.append(killer))
	robot.apply_damage(1, 5.0, 7, Vector3.ZERO)
	robot.apply_damage(0, 1000.0, 0, Vector3.ZERO)
	robot.apply_damage(0, 1000.0, 3, Vector3.ZERO)
	robot.kill(3)
	check_eq(deaths, [7] as Array[int])
	check_eq(_count("dead"), 1)
	check(not robot.alive and robot.health_fraction() == 0.0, "nothing left")
	await physics_frames(5)


func test_explodes_without_drive_and_weapons() -> void:
	var bp := _car()
	bp.parts.append(_part(&"saw", Vector3i(0, 3, 1)))
	bp.parts.append(_part(&"thruster", Vector3i(0, 3, -1)))
	var wheels := PackedInt32Array([3, 4, 5, 6])
	var server := _spawn(bp)
	var client := _spawn(bp, 1, false, Transform3D(Basis.IDENTITY, Vector3(9, 0, 9)))
	client.apply_snapshot(server.get_snapshot(), 100.0)
	server.destroy_parts(wheels)
	check(server.alive, "a saw and a thruster are left")
	server.apply_damage(10, 1000.0, 2, Vector3.ZERO)
	check(server.alive and server.can_fight(), "a thruster still moves it")
	server.apply_damage(11, 1000.0, 2, Vector3.ZERO)
	check(not server.alive, "nothing left to fight with")
	check_eq(_events[-1], ["dead", 1, 2], "the attacker gets the kill")
	check_eq(_count("dead"), 1)
	client.destroy_parts(_events[-2][2])
	client.apply_snapshot(server.get_snapshot(), 100.1)
	check(not client.alive, "clients see it too")

	var armed := _spawn(bp, 3, true, Transform3D(Basis.IDENTITY, Vector3(-9, 0, 0)))
	armed.destroy_parts(PackedInt32Array([3, 4, 5, 6, 11]))
	check(armed.alive, "a weapon alone keeps it in")
	# The saw goes because the frame under it does.
	armed.apply_damage(2, 1000.0, 1, Vector3.ZERO)
	check(not armed.alive, "cut off counts as lost")
	await physics_frames(3)


func test_unarmed_robot_explodes_with_its_last_wheel() -> void:
	var robot := _spawn(_car())
	robot.destroy_parts(PackedInt32Array([3, 4, 5]))
	check(robot.alive, "one wheel left")
	robot.destroy_parts(PackedInt32Array([6]))
	check(not robot.alive, "no wheel left")
	var plain := _spawn(RobotBlueprint.create_default(), 2, true, Transform3D(Basis.IDENTITY, Vector3(9, 0, 0)))
	check(plain.alive and not plain.can_fight(), "built with neither, it lives until its core goes")
	await physics_frames(3)


func test_blame_expires() -> void:
	var robot := _spawn(_car())
	robot.apply_damage(1, 5.0, 7, Vector3.ZERO)
	check_eq(robot.last_attacker_id, 7)
	await physics_frames(int(Robot.ATTRIBUTION_TIME * 60.0) + 5)
	check_eq(robot.last_attacker_id, 0)


func test_blast_hits_each_part_once_by_distance() -> void:
	var robot := _spawn(_car())
	var at := robot.global_transform * Vector3(0, 2.8, 0)
	robot.apply_blast(at, 1.0, 40.0, 0.0, 2)
	check(robot.parts[9].hp < 60.0 and robot.parts[9].hp > 19.0, "battery %f" % robot.parts[9].hp)
	check(robot.parts[8].hp > robot.parts[8].def.hp - 40.0 and robot.parts[8].hp < robot.parts[8].def.hp, "block below")
	check_eq(robot.parts[0].hp, robot.parts[0].def.hp, "core out of reach")
	check_eq(_count("hit"), 1)
	robot.apply_blast(at, 2.0, 0.0, 800.0, 2)
	await physics_frames(2)
	check(robot.linear_velocity.y < 0.5 and robot.linear_velocity.is_finite(), "pushed down, not up")


func test_shield_and_repair() -> void:
	var bp := _car()
	bp.parts.append(_part(&"shield", Vector3i(0, 3, -1)))
	bp.parts.append(_part(&"repair", Vector3i(0, 3, 1)))
	var robot := _spawn(bp)
	check_eq(robot.shield, 120.0)
	robot.apply_damage(1, 100.0, 2, Vector3.ZERO)
	check_eq(robot.parts[1].hp, 70.0, "shield absorbs")
	robot.apply_damage(1, 40.0, 2, Vector3.ZERO)
	check_eq(robot.parts[1].hp, 50.0, "rest goes through")
	await physics_frames(60)
	check(robot.parts[1].hp > 56.0 and robot.parts[1].hp < 58.0, "repaired to %f" % robot.parts[1].hp)
	check_eq(robot.shield, 0.0, "recharge waits")
	await physics_frames(240)
	check(robot.shield > 5.0, "recharging")


func test_part_from_shape() -> void:
	var robot := _spawn(_car())
	robot.destroy_parts(PackedInt32Array([3]))
	await physics_frames(3)
	var query := PhysicsRayQueryParameters3D.create(robot.global_transform * Vector3(0, 5, 0),
		robot.global_transform * Vector3(0, 1, 0), Layers.ROBOTS)
	var hit := robot.get_world_3d().direct_space_state.intersect_ray(query)
	check(hit.get("collider") == robot, "ray hits the robot")
	check_eq(robot.part_from_shape(hit.get("shape", -1)), 9)
	check_eq(robot.part_from_shape(500), -1)


func test_snapshot_round_trip() -> void:
	var server := _spawn(_car())
	server.input.throttle = 0.5
	server.input.steer = -1.0
	server.input.secondary = true
	server.input.aim = Vector3(12, 3, -40)
	await physics_frames(40)
	server.apply_damage(5, 40.0, 2, Vector3.ZERO)
	server.apply_damage(7, 500.0, 2, Vector3.ZERO)
	var client := _spawn(_car(), 1, false, Transform3D(Basis.IDENTITY, Vector3(9, 0, 9)))
	var announced := _events.size()
	client.apply_snapshot(server.get_snapshot(), 100.0)
	check(client.global_position.distance_to(server.global_position) < 0.001, "position")
	check(client.basis.z.distance_to(server.basis.z) < 0.001, "rotation")
	check(client.linear_velocity.distance_to(server.linear_velocity) < 0.01, "velocity")
	check(absf(client.energy - server.energy) < 0.2, "energy")
	check(client.input.secondary and not client.input.primary, "buttons")
	check(client.input.aim.distance_to(server.input.aim) < 0.05, "aim")
	for part in server.parts:
		var other := client.parts[part.index]
		check_eq(other.alive, part.alive, "part %d alive" % part.index)
		check(absf(other.hp - part.hp) < part.def.hp / 200.0, "part %d hp" % part.index)
	check_eq(client.mass, server.mass, "mass")
	check_eq(_events.size(), announced, "clients announce nothing")
	server.kill()
	client.apply_snapshot(server.get_snapshot(), 100.1)
	check(not client.alive, "death arrives by snapshot alone")
	await physics_frames(3)


func test_bad_snapshots_are_ignored() -> void:
	var server := _spawn(_car())
	var client := _spawn(_car(), 1, false)
	var good := server.get_snapshot()
	client.apply_snapshot(good, 5.0)
	var nan_data: PackedByteArray = (good[0] as PackedByteArray).duplicate()
	nan_data.encode_float(0, NAN)
	var short_data: PackedByteArray = (good[0] as PackedByteArray).slice(0, 20)
	var no_rotation: PackedByteArray = (good[0] as PackedByteArray).duplicate()
	for i in range(12, 20):
		no_rotation[i] = 0
	for bad: Array in [[], [1], [nan_data], [short_data], [no_rotation], [good[0], 2], [PackedByteArray()]]:
		client.apply_snapshot(bad, 6.0)
	check(client.global_position.is_equal_approx(server.global_position), "unmoved")
	check(client.alive, "alive")
	client.apply_snapshot(good, INF)


func test_puppet_moves_smoothly_between_snapshots() -> void:
	var server := _spawn(_car())
	var client := _spawn(_car(), 1, false)
	client.collision_layer = 0
	server.input.throttle = 1.0
	await physics_frames(30)
	var middle := Vector3.ZERO
	client.apply_snapshot(server.get_snapshot(), 1.0)
	await physics_frames(1)
	middle = server.global_position
	await physics_frames(1)
	client.apply_snapshot(server.get_snapshot(), 1.0 + 2.0 / 60.0)
	client._show_time(1.0 + 1.0 / 60.0)
	check(client.global_position.distance_to(middle) < 0.01, "off by %s" % (client.global_position - middle))
	client._show_time(9.0)
	check(client.global_position.distance_to(server.global_position) < 2.0, "extrapolation is limited")
	client.apply_snapshot(server.get_snapshot(), 0.9)
	check_eq(client._frames[-1].time, 1.0 + 2.0 / 60.0, "old packets are dropped")


func test_wheels_roll_the_way_they_travel() -> void:
	var robot := _spawn(_car())
	var hubs: Array[Node3D] = []
	for part in robot.parts:
		if part.def.kind() == &"wheel":
			hubs.append(part.visual.find_child("Spin", true, false))
	robot.input.throttle = 1.0
	await physics_frames(60)
	for unit in robot.drive.units:
		# Rolling towards -Z turns a wheel about -X, whichever side its axle points to.
		var turning := unit.axle * unit.spin_speed
		check(turning.x < -20.0, "%s turns about %s" % [unit.axle, turning])
	check(not hubs[0].basis.is_equal_approx(Basis.IDENTITY), "the model turns")


func test_hops_free_when_the_wheels_hang() -> void:
	var post := StaticBody3D.new()
	post.collision_layer = Layers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.4, 1.4, 2.0)
	shape.shape = box
	post.add_child(shape)
	post.position = Vector3(0, 0.7, 18)
	add_child(post)
	var robot := _spawn(Presets.all()[0], 1, true, Transform3D(Basis.IDENTITY, Vector3(0, 1.75, 18)))
	await physics_frames(60)
	check(robot.drive.grounded_feet == 0 and robot.position.y > 1.0, "hangs on the post, y %.2f" % robot.position.y)
	robot.input.throttle = 1.0
	await physics_frames(240)
	check(robot.position.distance_to(post.position) > 3.0, "still at %s" % robot.position)


func test_hits_cannot_spin_or_launch_without_limit() -> void:
	var robot := _spawn(Presets.all()[0], 1, true, Transform3D(Basis.IDENTITY, Vector3(0, 6, 18)))
	await physics_frames(2)
	robot.kick(Vector3.UP * robot.mass * 4.0, Vector3(3, 0, 0))
	await physics_frames(1)
	check(robot.angular_velocity.length() <= Robot.MAX_SPIN_KICK + 0.5, "one hit spins it at %.1f" % robot.angular_velocity.length())
	for i in 6:
		robot.kick(Vector3.UP * robot.mass * 8.0, Vector3(3, 0, 0))
		await physics_frames(1)
	await physics_frames(2)
	check(robot.linear_velocity.y <= Robot.MAX_RISE + 0.1, "rises at %.1f" % robot.linear_velocity.y)
	check(robot.angular_velocity.length() <= Robot.MAX_SPIN + 0.1, "spins at %.1f" % robot.angular_velocity.length())
