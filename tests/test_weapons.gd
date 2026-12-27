extends TestCase

const DT := 1.0 / 60.0


## A robot that stands still and writes down what is done to it.
class Dummy:
	extends Robot
	var damage := 0.0
	var damage_calls := 0
	var blast_damage := 0.0
	var blast_impulse := 0.0
	var by_part: Dictionary[int, float] = {}
	var attacker := 0
	var weapons_on := false

	func _ready() -> void:
		pass

	func _process(_delta: float) -> void:
		pass

	func _physics_process(delta: float) -> void:
		if weapons_on:
			weapons.simulate_tick(delta)

	func apply_damage(part_index: int, amount: float, source_id: int, _pos: Vector3) -> void:
		damage += amount
		damage_calls += 1
		by_part[part_index] = by_part.get(part_index, 0.0) + amount
		attacker = source_id

	func apply_blast(_pos: Vector3, _radius: float, amount: float, impulse: float, source_id: int) -> void:
		blast_damage += amount
		blast_impulse += impulse
		attacker = source_id

	func use_energy(amount: float) -> bool:
		if energy < amount:
			return false
		energy -= amount
		return true


var _next_id := 1
var _shots := 0
var _actions: Array[StringName] = []
var _ended: Array[Vector3] = []
var _explosions := 0
var _spawned: Array = []


func _ready() -> void:
	# Four times real time with an unchanged tick length.
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4.0
	GameEvents.shot.connect(_on_shot)
	GameEvents.weapon_action.connect(_on_action)
	GameEvents.projectile_ended.connect(_on_ended)
	GameEvents.explosion.connect(_on_explosion)
	GameEvents.projectile_spawned.connect(_on_spawned)


func _exit_tree() -> void:
	Projectile.clear_all()
	Engine.physics_ticks_per_second = 60
	Engine.time_scale = 1.0


func _on_shot(_id: int, _part: int, _fx: StringName, _from: Vector3, _to: Vector3) -> void:
	_shots += 1


func _on_action(_id: int, _part: int, action: StringName) -> void:
	_actions.append(action)


func _on_ended(_id: int, pos: Vector3, _normal: Vector3) -> void:
	_ended.append(pos)


func _on_explosion(_pos: Vector3, _radius: float, _fx: StringName) -> void:
	_explosions += 1


func _on_spawned(id: int, owner_id: int, fx: StringName, pos: Vector3, vel: Vector3) -> void:
	_spawned.append([id, owner_id, fx, pos, vel])


## Core at height 1 with `parts` added as [id, cell, rot].
func _dummy(parts: Array, pos: Vector3, simulated := true) -> Dummy:
	var bp := RobotBlueprint.create_default()
	for entry: Array in parts:
		bp.parts.append(RobotBlueprint.Placement.new(entry[0], entry[1], entry[2]))
	var source := Robot.create(bp, _next_id, "Dummy", simulated)
	_next_id += 1
	var dummy := Dummy.new()
	for property in source.get_script().get_script_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			dummy.set(property.name, source.get(property.name))
	dummy.collision_layer = source.collision_layer
	dummy.collision_mask = source.collision_mask
	dummy.freeze = true
	dummy.gravity_scale = 0.0
	for child in source.get_children():
		source.remove_child(child)
		dummy.add_child(child)
	source.free()
	dummy.weapons.robot = dummy
	dummy.energy = 1000.0
	dummy.position = pos
	dummy.input.aim = pos + Vector3(0, 1, -30)
	add_child(dummy)
	# WeaponSystem picks a random seed when it enters the tree.
	dummy.weapons.rng.seed = 7
	return dummy


func _armed(id: StringName, simulated := true) -> Dummy:
	var dummy := _dummy([[id, Vector3i(0, 3, 0), 0]], Vector3.ZERO, simulated)
	dummy.weapons_on = simulated
	return dummy


