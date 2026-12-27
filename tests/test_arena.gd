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
	check_eq(_ids(), [&"foundry", &"skydeck", &"quarry", &"neon", &"caldera", &"thin_ice", &"scrapyard", &"pinball", &"temple", &"spillway", &"downtown", &"highlands"] as Array[StringName])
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


func test_caldera_surface_matches_collision() -> void:
	var arena := await _open(&"caldera")
	var worst := 0.0
	for i in 200:
		var at := Vector2(4.0 + i * 0.09, 0).rotated(i * 0.7)
		var hit := _down(arena, Vector3(at.x, 30, at.y))
		worst = maxf(worst, absf((hit.position as Vector3).y - arena.call(&"height_at", at.x, at.y) as float))
	check(worst < 0.03, "drawn ground is off by %.3f" % worst)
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


func test_rims_are_closed() -> void:
	for id: StringName in [&"quarry", &"caldera", &"thin_ice", &"scrapyard", &"pinball", &"temple", &"spillway", &"downtown", &"highlands"]:
		var arena := await _open(id)
		var reach := Vector2(arena.bounds().size.x, arena.bounds().size.z).length() * 0.5 + 8.0
		var space := arena.get_world_3d().direct_space_state
		for i in 90:
			var dir := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 90)
			var ray := PhysicsRayQueryParameters3D.create(Vector3(0, 12, 0), Vector3(0, 12, 0) + dir * reach * 1.2, Layers.WORLD)
			var hit := space.intersect_ray(ray)
			check(not hit.is_empty() and (hit.position as Vector3).length() < reach, "%s is open towards %s" % [id, dir])
		await _close(arena)


func test_flood_spares_the_high_ground() -> void:
	var arena := Arena.create(&"caldera")
	var tide := arena.hazards.filter(func(h: ArenaHazard) -> bool: return h is LavaTide)[0] as LavaTide
	var basin := Vector3(12, 0.0, 14)
	var near_ramp := Vector3(14, 1.3, 14)
	arena.clock = 5.0
	check(arena.danger_at(basin) < 0.3, "basin is dry at first")
	check_eq(arena.danger_at(Vector3(18, -1.1, 7.6)), 1.0, "standing lava burns")
	arena.clock = tide.offset + 1.0
	check(arena.danger_at(basin) > 0.5, "warning counts")
	check(arena.danger_at(near_ramp) < arena.danger_at(Vector3(0.5, 0.0, 22.5)), "danger falls towards the way out")
	arena.clock = tide.offset + LavaTide.WARN + LavaTide.RISE + 1.0
	check_eq(arena.danger_at(basin), 1.0, "flooded")
	for spawn in arena.spawn_points():
		check_eq(arena.danger_at(spawn.origin), 0.0, "terrace is dry")
	arena.free()


func test_ice_leaves_a_way_round_the_holes() -> void:
	var arena := Arena.create(&"thin_ice")
	var slabs := arena.hazards.filter(func(h: ArenaHazard) -> bool: return h is IceSlab)
	check(slabs.size() > 20, "%d slabs" % slabs.size())
	for tick in 4 * 80:
		var gone := slabs.filter(func(slab: IceSlab) -> bool: return slab.depth(tick * 0.25) > 0.0)
		for i in gone.size():
			for k in i:
				var gap: float = (gone[i] as IceSlab).event_position().distance_to((gone[k] as IceSlab).event_position())
				check(gap > 8.0, "neighbours sink together at %.2f s" % (tick * 0.25))
	arena.free()


func test_robot_falls_through_broken_ice() -> void:
	var arena := await _open(&"thin_ice")
	arena.simulate = true
	var slab := arena.hazards.filter(func(h: ArenaHazard) -> bool: return h is IceSlab)[0] as IceSlab
	var robot := Robot.create(Presets.all()[0], 1, "Dummy", true)
	arena.add_child(robot)
	robot.place_on_ground(Transform3D(Basis.IDENTITY, slab.event_position()))
	arena.clock = slab.offset + 0.5
	for i in 90:
		arena.clock += 1.0 / 60.0
		await physics_frames(1)
	check(robot.core_position().y > 0.0, "the slab holds during the warning")
	for i in 240:
		arena.clock += 1.0 / 60.0
		await physics_frames(1)
	check(robot.core_position().y < arena.kill_height, "it fell to %.1f" % robot.core_position().y)
	await _close(arena)


