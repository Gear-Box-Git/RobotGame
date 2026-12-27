extends Node3D
## Sends every preset to enemies standing at random places in each arena and reports who does not
## arrive: chargers have to touch the enemy, the others have to see it from where they can shoot.
##
##   godot --headless --fixed-fps 60 --path . res://tools/soak/routes.tscn -- [--arena=id] [--only=name] [--trips=6] [--seed=1]

const PATIENCE := 25.0
## Extra seconds for every metre beyond this distance, which only the large arenas have.
const FAR := 60.0
const SLOWEST := 5.0

var _arena: Arena
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	var options := {arena = "", only = "", trips = "6", seed = "1", trace = ""}
	for arg in OS.get_cmdline_user_args():
		options[arg.trim_prefix("--").get_slice("=", 0)] = arg.get_slice("=", 1)
	Net.config["mode"] = "ffa"
	var late := 0
	for entry in Arena.list():
		if options.arena != "" and options.arena != String(entry.id):
			continue
		_arena = Arena.create(entry.id)
		add_child(_arena)
		# Hazards that hurt or carry robots off would only add luck.
		for hazard: ArenaHazard in _arena.hazards.duplicate():
			if not hazard is BoostPad and not hazard is Conveyor and not hazard is IceSlab and not hazard is LavaTide:
				_arena.hazards.erase(hazard)
				hazard.free()
		await _frames(2)
		var start := Time.get_ticks_usec()
		_arena.routes.finish()
		var took := (Time.get_ticks_usec() - start) / 1000.0
		var arrived := 0
		var trips := 0
		var time := 0.0
		var blocked := 0.0
		for bp in Presets.all():
			for i in int(options.trips):
				_rng.seed = hash([options.seed, bp.name, i])
				var from := _place()
				var to := _place()
				while from.distance_to(to) < 12.0 or not _arena.routes.is_connected_to(from, to):
					from = _place()
					to = _place()
				if options.only != "" and options.only != bp.name:
					continue
				var result := await _trip(bp, from, to, options.trace == str(i))
				trips += 1
				arrived += int(result.arrived)
				time += result.time
				blocked += result.blocked
				if not result.arrived:
					print("  %s %s #%d from %.0v to %.0v ended at %.1v" % [entry.id, bp.name, i, from, to, result.at])
		late += trips - arrived
		print("%s: %d of %d arrived, %.1f s a trip, %.1f s of it blocked, map %.0f ms" % [
			entry.id, arrived, trips, time / maxi(trips, 1), blocked / maxi(trips, 1), took])
		_arena.free()
	get_tree().quit(0 if late == 0 else 1)


## Somewhere on the floor with room for a robot.
func _place() -> Vector3:
	var space := _arena.bounds()
	while true:
		var top := Vector3(_rng.randf_range(space.position.x, space.end.x), space.end.y, _rng.randf_range(space.position.z, space.end.z))
		var ray := PhysicsRayQueryParameters3D.create(top, Vector3(top.x, -3.0, top.z), Layers.WORLD)
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty() and (hit.normal as Vector3).y > 0.98 and _arena.routes.room_at(hit.position) > 2.4 and _arena.danger_at(hit.position) < 0.1 and (hit.position as Vector3).y < (14.0 if _arena.id == &"highlands" else 5.0):
			return hit.position
	return Vector3.ZERO


func _trip(bp: RobotBlueprint, from: Vector3, to: Vector3, trace: bool) -> Dictionary:
	var robot := Robot.create(bp.duplicate_blueprint(), 1, bp.name, true)
	var enemy := Robot.create(Presets.all()[0], 2, "Enemy", true)
	add_child(robot)
	add_child(enemy)
	var way := Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU)
	robot.place_on_ground(Arena.spawn(from, from + way))
	enemy.place_on_ground(Arena.spawn(to, from))
	robot.controls_enabled = true
	var brain := BotBrain.new()
	brain.robot = robot
	brain.rng.seed = _rng.randi()
	robot.add_child(brain)
	var everyone: Array[Robot] = [robot, enemy]
	var time := 0.0
	var arrived := false
	var blocked := 0.0
	var anchor := from
	var still := 0.0
	var patience := PATIENCE + maxf(from.distance_to(to) - FAR, 0.0) / SLOWEST
	while time < patience and not arrived and robot.alive:
		time += 1.0 / 60.0
		# Nobody gets hurt here.
		robot.shield = robot.shield_max
		brain.think(1.0 / 60.0, everyone, _arena)
		robot.input.primary = false
		robot.input.secondary = false
		await get_tree().physics_frame
		var distance := robot.core_position().distance_to(enemy.core_position())
		if brain.style == BotBrain.Style.CHARGE:
			arrived = distance < robot.reach + enemy.reach + 0.6
		else:
			arrived = brain._sight and distance < brain._preferred_range * 1.4 + 2.0
		if robot.core_position().distance_to(anchor) > 1.0:
			anchor = robot.core_position()
			still = 0.0
		still += 1.0 / 60.0
		blocked += 1.0 / 60.0 if still > 1.5 else 0.0
		if trace and roundi(time * 60.0) % 20 == 0:
			print("%.1f at %.1v next %.1v wide %.1f push %.1v room %.1f v %.1f move %.1v escape %s danger %s stuck %d thr %.1f st %.1f sight %s tilt %.1f" % [time, robot.core_position(),
				brain._next_point(robot.core_position(), brain._target_pos()), brain._size, brain._edge_push,
				_arena.routes.room_at(robot.core_position()), robot.linear_velocity.length(), brain._move, brain._time < brain._escape_until,
				brain._in_danger, brain._stuck_count, robot.input.throttle, robot.input.steer, brain._sight, robot.global_basis.y.y])
	var out := {arrived = arrived, time = time, blocked = blocked, at = robot.core_position()}
	robot.free()
	enemy.free()
	await get_tree().physics_frame
	return out


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