## Weapon on the front of the core, pointing ahead.
func _bumper(id: StringName) -> Dummy:
	var dummy := _dummy([[id, Vector3i(0, 2, -1), RobotBlueprint.rot_from_normal(Vector3i(0, 0, -1), 0)]], Vector3.ZERO)
	dummy.weapons_on = true
	return dummy


func _wall(z: float, thickness: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 20, thickness)
	shape.shape = box
	body.add_child(shape)
	body.position.z = z
	add_child(body)
	return body


func _stats(id: StringName) -> Dictionary:
	return PartCatalog.get_def(id).stats


func _near(actual: float, expected: float, message: String, slack := 0.01) -> void:
	check(absf(actual - expected) <= slack, "%s: expected %s, got %s" % [message, expected, actual])


## The target's core, straight ahead of the weapon at `distance`, level with it.
func _target(distance: float) -> Dummy:
	return _dummy([[&"block", Vector3i(0, 3, 0), 0]], Vector3(0, 0, -distance))


## A target wide enough to absorb a gun's spread.
func _screen(distance: float) -> Dummy:
	var parts := []
	for x in range(-2, 3):
		for y in 5:
			if Vector2i(x, y) != Vector2i(0, 2):
				parts.append([&"block", Vector3i(x, y, 0), 0])
	return _dummy(parts, Vector3(0, 0, -distance))


func test_hitscan_hits_for_catalog_damage() -> void:
	for id: StringName in [&"machine_gun", &"shotgun", &"laser"]:
		var shooter := _armed(id)
		var target := _target(1.6)
		shooter.input.aim = Vector3(0, 1.25, -1.6)
		shooter.input.primary = true
		_shots = 0
		await physics_frames(4)
		var stats := _stats(id)
		_near(target.damage, stats.damage * stats.pellets, "%s damage" % id)
		check_eq(target.attacker, shooter.robot_id, "%s attacker" % id)
		check_eq(_shots, int(stats.pellets), "%s shot events" % id)
		_near(1000.0 - shooter.energy, stats.energy, "%s energy" % id)
		shooter.free()
		target.free()


func test_hitscan_misses_beyond_range() -> void:
	var shooter := _armed(&"shotgun")
	var target := _target(_stats(&"shotgun").range + 2.0)
	shooter.input.aim = Vector3(0, 1.4, -30)
	shooter.input.primary = true
	await physics_frames(5)
	check(_shots > 0, "fired")
	check_eq(target.damage, 0.0)


func test_interval_energy_and_dead_parts() -> void:
	var shooter := _armed(&"machine_gun")
	shooter.input.primary = true
	await physics_frames(61)
	check(_shots >= 10 and _shots <= 11, "10 shots a second, got %d" % _shots)
	shooter.energy = 4.0
	_shots = 0
	await physics_frames(60)
	check_eq(_shots, 2, "energy for two shots")
	check(shooter.weapons.readiness()[1] < 1.0, "HUD shows missing energy")
	shooter.energy = 100.0
	shooter.parts[1].alive = false
	_shots = 0
	await physics_frames(20)
	check_eq(_shots, 0, "destroyed gun")
	check(shooter.weapons.readiness().is_empty(), "destroyed gun has no readiness")


func test_secondary_does_not_fire_primary_weapons() -> void:
	var shooter := _armed(&"laser")
	shooter.input.secondary = true
	await physics_frames(5)
	check_eq(_shots, 0)


func test_turret_turns_before_it_fires() -> void:
	var shooter := _armed(&"laser")
	shooter.input.aim = Vector3(0, 1.5, 20)
	shooter.input.primary = true
	await physics_frames(10)
	check_eq(_shots, 0, "still turning")
	await physics_frames(40)
	check(_shots > 0, "turned around")