func test_belts_carry_robots() -> void:
	var arena := await _open(&"scrapyard")
	arena.simulate = true
	var belt := arena.hazards.filter(func(h: ArenaHazard) -> bool: return h is Conveyor)[0] as Conveyor
	var robot := Robot.create(Presets.all()[0], 1, "Dummy", true)
	arena.add_child(robot)
	robot.place_on_ground(belt.global_transform.translated_local(Vector3(0, 0, 8)))
	var from := robot.global_position
	await physics_frames(90)
	var moved := (robot.global_position - from).dot(-belt.global_basis.z)
	check(moved > 3.0, "carried %.1f m" % moved)
	await _close(arena)


func test_magnet_carries_robots_to_the_shredder() -> void:
	var arena := await _open(&"scrapyard")
	arena.simulate = true
	var magnet := arena.hazards.filter(func(h: ArenaHazard) -> bool: return h is CraneMagnet)[0] as CraneMagnet
	arena.clock = magnet.offset + CraneMagnet.WARN - 0.1
	var robot := Robot.create(Presets.all()[0], 1, "Dummy", true)
	arena.add_child(robot)
	robot.place_on_ground(Transform3D(Basis.IDENTITY, magnet.spot(arena.clock)))
	var highest := 0.0
	var nearest := INF
	for i in 420:
		arena.clock += 1.0 / 60.0
		await physics_frames(1)
		highest = maxf(highest, robot.core_position().y)
		nearest = minf(nearest, Vector2(robot.core_position().x, robot.core_position().z).length())
	check(highest > 4.0 and highest < 10.0, "lifted to %.1f m" % highest)
	check(nearest < 3.0, "came within %.1f m of the shredder" % nearest)
	check(robot.health_fraction() < 1.0, "the shredder bit it")
	await _close(arena)


func test_hazards_hurt_whoever_stays() -> void:
	for entry: Array in [[&"foundry", &"FloorSaw"], [&"foundry", &"Crusher"], [&"skydeck", &"Sweeper"], [&"quarry", &"BlastCharge"],
			[&"caldera", &"LavaTide"], [&"scrapyard", &"Shredder"], [&"pinball", &"Bumper"], [&"pinball", &"FlipperArm"],
			[&"temple", &"RollingStone"], [&"spillway", &"FlashFlood"], [&"downtown", &"Tram"], [&"highlands", &"Lightning"]]:
		var arena := await _open(entry[0])
		arena.simulate = true
		var hazard: ArenaHazard = arena.hazards.filter(func(h: ArenaHazard) -> bool: return h.name == entry[1])[0]
		var at := hazard.event_position()
		if hazard is Crusher:
			at = hazard.global_transform * Vector3(0, 0, -2.5)
		elif hazard is Sweeper:
			at = Vector3(0, 0, 9)
		elif hazard is LavaTide:
			at = Vector3(12, 0, 14)
		elif hazard is Bumper:
			at.z += (hazard as Bumper).radius + 1.2
		elif hazard is FlipperArm:
			at.z -= 2.0
		elif hazard is RollingStone:
			var stone := hazard as RollingStone
			at = Vector3(0, 0, stone.track).rotated(Vector3.UP, stone.angle(0.0) + 0.7)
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


func test_some_arenas_are_big() -> void:
	var sizes: Dictionary[StringName, float] = {}
	for id in _ids():
		var arena := Arena.create(id)
		sizes[id] = arena.bounds().size.x
		arena.free()
	for id: StringName in [&"spillway", &"downtown", &"highlands"]:
		check(sizes[id] > sizes[&"quarry"] * 1.5, "%s is %.0f m wide" % [id, sizes[id]])


func test_highlands_surface_matches_collision() -> void:
	var arena := await _open(&"highlands")
	var worst := 0.0
	var bare := 0
	var start := arena.spawn_points()[0].origin
	var ground: int = _down(arena, start + Vector3.UP * 20.0, 60.0).shape
	for i in 300:
		var at := Vector2(4.0 + i * 0.22, 0).rotated(i * 0.7)
		var hit := _down(arena, Vector3(at.x, 30, at.y), 60.0)
		var off := (hit.position as Vector3).y - (arena.call(&"height_at", at.x, at.y) as float)
		# Anything else that is hit from above is a rock, a roof or a tree.
		if hit.shape != ground and off > 0.0:
			continue
		bare += 1
		worst = maxf(worst, absf(off))
	check(worst < 0.03, "drawn ground is off by %.3f" % worst)
	check(bare > 200, "only %d of 300 places were bare ground" % bare)
	await _close(arena)


