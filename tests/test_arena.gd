extends TestCase

const ROBOT_BOX := Vector3(4.5, 3.5, 5.5)


func _ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for entry in Arena.list():
		out.append(entry.id)
	return out


func _open(id: StringName) -> Arena:
	var arena := Arena.create(id)
	add_child(arena)
	await physics_frames(2)
	return arena


func _down(arena: Arena, at: Vector3, reach := 40.0) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * reach, Layers.WORLD)
	return arena.get_world_3d().direct_space_state.intersect_ray(query)


func _close(arena: Arena) -> void:
	arena.queue_free()
	await physics_frames(1)


func test_list_and_fallback() -> void:
	check_eq(_ids(), [&"foundry", &"skydeck", &"quarry", &"neon"] as Array[StringName])
	var fallback := Arena.create(&"no such place")
	check_eq(fallback.id, &"foundry")
	fallback.free()
	for id in _ids():
		var arena := Arena.create(id)
		check_eq(arena.id, id)
		arena.free()


func test_spawn_points_are_on_clear_ground() -> void:
	for id in _ids():
		var arena := await _open(id)
		var spawns := arena.spawn_points()
		check(spawns.size() >= 8, "%s has %d spawns" % [id, spawns.size()])
		var box := BoxShape3D.new()
		box.size = ROBOT_BOX
		for i in spawns.size():
			var at := spawns[i]
			check(arena.bounds().grow(0.5).has_point(at.origin), "%s spawn %d out of bounds" % [id, i])
			check(absf(at.basis.y.y - 1.0) < 0.001, "%s spawn %d is level" % [id, i])
			check((-at.basis.z).dot(-at.origin * Vector3(1, 0, 1)) >= 0.0, "%s spawn %d faces the middle" % [id, i])
			# Floor under the middle and all four corners of the largest robot.
			for corner: Vector3 in [Vector3.ZERO, Vector3(-2.2, 0, -2.7), Vector3(2.2, 0, -2.7), Vector3(-2.2, 0, 2.7), Vector3(2.2, 0, 2.7)]:
				var hit := _down(arena, at * (corner + Vector3.UP * 2.0), 4.0)
				check(not hit.is_empty() and absf((hit.position as Vector3).y - at.origin.y) < 0.12, "%s spawn %d has floor at %s" % [id, i, corner])
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = box
			query.collision_mask = Layers.WORLD
			query.transform = at.translated_local(Vector3.UP * (ROBOT_BOX.y * 0.5 + 0.15))
			check(arena.get_world_3d().direct_space_state.intersect_shape(query).is_empty(), "%s spawn %d is blocked" % [id, i])
			for k in i:
				check(at.origin.distance_to(spawns[k].origin) >= 7.0, "%s spawns %d and %d are too close" % [id, i, k])
			for second in 60:
				for hazard in arena.hazards:
					if not hazard is Sweeper:
						check(hazard.danger(at.origin, second * 0.5) < 0.5, "%s spawn %d in reach of %s" % [id, i, hazard.name])
			check(arena.danger_at(at.origin) < 0.3, "%s spawn %d is dangerous at the start" % [id, i])
		await _close(arena)


func test_floor_has_no_holes() -> void:
	for id in _ids():
		if id == &"skydeck":
			continue
		var arena := await _open(id)
		var area := arena.bounds()
		var missing := 0
		for i in 30:
			for k in 30:
				var at := area.position + Vector3((i + 0.5) / 30.0 * area.size.x, 0, (k + 0.5) / 30.0 * area.size.z)
				if _down(arena, Vector3(at.x, 60, at.z), 70.0).is_empty():
					missing += 1
		check_eq(missing, 0, "%s holes" % id)
		await _close(arena)


func test_quarry_surface_matches_collision() -> void:
	var arena := await _open(&"quarry")
	var worst := 0.0
	for i in 200:
		var at := Vector2(4.0 + i * 0.09, 0).rotated(i * 0.7)
		if at.distance_to(Vector2(-6, 9.6)) < 4.0 or at.distance_to(Vector2(10, -21.5)) < 4.5 or (absf(at.y + 1.0) < 4.5 and at.x > -16.5 and at.x < 12.5):
			continue
		var hit := _down(arena, Vector3(at.x, 30, at.y))
		worst = maxf(worst, absf((hit.position as Vector3).y - arena.call(&"height_at", at.x, at.y) as float))
	check(worst < 0.03, "drawn ground is off by %.3f" % worst)
	await _close(arena)


func test_hazards_follow_the_clock() -> void:
	for id in _ids():
		var a := Arena.create(id)
		var b := Arena.create(id)
		check_eq(a.hazards.size(), b.hazards.size())
		# One counts up tick by tick, the other jumps straight there.
		for tick in 60 * 40:
			a.clock = tick / 60.0
			if tick % 7 == 0:
				a.sync_to_clock()
		a.clock = 25.3
		b.clock = 25.3
		a.sync_to_clock()
		b.sync_to_clock()
		for i in a.hazards.size():
			check(a.hazards[i].transform.is_equal_approx(b.hazards[i].transform), "%s hazard %d differs" % [id, i])
			check_eq(a.hazards[i].stage_at(25.3), b.hazards[i].stage_at(25.3))
		a.free()
		b.free()


