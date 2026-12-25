extends TestCase
## Effects and sound: sample quality, caps and robustness.


func test_every_sound_is_clean() -> void:
	for id in SfxBank.NAMES:
		var synth := SfxBank.render(id)
		if synth == null:
			check(false, "%s has no recipe" % id)
			continue
		var stats := _measure(synth.out)
		check(is_finite(stats.power) and stats.peak < 0.95 and stats.peak > 0.3, "%s peaks at %.2f" % [id, stats.peak])
		check(stats.power > 0.0004, "%s is nearly silent" % id)
		check(absf(stats.mean) < 0.03, "%s has a DC offset of %.3f" % [id, stats.mean])
		if SfxBank.LOOPS.has(id):
			_check_seam(id, synth.out)
		else:
			check(absf(synth.out[0]) < 0.01 and absf(synth.out[-1]) < 0.01, "%s starts or ends with a click" % id)
			check(Sfx.MIX.has(id), "%s has no mix entry" % id)
	for id: StringName in Sfx.MIX:
		check(SfxBank.NAMES.has(id), "%s is mixed but never made" % id)


func test_music_loops() -> void:
	var threads: Array[Thread] = []
	for id in SfxMusic.TRACKS:
		var thread := Thread.new()
		thread.start(_render_track.bind(id))
		threads.append(thread)
	for i in threads.size():
		while threads[i].is_alive():
			await get_tree().process_frame
		var pcm: PackedByteArray = threads[i].wait_to_finish()
		var id := SfxMusic.TRACKS[i]
		var left := PackedFloat32Array()
		left.resize(pcm.size() >> 2)
		for k in left.size():
			left[k] = pcm.decode_s16(k * 4) / 32768.0
		var stats := _measure(left)
		check(left.size() > SfxSynth.RATE * 30, "%s is too short" % id)
		check(stats.peak < 0.95 and stats.power > 0.01, "%s peak %.2f power %.4f" % [id, stats.peak, stats.power])
		check(absf(stats.mean) < 0.01, "%s has a DC offset" % id)
		_check_seam(id, left)


func test_music_render_can_be_cancelled() -> void:
	var composer := SfxMusic.new()
	composer.cancelled = true
	check(composer.render(&"calm").is_empty(), "cancelled render returned data")


func test_cache_round_trip() -> void:
	var pcm := PackedByteArray([1, 2, 3, 4, 5, 6])
	SfxBank.cache_write(&"_test", pcm)
	check_eq(SfxBank.cache_read(&"_test"), pcm)
	var path := SfxBank.CACHE_DIR + "/_test.pcm"
	var bytes := FileAccess.get_file_as_bytes(path)
	bytes[-1] ^= 255
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	check_eq(SfxBank.cache_read(&"_test"), PackedByteArray(), "damaged file")
	DirAccess.remove_absolute(path)
	check_eq(SfxBank.cache_read(&"_missing"), PackedByteArray())


func test_events_for_unknown_and_freed_robots() -> void:
	_wake()
	var robot := _robot(-77)
	check_eq(Fx.robot(-77), robot)
	Sfx.attach_engine(robot)
	Fx.set_thruster(robot.parts[0].visual, true)
	_fire_everything(-77, 1)
	await _frames(12)
	robot.free()
	_fire_everything(-77, 2)
	_fire_everything(987654, 3)
	Fx.set_thruster(null, true)
	Sfx.attach_engine(null)
	await _frames(12)
	check_eq(Fx.robot(-77), null)
	check_eq(Fx._thrusters.size(), 0, "thruster of a freed robot")
	check(not Fx.part_position(-77, 0).is_finite(), "position of a freed robot")
	_sleep()


func test_pools_stay_within_caps() -> void:
	_wake()
	var camera := Camera3D.new()
	add_child(camera)
	camera.make_current()
	var robots: Array[Robot] = []
	for i in 8:
		var robot := _robot(-100 - i)
		robot.position = Vector3(i * 2.0, 1, -8)
		robots.append(robot)
	var node_count := Fx._root.get_child_count() + Fx._particles.get_child_count() + Sfx.get_child_count() + Sfx._world.get_child_count()
	for i in 40:
		GameEvents.shot.emit(-100 - i, 0, &"bullet", Vector3(i % 5, 1, -6), Vector3(0, 1, -20))
	var copies := 0
	for voice in Sfx._voices:
		copies += int(voice.player.playing)
	check_eq(copies, Sfx.MIX[&"bullet"][1], "bullet voices")
	for frame in 25:
		for i in 8:
			_fire_everything(-100 - i, 5000 + frame * 8 + i)
			Fx.set_thruster(robots[i].parts[0].visual, true)
		await get_tree().process_frame
	for batch: FxBatch in [Fx._beams, Fx._glows, Fx._rings, Fx._scorches, Fx._bubbles]:
		check(batch.live <= batch.cap, "batch holds %d of %d" % [batch.live, batch.cap])
	check(Fx._flights.size() <= Fx.MAX_FLIGHTS, "%d flights" % Fx._flights.size())
	check(Fx._streams.size() <= Fx.MAX_STREAMS, "%d streams" % Fx._streams.size())
	check(Fx._pending.size() <= 16, "%d pending blasts" % Fx._pending.size())
	check(Sfx.active_loop_count() <= Sfx.MAX_SOURCES, "%d loops" % Sfx.active_loop_count())
	check(Sfx.playing_voice_count() <= Sfx.VOICES + Sfx.LOOP_VOICES, "too many voices")
	check_eq(Fx._root.get_child_count() + Fx._particles.get_child_count() + Sfx.get_child_count() + Sfx._world.get_child_count(),
		node_count, "nodes were added while playing")
	check(Fx.shake >= 0.0 and Fx.shake <= 1.0, "shake is %f" % Fx.shake)
	Fx.clear()
	check_eq(Fx._particles.active_count() + Fx._beams.live + Fx._flights.size(), 0, "left after clear")
	for robot in robots:
		robot.free()
	camera.free()
	_sleep()


