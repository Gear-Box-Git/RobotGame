extends Node3D
## Drives every preset like an impatient human: flat runs, full lock turns, hard stops, every ramp,
## and a minute of random stick mashing in each arena. Prints one line per preset and arena.
##
##   godot --headless --fixed-fps 60 --path . res://tools/soak/drive.tscn -- [--only=name] [--arena=id]

## Start, end: driven at full throttle from one towards the other.
const RAMPS: Dictionary[StringName, Array] = {
	&"foundry": [[Vector3(12.5, 0, 18), Vector3(12.5, 0, -18)], [Vector3(-12.5, 0, -18), Vector3(-12.5, 0, 18)], [Vector3(16.8, 0, 18), Vector3(16.8, 0, -18)], [Vector3(20, 0, 14), Vector3(6, 0, -8)]],
	&"skydeck": [[Vector3(0, 0, 31), Vector3(0, 0, 10)], [Vector3(30, 0, 0), Vector3(10, 0, 0)]],
	&"quarry": [[Vector3(-21, 0, 29), Vector3(-21, 0, 0)], [Vector3(8, 0, -16), Vector3(-20, 0, -16)], [Vector3(18, 0, 28), Vector3(18, 0, 0)], [Vector3(16, 0, -1), Vector3(-24, 0, -1)]],
	&"neon": [[Vector3(0, 0, 20), Vector3(0, 0, -20)], [Vector3(20, 0, 2), Vector3(-20, 0, 2)], [Vector3(16, 0, 28), Vector3(-16, 0, 28)], [Vector3(-16, 0, 28), Vector3(16, 0, 28)], [Vector3(10, 0, 20), Vector3(-6, 0, -4)]],
	&"caldera": [[Vector3(23.5, 0, 23.5), Vector3(8, 0, 8)], [Vector3(9, 0, 9), Vector3(24, 0, 24)], [Vector3(0, 0, 21), Vector3(0, 0, 5)], [Vector3(32, 0, 0), Vector3(5, 0, 0)]],
	&"thin_ice": [[Vector3(0, 0, 29), Vector3(0, 0, -29)], [Vector3(0, 0, -29), Vector3(0, 0, 29)]],
	&"scrapyard": [[Vector3(11, 0, 15.5), Vector3(11, 0, -15.5)], [Vector3(-11, 0, -15.5), Vector3(-11, 0, 15.5)], [Vector3(16, 0, 25), Vector3(16, 0, 14)], [Vector3(0, 0, 11), Vector3(0, 0, 0)]],
	&"pinball": [[Vector3(14, 0, 3), Vector3(-14, 0, 3)], [Vector3(-14, 0, 3), Vector3(14, 0, 3)], [Vector3(21, 0, 20), Vector3(21, 0, -20)]],
	&"temple": [[Vector3(0, 0, 22), Vector3(0, 0, -22)], [Vector3(22, 0, 0), Vector3(8, 0, 0)], [Vector3(0, 0, -22), Vector3(0, 0, 22)]],
	&"spillway": [[Vector3(-18.5, 0, 28), Vector3(-18.5, 0, -28)], [Vector3(20, 0, 0), Vector3(-20, 0, 0)], [Vector3(26, 0, 28), Vector3(26, 0, -28)], [Vector3(-36, 0, 0), Vector3(-34, 0, 22)]],
	&"downtown": [[Vector3(-31, 0, 21.2), Vector3(-10, 0, 21.2)], [Vector3(-10, 0, 21.2), Vector3(-31, 0, 21.2)], [Vector3(31, 0, 50), Vector3(31, 0, 0)]],
	&"highlands": [[Vector3(0, 0, 60), Vector3(0, 0, 2)], [Vector3(-2.9, 0, 4), Vector3(-14.7, 0, 20.2)], [Vector3(-27.6, 0, -23.1), Vector3(-39.5, 0, -18.7)], [Vector3(20, 0, -45), Vector3(20, 0, -26)]],
}

var _arena: Arena
var _robot: Robot


func _ready() -> void:
	var only := ""
	var where := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.get_slice("=", 1).to_lower()
		elif arg.begins_with("--arena="):
			where = arg.get_slice("=", 1)
	for entry in Arena.list():
		if where != "" and where != String(entry.id):
			continue
		for bp in Presets.all():
			if only == "" or only == bp.name.to_lower():
				await _try(entry.id, bp)
	get_tree().quit()


func _start(arena_id: StringName, bp: RobotBlueprint, from: Vector3, to: Vector3) -> void:
	if _arena != null:
		_arena.queue_free()
		_robot.queue_free()
		await get_tree().physics_frame
	_arena = Arena.create(arena_id)
	_arena.hazards = _arena.hazards.filter(func(h: ArenaHazard) -> bool: return h is BoostPad or h is Conveyor or h is IceSlab)
	add_child(_arena)
	_arena.simulate = true
	_robot = Robot.create(bp.duplicate_blueprint(), 1, bp.name, true)
	add_child(_robot)
	await get_tree().physics_frame
	var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 12.0, from + Vector3.DOWN * 5.0, Layers.WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit:
		from = hit.position
	_robot.place_on_ground(Arena.spawn(from, to))
	_robot.controls_enabled = true
	await _run(0.5, 0.0, 0.0)