func test_warning_always_precedes_the_strike() -> void:
	for id in _ids():
		var arena := Arena.create(id)
		for hazard in arena.hazards:
			if hazard.warning_event == &"":
				continue
			var warned := 0.0
			var strikes := 0
			var last := ArenaHazard.Stage.IDLE
			for tick in 60 * 70:
				var stage := hazard.stage_at(tick / 60.0)
				if stage == ArenaHazard.Stage.WARNING:
					warned = warned + 1.0 / 60.0 if last == stage else 0.0
				elif stage == ArenaHazard.Stage.ACTIVE and last != stage:
					strikes += 1
					check(last == ArenaHazard.Stage.WARNING and warned > 1.4, "%s struck after %.2f s of warning" % [hazard.name, warned])
				last = stage
			check(strikes >= 2, "%s %s never strikes" % [id, hazard.name])
		arena.free()


func test_motion_is_smooth() -> void:
	for id in _ids():
		var arena := Arena.create(id)
		for hazard in arena.hazards:
			var last := hazard.transform
			for tick in 60 * 70:
				hazard.apply_clock(tick / 60.0)
				var tip := Vector3(0 if not hazard is Sweeper else 12, 0, 0)
				var step := (hazard.transform * tip).distance_to(last * tip)
				if tick > 0 and step > 0.5:
					check(false, "%s jumps %.2f m at %.2f s" % [hazard.name, step, tick / 60.0])
					break
				last = hazard.transform
		arena.free()


func test_saw_touches_a_robot_only_when_up() -> void:
	var arena := await _open(&"foundry")
	arena.simulate = true
	var saw := arena.hazards[0] as FloorSaw
	var robot := Robot.create(Presets.all()[0], 1, "Dummy", false)
	robot.position = Vector3(0, 1.0, 0)
	arena.add_child(robot)
	var events: Array[StringName] = []
	var listen := func(event: StringName, _pos: Vector3) -> void: events.append(event)
	GameEvents.arena_event.connect(listen)
	await physics_frames(3)
	var shape := BoxShape3D.new()
	shape.size = Vector3(4, 3, 4)
	var found := saw.robots_in(shape, Transform3D(Basis.IDENTITY, Vector3(0, 1, 0)))
	check_eq(found.size(), 1, "robots in the box")
	check(saw.may_hit(robot, 0.3) and not saw.may_hit(robot, 0.3), "hits are spaced out")
	arena.clock = 7.5
	await physics_frames(2)
	arena.clock = 10.0
	await physics_frames(2)
	check(events.has(&"saw_warning") and events.has(&"saw_up"), "events were %s" % [events])
	check_eq(arena.danger_at(Vector3.ZERO), 1.0)
	arena.clock = 4.0
	await physics_frames(2)
	check(arena.danger_at(Vector3.ZERO) < 0.5, "idle saw is no big danger")
	GameEvents.arena_event.disconnect(listen)
	robot.queue_free()
	await physics_frames(2)
	await _close(arena)


func test_skydeck_edges() -> void:
	var arena := Arena.create(&"skydeck")
	check(arena.danger_at(Vector3(0, 0, 30.2)) < 0.05, "ring middle")
	check(arena.danger_at(Vector3(0, 0, 22)) < 0.05, "bridge middle")
	check(arena.danger_at(Vector3(22, 0, 22).normalized() * 22.0) == 1.0, "gap")
	check(arena.danger_at(Vector3(0, 0, 40)) == 1.0, "outside")
	check(arena.danger_at(Vector3(3.3, 0, 22)) > 0.8, "bridge edge")
	arena.free()


func test_preview_camera_sees_the_middle() -> void:
	for id in _ids():
		var arena := Arena.create(id)
		var view := arena.preview_camera()
		check((-view.basis.z).angle_to(-view.origin) < 0.4, "%s preview" % id)
		arena.free()


func test_quarry_rim_is_closed() -> void:
	var arena := await _open(&"quarry")
	var space := arena.get_world_3d().direct_space_state
	for i in 90:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 90)
		var ray := PhysicsRayQueryParameters3D.create(Vector3(0, 12, 0), Vector3(0, 12, 0) + dir * 60.0, Layers.WORLD)
		var hit := space.intersect_ray(ray)
		check(not hit.is_empty() and (hit.position as Vector3).length() < 47.0, "open towards %s" % dir)
	await _close(arena)


func test_hazards_hurt_whoever_stays() -> void:
	for entry: Array in [[&"foundry", &"FloorSaw"], [&"foundry", &"Crusher"], [&"skydeck", &"Sweeper"], [&"quarry", &"BlastCharge"]]:
		var arena := await _open(entry[0])
		arena.simulate = true
		var hazard: ArenaHazard = arena.hazards.filter(func(h: ArenaHazard) -> bool: return h.name == entry[1])[0]
		var at := hazard.event_position()
		if hazard is Crusher:
			at = hazard.global_transform * Vector3(0, 0, -2.5)
		elif hazard is Sweeper:
			at = Vector3(0, 0, 9)
		at.y = maxf(arena.call(&"height_at", at.x, at.z) if arena.has_method(&"height_at") else 0.0, 0.0)
		var robot := Robot.create(Presets.all()[0], 1, "Dummy", true)
		arena.add_child(robot)
		robot.place_on_ground(Transform3D(Basis.IDENTITY, at))
		arena.clock = hazard.offset + 1.0
		var full := robot.health_fraction()
		for i in 400:
			arena.clock += 1.0 / 60.0
			await physics_frames(1)
			if robot.health_fraction() < full:
				break
		check(robot.health_fraction() < full, "%s does nothing" % entry[1])
		await _close(arena)