func test_turret_pitch_limits() -> void:
	var turret := WeaponMount.Turret.new()
	turret.track(Vector3(0, -1, -0.2).normalized(), 100.0)
	_near(turret.pitch, WeaponMount.PITCH_MIN, "lowest")
	turret.track(Vector3(-1, 1, 0).normalized(), 100.0)
	_near(turret.forward().distance_to(Vector3(-1, 1, 0).normalized()), 0.0, "up and left")
	var shooter := _armed(&"laser")
	shooter.input.aim = Vector3(0, -20, -5)
	shooter.input.primary = true
	await physics_frames(60)
	check_eq(_shots, 0, "cannot aim down through its own robot")


func test_own_structure_blocks_the_barrel() -> void:
	for id: StringName in [&"laser", &"cannon"]:
		var shooter := _dummy([[&"block", Vector3i(0, 2, -1), 0], [&"block", Vector3i(0, 3, -1), 0],
			[id, Vector3i(0, 3, 0), 0]], Vector3.ZERO)
		shooter.weapons_on = true
		shooter.input.aim = Vector3(0, 1.55, -20)
		shooter.input.primary = true
		await physics_frames(10)
		check_eq(_shots + _spawned.size(), 0, "%s held its fire" % id)
		shooter.parts[2].alive = false
		await physics_frames(3)
		check_eq(_shots + _spawned.size(), 1, "%s fired once the block was gone" % id)
		_shots = 0
		_spawned.clear()
		shooter.free()


func test_shell_hits_what_it_is_aimed_at() -> void:
	for distance: float in [1.2, 40.0]:
		var shooter := _armed(&"cannon")
		var target := _screen(distance)
		shooter.input.aim = Vector3(0, 1.25, -distance)
		shooter.input.primary = true
		await physics_frames(int(distance * 60.0 / 55.0) + 6)
		_near(target.damage + target.blast_damage, _stats(&"cannon").damage, "shell damage at %s m" % distance)
		_near(target.blast_impulse, _stats(&"cannon").impulse, "shell push")
		check_eq(target.attacker, shooter.robot_id)
		check_eq(shooter.damage + shooter.blast_damage, 0.0, "own blast does not hurt")
		shooter.free()
		target.free()
	check_eq(_explosions, 2)
	check(Projectile.active.is_empty(), "registry is clean")


func test_shell_does_not_tunnel() -> void:
	var shooter := _armed(&"cannon")
	var wall := _wall(-20.0, 0.02)
	var target := _dummy([], Vector3(0, 0, -21.0))
	shooter.input.aim = Vector3(0, 1, -21)
	shooter.input.primary = true
	await physics_frames(40)
	check_eq(_ended.size(), 1, "ended")
	if not _ended.is_empty():
		_near(_ended[0].z, -20.0 + 0.01, "stopped at the wall", 0.02)
	check_eq(target.damage + target.blast_damage, 0.0, "the wall shields what is behind it")
	wall.free()
	# At a speed no weapon has, through a thin plate at an arbitrary phase of the step.
	wall = _wall(-33.3, 0.01)
	var stats := _stats(&"cannon").duplicate()
	stats.gravity = 0.0
	Projectile.launch(shooter, stats, Vector3(0, 8, 0), Vector3(0, 8, -1), Vector3(0, 0, -900))
	await physics_frames(5)
	check_eq(_ended.size(), 2, "fast shell ended")
	_near(_ended[-1].z, -33.3, "fast shell stopped at the wall", 0.02)


func test_rocket_curves_toward_its_target() -> void:
	var shooter := _armed(&"rocket_pod")
	var target := _dummy([], Vector3(5, 0, -30))
	shooter.input.aim = Vector3(1.2, 1, -30)
	shooter.input.secondary = true
	await physics_frames(75)
	check_eq(target.damage > 0.0, true, "direct hit")


func test_client_flies_a_copy_only() -> void:
	var puppet := _armed(&"cannon", false)
	GameEvents.projectile_spawned.emit(9001, puppet.robot_id, &"shell", Vector3(0, 5, 0), Vector3(0, 0, -30))
	check(Projectile.active.has(9001), "copy exists")
	await physics_frames(10)
	var copy: Projectile = Projectile.active.get(9001)
	check(copy != null and not copy.simulate and copy.position.z < -3.0, "copy flies")
	check(puppet.weapons.readiness()[1] < 1.0, "client shows the reload")
	GameEvents.projectile_ended.emit(9001, Vector3.ZERO, Vector3.UP)
	await get_tree().process_frame
	await get_tree().process_frame
	check(not Projectile.active.has(9001), "copy is gone")
	check_eq(_explosions, 0, "clients do not explode anything")