func _run(seconds: float, throttle: float, steer: float) -> Dictionary:
	var out := {up = 1.0, spin = 0.0, high = -INF, speed = 0.0}
	for i in roundi(seconds * 60.0):
		_robot.input.throttle = throttle
		_robot.input.steer = steer
		_robot.input.self_right = _robot.global_basis.y.y < 0.35 and i % 40 > 10
		await get_tree().physics_frame
		_measure(out)
	return out


func _measure(out: Dictionary) -> void:
	out.up = minf(out.up, _robot.global_basis.y.y)
	out.spin = maxf(out.spin, _robot.angular_velocity.length())
	out.high = maxf(out.high, _robot.core_position().y)
	out.speed = maxf(out.speed, Vector2(_robot.linear_velocity.x, _robot.linear_velocity.z).length())


func _try(arena_id: StringName, bp: RobotBlueprint) -> void:
	var text := "%-9s%-13s" % [arena_id, bp.name]
	if arena_id == &"foundry":
		await _start(arena_id, bp, Vector3(0, 0, 20), Vector3(0, 0, -20))
		var flat := await _run(1.2, 1.0, 0.0)
		var from := _robot.global_position
		var stopping := 0.0
		while _robot.linear_velocity.length() > 0.5 and stopping < 4.0:
			await _run(1.0 / 60.0, 0.0, 0.0)
			stopping += 1.0 / 60.0
		text += "flat %.0f m/s stop %.1f s %.0f m, " % [flat.speed, stopping, _robot.global_position.distance_to(from)]
		await _start(arena_id, bp, Vector3(0, 0, 18), Vector3(0, 0, -20))
		await _run(0.8, 1.0, 0.0)
		var turn := await _run(2.5, 1.0, 1.0)
		var flip := await _run(1.0, -1.0, -1.0)
		var rate := 0.0
		await _run(1.0, 0.0, 0.0)
		await _run(1.0, 0.0, 1.0)
		rate = _robot.angular_velocity.y
		text += "turn tilt %.2f reverse tilt %.2f spot %.1f rad/s, " % [turn.up, flip.up, rate]
	text += "ramps"
	for ramp: Array in RAMPS[arena_id]:
		await _start(arena_id, bp, ramp[0], ramp[1])
		var goal: Vector3 = ramp[1]
		var time := 0.0
		var out := {up = 1.0, spin = 0.0, high = -INF, speed = 0.0}
		var way := ((ramp[1] as Vector3) - (ramp[0] as Vector3)).normalized()
		while time < 7.0:
			time += 1.0 / 60.0
			_robot.input.throttle = 1.0
			# Nudges back on course like a player would.
			var to := goal - _robot.global_position
			to.y = 0.0
			if to.dot(way) < 1.0:
				break
			_robot.input.steer = clampf(-(-_robot.global_basis.z).signed_angle_to(to, Vector3.UP) * 2.0, -1.0, 1.0)
			await get_tree().physics_frame
			_measure(out)
		text += " | %s %.1fs tilt %.2f spin %.0f" % ["ok" if time < 7.0 else "STUCK@%.0v" % _robot.global_position, time, out.up, out.spin]
	# Random mashing.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var points := _arena.spawn_points()
	await _start(arena_id, bp, points[0].origin, Vector3.ZERO)
	var tipped := 0
	var still := 0
	var lost := 0
	var worst_spin := 0.0
	for step in 80:
		var throttle: float = [1.0, 1.0, 1.0, 0.0, -1.0][rng.randi() % 5]
		var steer: float = [0.0, 0.0, 1.0, -1.0][rng.randi() % 4]
		if arena_id == &"skydeck":
			var here := _robot.global_position
			if _robot.global_position.y < -3.0:
				lost += 1
				_robot.place_on_ground(points[step % 8])
			elif _arena.danger_at(here + _robot.linear_velocity * 0.7) > 0.5:
				throttle = 0.0
		var before := _robot.global_position
		var got := await _run(0.75, throttle, steer)
		worst_spin = maxf(worst_spin, got.spin)
		tipped += int(_robot.global_basis.y.y < 0.35)
		still += int(throttle != 0.0 and _robot.global_position.distance_to(before) < 0.15)
		if OS.has_environment("MASH_TRACE"):
			print("%d t %.0f s %.0f at %.1v moved %.2f tilt %.2f feet %d/%d yaw %.1f" % [step, throttle, steer, _robot.global_position, _robot.global_position.distance_to(before),
				_robot.global_basis.y.y, _robot.drive.grounded_feet, _robot.drive._foot_count, _robot.angular_velocity.y])
	text += " | mash: tipped %d, blocked %d, fell %d of 80, spin %.0f, y %.1f" % [tipped, still, lost, worst_spin, _robot.global_position.y]
	print(text)