func test_flood_sweeps_robots_down_the_canal_but_not_off_the_banks() -> void:
	var arena := await _open(&"spillway")
	arena.simulate = true
	var flood := arena.hazards.filter(func(h: ArenaHazard) -> bool: return h is FlashFlood)[0] as FlashFlood
	var wet := Robot.create(Presets.all()[0], 1, "Wet", true)
	var dry := Robot.create(Presets.all()[0], 2, "Dry", true)
	arena.add_child(wet)
	arena.add_child(dry)
	wet.place_on_ground(Transform3D(Basis.IDENTITY, Vector3(-40, 0, 0)))
	dry.place_on_ground(arena.spawn_points()[0])
	var stayed := dry.global_position
	arena.clock = flood.offset + 1.0
	check(arena.danger_at(Vector3(-40, 0, 0)) > 0.5, "the canal is dangerous once the sirens howl")
	check(arena.way_out(Vector3(-40, 0, 5)).z > 0.9, "the way out is the nearer bank")
	arena.clock = flood.offset + FlashFlood.WARN
	for i in 360:
		arena.clock += 1.0 / 60.0
		await physics_frames(1)
	check(wet.global_position.x > -10.0, "swept to %.0v" % wet.global_position)
	check(dry.global_position.distance_to(stayed) < 0.5, "the promenade stays dry")
	await _close(arena)


func test_bumper_throws_robots_back() -> void:
	var arena := await _open(&"pinball")
	arena.simulate = true
	var bumper := arena.hazards.filter(func(h: ArenaHazard) -> bool: return h is Bumper)[0] as Bumper
	var robot := Robot.create(Presets.all()[0], 1, "Ball", true)
	arena.add_child(robot)
	robot.place_on_ground(Transform3D(Basis.IDENTITY, bumper.position + Vector3(0, 0, bumper.radius + 3.5)))
	robot.linear_velocity = Vector3(0, 0, -9)
	var fastest := 0.0
	for i in 60:
		await physics_frames(1)
		fastest = maxf(fastest, robot.linear_velocity.z)
	check(fastest > 6.0 and fastest < 14.0, "thrown back at %.1f m/s" % fastest)
	await _close(arena)


func test_tram_passes_only_when_announced() -> void:
	var arena := Arena.create(&"downtown")
	var middle := Vector3(0, 0, 30)
	var trams := arena.hazards.filter(func(h: ArenaHazard) -> bool: return h is Tram)
	check_eq(trams.size(), 2)
	for tram: Tram in trams:
		for second in 120:
			tram.apply_clock(second * 0.5)
			var inside: bool = absf(tram.place(second * 0.5)) < arena.bounds().end.x + tram.size.z * 0.5
			check(not inside or tram.stage_at(second * 0.5) == ArenaHazard.Stage.ACTIVE, "a tram stands in the arena at %.1f s" % (second * 0.5))
	arena.clock = 1.0
	check(arena.danger_at(middle) < 0.3, "an idle line may be crossed")
	# The trams must not meet on the crossing.
	for tick in 60 * 60:
		var close := trams.filter(func(tram: Tram) -> bool: return absf(tram.place(tick / 60.0)) < 12.0)
		if close.size() > 1:
			check(false, "both trams on the crossing at %.1f s" % (tick / 60.0))
			break
	arena.free()


func test_bots_can_find_a_way_between_all_spawn_points() -> void:
	for entry in Arena.list():
		var arena := Arena.create(entry.id)
		add_child(arena)
		await physics_frames(2)
		arena.routes.finish()
		var points := arena.spawn_points()
		for i in points.size():
			var from := points[i].origin
			var to := points[(i + 1) % points.size()].origin
			check(arena.routes.is_connected_to(from, to), "%s: no way from %.0v to %.0v" % [entry.id, from, to])
			# The map counts RouteMap.EDGE_MARGIN less next to a drop into nothing.
			check(arena.routes.room_at(from) > 1.5 - RouteMap.EDGE_MARGIN, "%s: %.1f m of room at %.0v" % [entry.id, arena.routes.room_at(from), from])
		arena.free()