func test_flame_burns_parts_in_the_cone() -> void:
	var stats := _stats(&"flamethrower")
	var shooter := _armed(&"flamethrower")
	var target := _dummy([[&"block", Vector3i(0, 3, 0), 0]], Vector3(0, 0, -4))
	var aside := _dummy([], Vector3(5, 0, -4))
	var far := _dummy([], Vector3(0, 0, -stats.range - 1.5))
	shooter.input.aim = Vector3(0, 1.5, -4)
	shooter.input.primary = true
	await physics_frames(3)
	_near(target.by_part.get(1, 0.0), stats.damage, "nearest part")
	check(target.by_part.get(0, 0.0) > 0.0, "burns more than one part")
	check_eq(aside.damage + far.damage, 0.0, "outside the cone")
	var before := target.damage
	_wall(-2.0, 0.1)
	await physics_frames(20)
	check_eq(target.damage, before, "flames stop at walls")


func test_saw_damage_per_second() -> void:
	var attacker := _bumper(&"saw")
	var target := _dummy([], Vector3(0, 0, -1.05))
	await physics_frames(61)
	_near(target.damage, _stats(&"saw").damage, "one second", _stats(&"saw").damage * 0.11)
	check(target.damage_calls <= 11, "damage is dealt in steps, got %d" % target.damage_calls)
	check_eq(attacker.damage, 0.0, "own robot")
	target.position.z = -2.0
	await physics_frames(4)
	var before := target.damage
	await physics_frames(20)
	check_eq(target.damage, before, "out of reach")


func test_drum_spins_up_and_hits() -> void:
	var stats := _stats(&"drum")
	var attacker := _bumper(&"drum")
	attacker.input.secondary = true
	var target := _dummy([], Vector3(0, 0, -4))
	await physics_frames(int(stats.spinup * 60.0) + 5)
	_near(attacker.weapons.readiness()[1], 1.0, "full speed")
	_near(1000.0 - attacker.energy, stats.energy * stats.spinup, "energy per second", 1.5)
	check_eq(target.damage, 0.0, "out of reach")
	target.position.z = -1.05
	await physics_frames(5)
	_near(target.damage, stats.damage, "one hit")
	check(attacker.weapons.readiness()[1] < 0.6, "the hit slows it")
	check_eq(_actions, [&"spin_up", &"drum_hit"] as Array[StringName])
	attacker.input.secondary = false
	await physics_frames(2)
	check_eq(_actions[-1], &"spin_down")


func test_hammer_and_flipper_strike_once_per_swing() -> void:
	for id: StringName in [&"hammer", &"flipper"]:
		var stats := _stats(id)
		var attacker := _armed(id)
		var target := _dummy([], Vector3(0, 0.4, -1.3))
		var distant := _dummy([], Vector3(0, 0.4, -4))
		attacker.input.secondary = true
		await physics_frames(3)
		check_eq(target.damage, 0.0, "%s needs time to land" % id)
		await physics_frames(20)
		_near(target.damage, stats.damage, "%s damage" % id)
		check_eq(distant.damage + attacker.damage, 0.0, "%s hits only what is near" % id)
		_near(1000.0 - attacker.energy, stats.energy, "%s energy" % id)
		check(attacker.weapons.readiness()[1] < 0.5, "%s reloads" % id)
		await physics_frames(int(stats.interval * 60.0))
		_near(target.damage, stats.damage * 2.0, "%s second swing" % id)
		for dummy: Dummy in [attacker, target, distant]:
			dummy.free()
	check_eq(_actions.count(&"swing"), 2)
	check_eq(_actions.count(&"flip"), 2)