func test_shake_depends_on_distance() -> void:
	var camera := Camera3D.new()
	add_child(camera)
	camera.make_current()
	Fx.shake = 0.0
	GameEvents.explosion.emit(Vector3(500, 0, 0), 2.5, &"shell")
	check_eq(Fx.shake, 0.0, "far blast")
	GameEvents.explosion.emit(Vector3(15, 0, 0), 2.5, &"shell")
	var far := Fx.shake
	Fx.shake = 0.0
	GameEvents.explosion.emit(Vector3(3, 0, 0), 2.5, &"shell")
	check(far > 0.0 and Fx.shake > far, "near %f, far %f" % [Fx.shake, far])
	Fx.shake = 0.0
	camera.free()


func test_volumes_and_result() -> void:
	for bus: StringName in [&"Sfx", &"Music"]:
		var index := AudioServer.get_bus_index(bus)
		check(index > 0, "bus %s is missing" % bus)
		var level: float = Settings.value("volume_" + String(bus).to_lower())
		check(absf(AudioServer.get_bus_volume_db(index) - linear_to_db(level)) < 0.01, "volume of %s" % bus)
	var robot := _robot(-5)
	robot.team = 1
	GameEvents.local_robot_changed.emit(robot)
	check_eq(Sfx.local_result({winner = -5}), 1)
	check_eq(Sfx.local_result({winner_id = 4}), 0)
	check_eq(Sfx.local_result({winning_team = 1}), 1)
	check_eq(Sfx.local_result({winners = [3, -5]}), 1)
	check_eq(Sfx.local_result({}), 2)
	GameEvents.local_robot_changed.emit(null)
	robot.free()


# Helpers ----------------------------------------------------------------------

func _render_track(id: StringName) -> PackedByteArray:
	return SfxMusic.new().render(id)


func _measure(samples: PackedFloat32Array) -> Dictionary:
	var peak := 0.0
	var power := 0.0
	var mean := 0.0
	for x in samples:
		peak = maxf(peak, absf(x))
		power += x * x
		mean += x
	return {peak = peak, power = power / samples.size(), mean = mean / samples.size()}


## The step across the loop point must be no larger than steps found inside the loop.
func _check_seam(id: StringName, samples: PackedFloat32Array) -> void:
	var largest := 0.0
	for i in range(1, mini(samples.size(), SfxSynth.RATE)):
		largest = maxf(largest, absf(samples[i] - samples[i - 1]))
	var jump := absf(samples[0] - samples[-1])
	check(jump <= largest, "%s jumps by %.3f at its loop point, at most %.3f elsewhere" % [id, jump, largest])


## Switches the effects on in a headless run, with short stand-ins for the samples.
func _wake() -> void:
	Fx.start()
	var pcm := PackedByteArray()
	pcm.resize(SfxSynth.RATE * 2)
	for id in SfxBank.NAMES:
		Sfx._store(id, SfxSynth.stream(pcm, false, SfxBank.LOOPS.has(id)))


func _sleep() -> void:
	Fx.clear()
	Fx.enabled = false
	Sfx.silence()
	Sfx._streams.clear()


func _robot(id: int) -> Robot:
	var robot := Robot.create(RobotBlueprint.create_default(), id, "Test", false)
	add_child(robot)
	return robot


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _fire_everything(id: int, serial: int) -> void:
	var at := Vector3(serial % 7, 1, -6)
	for fx: StringName in [&"bullet", &"pellet", &"laser", &"flame", &"unheard_of"]:
		GameEvents.shot.emit(id, serial % 3, fx, at, at + Vector3(0, -1, -9))
	GameEvents.shot.emit(id, 0, &"bullet", at, at)
	for fx: StringName in [&"shell", &"rocket", &"unheard_of"]:
		GameEvents.projectile_spawned.emit(serial * 3 + int(fx == &"rocket"), id, fx, at, Vector3(0, 0, -30))
	if serial % 2 == 0:
		GameEvents.projectile_ended.emit(serial * 3, at, Vector3.ZERO)
	GameEvents.projectile_ended.emit(-serial, at, Vector3.UP)
	for action: StringName in [&"flip", &"swing", &"shield_on", &"shield_off", &"repair", &"self_right", &"dance"]:
		GameEvents.weapon_action.emit(id, 0, action)
		GameEvents.weapon_action.emit(id, 99, action)
	for amount: float in [0.5, 7.0, 18.0, 90.0]:
		GameEvents.hit.emit(id, 0, amount, at, 0)
	GameEvents.parts_destroyed.emit(id, PackedInt32Array([0, 1, 2, 500]), id)
	GameEvents.parts_destroyed.emit(id, PackedInt32Array(), id)
	GameEvents.robot_destroyed.emit(id, 0, at)
	GameEvents.explosion.emit(at, 2.5, &"shell")
	GameEvents.explosion.emit(at, 5.0, &"core")
	GameEvents.arena_event.emit(&"piston_slam", at)
	GameEvents.arena_event.emit(&"zap", at)
	GameEvents.ui_sound.emit(&"click")
	GameEvents.ui_sound.emit(&"unheard_of")