func test_hammer_breaks_through() -> void:
	var attacker := _armed(&"hammer")
	var target := _dummy([[&"block", Vector3i(0, 3, 0), 0], [&"block", Vector3i(0, 4, 0), 0]], Vector3(0, 0.4, -1.3))
	target.parts[1].hp = 60.0
	target.parts[2].hp = 60.0
	# The dummy keeps its parts, so the same one is struck until the blow is spent.
	attacker.input.secondary = true
	await physics_frames(20)
	_near(target.damage, _stats(&"hammer").damage, "nothing is wasted on a weak part")


func test_flipper_launches_and_recoils() -> void:
	var attacker := _armed(&"flipper")
	var target := _dummy([], Vector3(0, 0.4, -1.3))
	attacker.freeze = false
	target.freeze = false
	attacker.input.secondary = true
	await physics_frames(10)
	check(target.linear_velocity.y > 5.0, "launched at %s" % target.linear_velocity)
	check(attacker.linear_velocity.y < -0.5, "pushed back at %s" % attacker.linear_velocity)
	check_eq(target.last_attacker_id, attacker.robot_id, "credited")


func test_ram_damage_grows_with_speed() -> void:
	var dealt: Array[float] = []
	for speed: float in [1.0, 6.0, 12.0]:
		var attacker := _bumper(&"spike")
		var target := _dummy([], Vector3(0, 0, -3.0))
		attacker.freeze = false
		attacker.linear_velocity = Vector3(0, 0, -speed)
		await physics_frames(int(2.6 / speed * 60.0))
		dealt.append(target.damage)
		attacker.free()
		target.free()
	check_eq(dealt[0], 0.0, "a nudge does nothing")
	_near(dealt[1], _stats(&"spike").damage * 6.0, "6 m/s", 6.0)
	_near(dealt[2], _stats(&"spike").damage * 12.0, "12 m/s", 10.0)


func test_team_mates_are_spared_only_in_team_matches() -> void:
	var mode: Variant = Net.config.get("mode")
	var shooter := _armed(&"laser")
	var mate := _target(4.0)
	shooter.input.aim = Vector3(0, 1.25, -4)
	shooter.input.primary = true
	Net.config.mode = "teams"
	await physics_frames(10)
	check_eq(mate.damage, 0.0, "same team")
	Net.config.mode = "ffa"
	await physics_frames(30)
	check(mate.damage > 0.0, "free for all")
	Net.config.mode = mode


## Swaps a part's look for bare nodes named as PartVisuals documents, with Muzzle 0.8 m out.
func _bare_visual(robot: Dummy, index: int) -> Node3D:
	var root := Node3D.new()
	root.transform = robot.parts[index].placement.transform()
	var parent := root
	for entry: Array in [["Yaw", Vector3(0, 0.1, 0)], ["Pitch", Vector3(0, 0.1, 0)], ["Muzzle", Vector3(0, 0, -0.8)]]:
		var node := Node3D.new()
		node.name = entry[0]
		node.position = entry[1]
		parent.add_child(node)
		parent = node
	for node_name: String in ["Spin", "Arm"]:
		var node := Node3D.new()
		node.name = node_name
		root.add_child(node)
	robot.parts[index].visual.queue_free()
	robot.parts[index].visual = root
	robot.add_child(root)
	return root


func test_visuals_follow_without_a_simulation() -> void:
	var gun := _armed(&"cannon", false)
	var visual := _bare_visual(gun, 1)
	gun.input.aim = Vector3(-10, 12, 0)
	for i in 120:
		gun.weapons.visual_tick(DT)
	var muzzle: Node3D = visual.find_child("Muzzle", true, false)
	var to_aim := (gun.input.aim - muzzle.global_position).normalized()
	check(rad_to_deg((-muzzle.global_basis.z).angle_to(to_aim)) < 6.0, "barrel points at the aim, raised for the drop")

	for entry: Array in [[&"saw", "Spin", &""], [&"drum", "Spin", &"spin_up"], [&"hammer", "Arm", &"swing"], [&"flipper", "Arm", &"flip"]]:
		var puppet := _armed(entry[0], false)
		var node: Node3D = _bare_visual(puppet, 1).find_child(entry[1], true, false)
		if entry[2] != &"":
			puppet.weapons.visual_tick(DT)
			check(node.basis.is_equal_approx(Basis.IDENTITY), "%s rests" % entry[0])
			GameEvents.weapon_action.emit(puppet.robot_id, 1, entry[2])
		for i in 10:
			puppet.weapons.visual_tick(DT)
		check(not node.basis.is_equal_approx(Basis.IDENTITY), "%s moves" % entry[0])
		if entry[1] == "Arm":
			check(node.rotation.x > 0.5, "%s strikes forward" % entry[0])
			for i in 70:
				puppet.weapons.visual_tick(DT)
			_near(node.rotation.x, 0.0, "%s returns" % entry[0])


func test_shots_leave_from_the_muzzle_node() -> void:
	var shooter := _armed(&"cannon")
	_bare_visual(shooter, 1)
	shooter.input.aim = Vector3(0, 1.7, -30)
	shooter.input.primary = true
	await physics_frames(20)
	check_eq(_spawned.size(), 1)
	if not _spawned.is_empty():
		var pos: Vector3 = _spawned[0][3]
		check(pos.distance_to(Vector3(0, 1.7, -0.8)) < 0.1, "spawned at %s" % pos)


func test_eight_robots_firing_are_cheap() -> void:
	var robots: Array[Dummy] = []
	for i in 8:
		var parts := []
		for y in 4:
			for x in range(-3, 4):
				parts.append([&"block", Vector3i(x, y, 2), 0])
		for x in range(-2, 3):
			parts.append([[&"machine_gun", &"shotgun", &"flamethrower", &"laser", &"cannon"][x + 2], Vector3i(x, 3, 0), 0])
		parts.append([&"saw", Vector3i(0, 2, -1), 20])
		parts.append([&"hammer", Vector3i(3, 3, 0), 0])
		var dummy := _dummy(parts, Vector3(0, 0, -7).rotated(Vector3.UP, TAU * i / 8.0))
		dummy.input.aim = Vector3(0, 1, 0)
		dummy.input.primary = true
		dummy.input.secondary = true
		dummy.energy = 1e9
		robots.append(dummy)
	await physics_frames(2)
	var spent := 0
	for i in 60:
		await get_tree().physics_frame
		var start := Time.get_ticks_usec()
		for dummy in robots:
			dummy.weapons.simulate_tick(DT)
		spent += Time.get_ticks_usec() - start
	var per_tick := spent / 60000.0
	print("     8 robots with 7 weapons: %.2f ms per tick" % per_tick)
	check(per_tick < 8.0, "%.2f ms per tick" % per_tick)


func test_railgun_pierces_what_is_in_line() -> void:
	var stats := _stats(&"railgun")
	var shooter := _armed(&"railgun")
	var target := _dummy([[&"block", Vector3i(0, 3, 0), 0], [&"block", Vector3i(0, 3, -1), 0], [&"block", Vector3i(0, 4, 0), 0]], Vector3(0, 0, -10))
	target.parts[1].hp = 40.0
	target.parts[2].hp = 1000.0
	shooter.input.aim = Vector3(0, 1.55, -10)
	shooter.input.primary = true
	await physics_frames(20)
	check_eq(_shots, 1, "one slug")
	_near(target.by_part.get(1, 0.0), 40.0, "the first block takes what it can")
	_near(target.by_part.get(2, 0.0), stats.damage - 40.0, "the rest goes to the one behind")
	check(not target.by_part.has(3), "nothing above the line is hurt")


func test_mortar_fires_over_a_wall() -> void:
	var shooter := _armed(&"mortar")
	var target := _screen(18.0)
	var wall := _wall(-9.0, 0.5)
	wall.position.y = -5.0
	_wall(-18.0, 10.0).position.y = -10.3
	shooter.input.aim = Vector3(0, 1.25, -18)
	shooter.input.secondary = true
	var ticks := 0
	while _ended.is_empty() and ticks < 400:
		await physics_frames(1)
		ticks += 1
	_near(ticks / 60.0, Projectile.flight_time(_stats(&"mortar"), 18.0), "time to land", 0.6)
	check(target.damage + target.blast_damage > 0.0, "it came down on the target, not at %s" % [_ended])
	check(_ended.all(func(at: Vector3) -> bool: return at.z < -12.0), "none hit the wall: %s" % [_ended])


## A floor whose top is at height 0, and a mine lying on it at z = -6.
func _mined(owner_robot: Dummy) -> Projectile:
	var floor_body := _wall(-6.0, 40.0)
	floor_body.position.y = -10.0
	await physics_frames(2)
	Projectile.launch(owner_robot, _stats(&"mine_layer"), Vector3(0, 1, -6), Vector3(0, 0.9, -6), Vector3(0, -3, 0), 1)
	return Projectile.active[Projectile.active.keys()[-1]]


func test_mine_waits_for_an_enemy() -> void:
	var stats := _stats(&"mine_layer")
	var layer := _dummy([], Vector3(0, 0.3, -4.8))
	var enemy := _dummy([], Vector3(8, -0.6, -6))
	var mine := await _mined(layer)
	await physics_frames(int(stats.arming * 60.0) + 60)
	check(mine.landed and absf(mine.position.y) < 0.15, "lies on the floor, not at %s" % mine.position)
	check_eq(_explosions, 0, "its own side does not set it off")
	enemy.position.x = 0.0
	await physics_frames(15)
	check_eq(_explosions, 1, "a visitor does")
	_near(enemy.blast_damage, stats.damage, "full blast")
	check_eq(layer.damage + layer.blast_damage, 0.0, "the owner is not hurt")


func test_mine_needs_time_to_arm() -> void:
	var layer := _dummy([], Vector3(12, 0, 0))
	_dummy([], Vector3(0, -0.6, -7.2))
	await _mined(layer)
	await physics_frames(25)
	check_eq(_explosions, 0, "still arming")
	await physics_frames(50)
	check_eq(_explosions, 1, "armed")


func test_old_mines_make_room_and_expire() -> void:
	var stats := _stats(&"mine_layer")
	var layer := _dummy([], Vector3(12, 0, 0))
	for i in int(stats.limit) + 2:
		Projectile.launch(layer, stats, Vector3(i, 1, -6), Vector3(i, 0.9, -6), Vector3.ZERO, 1)
	await get_tree().process_frame
	await get_tree().process_frame
	check_eq(Projectile.active.size(), int(stats.limit))
	check_eq(_explosions, 2, "the oldest went off")
	var mine := await _mined(layer)
	await physics_frames(30)
	mine._age = stats.lasts
	await physics_frames(15)
	check(not is_instance_valid(mine), "gone after its time")


func test_client_mine_stays_until_the_server_ends_it() -> void:
	var puppet := _armed(&"mine_layer", false)
	_wall(0.0, 40.0).position.y = -10.0
	await physics_frames(2)
	GameEvents.projectile_spawned.emit(9002, puppet.robot_id, &"mine", Vector3(0, 0.5, -6), Vector3(0, -2, 0))
	await physics_frames(90)
	var copy: Projectile = Projectile.active.get(9002)
	check(copy != null and copy.landed, "copy lies there")
	GameEvents.projectile_ended.emit(9002, Vector3.ZERO, Vector3.UP)
	await get_tree().process_frame
	await get_tree().process_frame
	check(not Projectile.active.has(9002), "copy is gone")
	check_eq(_explosions, 0, "clients do not explode anything")


func test_tesla_finds_its_own_target() -> void:
	var stats := _stats(&"tesla")
	var coil := _armed(&"tesla")
	coil.input.primary = true
	await physics_frames(10)
	check_eq(coil.energy, 1000.0, "free while nobody is near")
	# Behind it, while the player aims ahead.
	var target := _dummy([], Vector3(0, 0, 3))
	await physics_frames(3)
	_near(target.damage, stats.damage, "damage")
	_near(1000.0 - coil.energy, stats.energy, "energy")
	_near(1000.0 - target.energy, stats.drain, "drained")
	target.position.z = stats.range + 2.0
	await physics_frames(40)
	_near(target.damage, stats.damage, "out of reach")
	target.position.z = 3.0
	_wall(1.5, 0.1)
	await physics_frames(40)
	_near(target.damage, stats.damage, "walls stop it")


func test_blade_hits_all_around() -> void:
	var stats := _stats(&"blade")
	for side: Vector3 in [Vector3(0, 0, -1.3), Vector3(1.3, 0, 0), Vector3(0, 0, 1.3)]:
		var attacker := _armed(&"blade")
		attacker.input.secondary = true
		await physics_frames(int(stats.spinup * 60.0) + 5)
		var target := _dummy([[&"block", Vector3i(0, 3, 0), 0]], side)
		await physics_frames(5)
		_near(target.damage, stats.damage, "at %s" % side)
		attacker.free()
		target.free()


func test_hammer_reaches_below_its_mount() -> void:
	var attacker := _armed(&"hammer")
	var target := _dummy([], Vector3(0, -0.8, -1.6))
	attacker.input.secondary = true
	await physics_frames(20)
	_near(target.damage, _stats(&"hammer").damage, "a low robot is hit")


func test_sight_shows_where_the_barrel_points() -> void:
	var shooter := _armed(&"railgun")
	var aim := Vector3(-20, 1.5, -1)
	shooter.input.aim = aim
	await physics_frames(2)
	var system := shooter.weapons
	var turret := system._mounts[0].drawn_turret()
	turret.yaw = 0.0
	turret.pitch = 0.0
	var sight := system.sights()[0]
	check_eq(sight.state, WeaponSystem.Sight.OFF_AIM, "still turning")
	check(sight.pos.z < -100.0 and absf(sight.pos.x) < 1.0, "straight ahead, not at %s" % sight.pos)
	system.visual_tick(2.0)
	sight = system.sights()[0]
	check_eq(sight.state, WeaponSystem.Sight.ON_AIM, "caught up")
	check(sight.pos.distance_to(aim) < 0.05, "on the aim point, not at %s" % sight.pos)
	shooter.input.aim = Vector3(0, -20, -3)
	system.visual_tick(2.0)
	check_eq(system.sights()[0].state, WeaponSystem.Sight.NO_SHOT, "cannot point down that far")
	_wall(-8.0, 1.0)
	await physics_frames(2)
	shooter.input.aim = Vector3(0, 1.5, -30)
	system.visual_tick(2.0)
	sight = system.sights()[0]
	check_eq(sight.state, WeaponSystem.Sight.OFF_AIM, "cover in the way")
	_near(sight.pos.z, -7.5, "on the cover", 0.05)
	shooter.parts[1].alive = false
	check_eq(system.sights().size(), 0, "gone with the gun")


func test_only_railguns_may_zoom() -> void:
	check(WeaponSystem.can_zoom(_armed(&"railgun")), "a railgun")
	check(not WeaponSystem.can_zoom(_armed(&"laser")), "not a laser")
	check(not WeaponSystem.can_zoom(_dummy([], Vector3(20, 0, 0))), "nor no weapon")
	var both := _dummy([[&"railgun", Vector3i(0, 1, 0), 0], [&"saw", Vector3i(1, 0, 0), 0]], Vector3(40, 0, 0))
	check(not WeaponSystem.can_zoom(both), "not beside another weapon")
	both.parts[2].alive = false
	check(WeaponSystem.can_zoom(both), "until that one is gone")
