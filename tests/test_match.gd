extends TestCase
## Round logic on the host, with stand-in robots. tests/match/run.sh covers the network.

const FakeRobotScript := preload("res://tests/match/fake_robot.gd")

var game: Match
var states: Array[int] = []
var infos: Array[Dictionary] = []


func _start(bots: int, config := {}) -> void:
	Match.robot_factory = FakeRobotScript.make
	Net.start_solo()
	for i in bots:
		Net.add_bot(Presets.all()[0], 1)
	Net.config = {arena = &"foundry", mode = "ffa", rounds = 2, time = 60}.merged(config, true)
	GameEvents.match_state_changed.connect(_on_state)


func _open() -> void:
	game = (load("res://scenes/match.tscn") as PackedScene).instantiate()
	game.countdown_time = 0.05
	game.round_end_time = 0.05
	add_child(game)
	await _until(Match.State.FIGHT)


func _on_state(state: int, info: Dictionary) -> void:
	states.append(state)
	infos.append(info)


func _until(state: Match.State, limit := 240) -> void:
	for i in limit:
		if game.state == state:
			return
		await get_tree().physics_frame
	check(false, "never reached %s, still %s" % [Match.State.keys()[state], Match.State.keys()[game.state]])


func _close() -> void:
	GameEvents.match_state_changed.disconnect(_on_state)
	game.queue_free()
	await get_tree().process_frame
	Match.robot_factory = Robot.create
	Net.leave()
	Net.config = {arena = &"foundry", mode = "ffa", rounds = 2, time = 180}


func test_plays_rounds_until_someone_has_enough_wins() -> void:
	_start(2)
	await _open()
	check_eq(game.robots.size(), 3)
	check_eq(game.local_robot, game.robots[1])
	check(game.robots[-1].get_node_or_null(^"Brain") is BotBrain, "bot has a brain")
	check(game.robots[1].get_node_or_null(^"Brain") == null, "human has none")
	check(game.robots[1].controls_enabled and game.arena.simulate, "fighting")
	var first_robot := game.local_robot
	var first_arena := game.arena
	game.kill_robot(-1, 1)
	game.kill_robot(1, -2)
	await _until(Match.State.ROUND_END)
	check_eq(game.info.winner_id, -2)
	check(not game.robots[-2].controls_enabled and not game.arena.simulate, "calm after the round")
	await _until(Match.State.FIGHT)
	check_eq(game.round_number, 2)
	check(not is_instance_valid(first_robot) and not is_instance_valid(first_arena), "old round is freed")
	check_eq(String(game.robots[1].name), "Robot_1")
	check_eq(String(game.arena.name), "Arena")
	check(game.arena.clock < 1.0, "the arena clock restarts")
	game.kill_robot(1, -2)
	game.kill_robot(-1, -2)
	await _until(Match.State.MATCH_END)
	check_eq(game.info.winner_id, -2)
	check(game.info.winner_name != "", "the winner has a name")
	check_eq(game.scores[-2].wins, 2)
	check_eq(game.scores[-2].kills, 3)
	check_eq(game.scores[1].kills, 1)
	check_eq(game.scores[1].deaths, 2)
	check_eq(states, [0, 1, 2, 3, 1, 2, 3, 4] as Array[int])
	for key: String in ["round", "time", "winner_id", "winner_name", "winner_team", "scores"]:
		check(infos[-1].has(key), "info has %s" % key)

	game.request_rematch()
	check_eq(game.state, Match.State.COUNTDOWN)
	check_eq(game.round_number, 1)
	check_eq(game.scores[-2].wins, 0)
	await _close()


func test_draws_are_replayed_but_not_forever() -> void:
	_start(1)
	await _open()
	for i in Match.MAX_DRAWS:
		check_eq(game.round_number, 1)
		game.kill_robot(1)
		game.kill_robot(-1)
		await _until(Match.State.ROUND_END)
		check_eq(game.info.winner_id, 0)
		if i < Match.MAX_DRAWS - 1:
			await _until(Match.State.FIGHT)
	await _until(Match.State.MATCH_END)
	check_eq(game.info.winner_id, 0)
	check_eq(game.info.winner_name, "")
	await _close()


func test_time_out_goes_to_the_healthiest() -> void:
	_start(1, {rounds = 1})
	await _open()
	game.robots[-1].apply_damage(1, 50.0, 1, Vector3.ZERO)
	game.time_left = 0.0
	await _until(Match.State.MATCH_END)
	check_eq(game.info.winner_id, 1)
	check_eq(game.scores[1].damage, 50.0)
	check_eq(game.scores[1].kills, 0)
	await _close()


func test_teams_win_together_and_spawn_apart() -> void:
	_start(3, {mode = "teams", rounds = 1})
	for id: int in [-1, -2, -3]:
		Net.players[id].team = 0 if id == -1 else 1
	await _open()
	check_eq(game.robots[-1].team, 0)
	check_eq(game.robots[-2].team, 1)
	var a := game.robots[1].position
	check(a.distance_to(game.robots[-1].position) < a.distance_to(game.robots[-2].position), "friends are closer")
	check(a.distance_to(game.robots[-1].position) < a.distance_to(game.robots[-3].position), "friends are closer")
	game.robots[-1].apply_damage(1, 5.0, 1, Vector3.ZERO)
	check_eq(game.scores[1].damage, 0.0, "friendly fire earns nothing")
	game.kill_robot(1, -2)
	game.kill_robot(-2, -1)
	await physics_frames(3)
	check_eq(game.state, Match.State.FIGHT)
	game.kill_robot(-3, -1)
	await _until(Match.State.MATCH_END)
	check_eq(game.info.winner_team, 0)
	check_eq(game.info.winner_name, "Team 1")
	check_eq(game.scores[1].wins, 1)
	check_eq(game.scores[-1].wins, 1)
	check_eq(game.scores[-2].wins, 0)
	await _close()


func test_falling_out_kills_and_credits_the_attacker() -> void:
	_start(1, {rounds = 1})
	await _open()
	game.robots[-1].last_attacker_id = 1
	game.robots[-1].position.y = game.arena.kill_height - 10.0
	await _until(Match.State.ROUND_END)
	check_eq(game.info.winner_id, 1)
	check_eq(game.scores[1].kills, 1)
	check_eq(game.scores[1].damage, 0.0)
	await _close()


func test_leaving_costs_the_robot_and_ends_a_lonely_match() -> void:
	_start(2)
	await _open()
	Net.players.erase(-1)
	Net.players_changed.emit()
	check(not game.robots[-1].alive, "the leaver's robot is gone")
	check_eq(game.state, Match.State.FIGHT)
	Net.players.erase(-2)
	Net.players_changed.emit()
	await _until(Match.State.MATCH_END)
	check_eq(game.info.winner_id, 1)
	check_eq(game.round_number, 1)
	await _close()


func test_network_input_is_checked_and_goes_stale() -> void:
	_start(1)
	Net.players[7] = Net.players[1].duplicate()
	game = null
	# Player 7 never loads, so the match has to start without them.
	var match_scene: Match = (load("res://scenes/match.tscn") as PackedScene).instantiate()
	match_scene.loading_timeout = 0.1
	match_scene.countdown_time = 0.05
	game = match_scene
	add_child(game)
	await _until(Match.State.FIGHT)
	var net := game.replicator
	var input := game.robots[7].input
	var data := [1.0, -0.5, 1, Vector3(1, 2, 3)]
	net.accept_input(7, game.epoch - 1, data)
	check_eq(input.throttle, 0.0, "an old round")
	net.accept_input(99, game.epoch, data)
	net.accept_input(7, game.epoch, [NAN, 0.0, 0, Vector3.ZERO])
	net.accept_input(7, game.epoch, ["x"])
	check_eq(input.throttle, 0.0, "malformed")
	net.accept_input(7, game.epoch, data)
	check(input.throttle == 1.0 and input.primary, "accepted")
	check_eq(game.robots[1].input.throttle, 0.0, "only the sender's robot")
	await physics_frames(35)
	check(input.throttle == 0.0 and not input.primary, "released when stale")
	check_eq(input.aim, Vector3(1, 2, 3), "the aim stays")
	await _close()


func test_loading_screen_covers_the_screen_until_everyone_is_ready() -> void:
	_start(1)
	Net.players[7] = Net.players[1].merged({name = "Slowpoke"}, true)
	game = (load("res://scenes/match.tscn") as PackedScene).instantiate()
	game.countdown_time = 0.05
	add_child(game)
	check(game.arena == null, "nothing heavy happens before the first picture")
	await get_tree().process_frame
	await get_tree().process_frame
	var screen := game.hud._root.find_children("*", "HudLoading", true, false)[0] as HudLoading
	check(screen.is_visible_in_tree() and screen.modulate.a == 1.0, "covers the screen")
	var reached := 0.0
	for i in 240:
		if game.loader.done:
			break
		check(game.loader.progress >= reached, "never goes back")
		reached = game.loader.progress
		await get_tree().process_frame
	check(game.loader.done and game.loader.progress == 1.0, "has loaded")
	for piece: GeometryInstance3D in game.arena.find_children("*", "GeometryInstance3D", true, false):
		check(piece.layers != 0, "%s is shown again" % piece.name)
	check(game.player.camera.current, "the player's camera is back")
	await physics_frames(5)
	check_eq(game.state, Match.State.LOADING, "waits for the other player")
	check_eq(game.waiting_for(), [7] as Array[int])
	check_eq(screen.status(), "Waiting for Slowpoke to load")
	Net.players.erase(7)
	Net.players_changed.emit()
	await _until(Match.State.FIGHT)
	await get_tree().create_timer(HudLoading.FADE_TIME + 0.2).timeout
	check(not screen.visible, "gone when the fight begins")
	await _close()


func test_leaving_while_loading_stops_the_work() -> void:
	_start(1)
	game = (load("res://scenes/match.tscn") as PackedScene).instantiate()
	add_child(game)
	await get_tree().process_frame
	game.closing = true
	for i in 10:
		await get_tree().process_frame
	check(game.arena == null and not game.loader.done, "stopped")
	await _close()


func test_silence_of_the_host_is_announced() -> void:
	_start(1)
	await _open()
	var notice := ConnectionNotice.new()
	notice.game = game
	game.add_child(notice)
	await get_tree().process_frame
	check(not notice.is_shown(), "nothing to say while the news flow")
	game.replicator.silence = 3.0
	await get_tree().process_frame
	await get_tree().process_frame
	check(notice.is_shown(), "shown")
	var box := notice._panel.get_global_rect()
	var screen := notice._panel.get_viewport_rect().size
	check(absf(box.get_center().x - screen.x * 0.5) < 2.0 and box.size.x < screen.x, "in the middle, got %s" % box)
	game.replicator.silence = 0.0
	await get_tree().process_frame
	check(not notice.is_shown(), "gone again")
	await _close()


func test_spectates_the_living_after_death() -> void:
	_start(3)
	await _open()
	await get_tree().process_frame
	check_eq(game.viewed_robot(), game.local_robot)
	game.kill_robot(1)
	await get_tree().process_frame
	check_eq(game.viewed_robot(), game.local_robot, "the wreck is shown first")
	game.player._wreck_timer = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	var watched := game.viewed_robot()
	check(watched != null and watched.alive, "then somebody alive")
	game.player.spectate_next()
	check(game.viewed_robot() != watched and game.viewed_robot().alive, "and the next one")
	await _close()


func test_camera_aims_past_its_own_robot() -> void:
	_start(1)
	await _open()
	var camera := game.player.camera
	var own := game.local_robot
	await physics_frames(10)
	camera.pitch = -0.8
	for i in 5:
		camera.update(0.2)
	var aim := camera.aim_point(own)
	check(absf(aim.y) < 0.05, "aims at the floor, got %s" % aim)
	check(own.to_local(aim).z < 0.0, "in front of the robot")
	check(camera.global_position.y > 0.0, "the camera stays above the floor")
	camera.pitch = 0.5
	for i in 5:
		camera.update(0.2)
	check(camera.global_position.y > 0.0, "even when it looks up")
	Fx.shake = 1.0
	camera.update(0.1)
	check(Fx.shake < 1.0, "shake decays")
	Fx.shake = 0.0
	await _close()


func test_spawn_choice_and_packet_splitting() -> void:
	var arena := Arena.create(&"foundry")
	var points := arena.spawn_points()
	arena.free()
	for count in [2, 5, 8]:
		var chosen := Match.pick_spread_points(points, count, 3)
		var unique := {}
		for index in chosen:
			unique[index] = true
		check_eq(unique.size(), count, "distinct points")
	var pair := Match.pick_spread_points(points, 2, 1)
	check(points[pair[0]].origin.distance_to(points[pair[1]].origin) > 20.0, "duels start far apart")
	check_eq(Match.pick_spread_points(points, 11, 0).size(), 11)

	var entries: Array = []
	for i in 40:
		entries.append([i, Vector3.ONE, "x".repeat(i * 3)])
	entries.append(["huge", "y".repeat(5000)])
	var batches := MatchReplicator.split_by_size(entries, 500)
	var joined: Array = []
	for batch in batches:
		var size := 0
		for entry: Variant in batch:
			size += var_to_bytes(entry).size()
		check(size <= 500 or batch.size() == 1, "batch of %d bytes" % size)
		joined += batch
	check_eq(joined, entries)


func test_works_with_the_real_robot() -> void:
	_start(1, {rounds = 1})
	Match.robot_factory = Robot.create
	await _open()
	await physics_frames(5)
	game.kill_robot(-1, 1)
	check(not game.robots[-1].alive, "dead")
	await _until(Match.State.MATCH_END)
	check_eq(game.info.winner_id, 1)
	check_eq(game.scores[1].kills, 1)
	check_eq(game.scores[1].damage, 0.0)
	await _close()


func test_secondary_zooms_only_with_railguns_alone() -> void:
	_start(1)
	Match.robot_factory = Robot.create
	await _open()
	var camera := game.player.camera
	var own := game.local_robot
	check(own.parts.any(func(p: Robot.PartState) -> bool: return p.def.category == PartDef.Category.WEAPON), "armed")
	game.player.paused = false
	Input.action_press(&"fire_secondary")
	await _settle()
	check(not camera.scoped and is_equal_approx(camera.magnification(), 1.0), "other weapons keep their button")
	for part in own.parts:
		if part.def.category == PartDef.Category.WEAPON:
			part.def = PartCatalog.get_def(&"railgun")
	var yaw := camera.yaw
	camera.look(Vector2(100, 0))
	var turned := angle_difference(yaw, camera.yaw)
	await _settle()
	check(camera.scoped and absf(camera.fov - OrbitCamera.SCOPE_FOV) < 0.01, "zoomed, not at %s" % camera.fov)
	yaw = camera.yaw
	camera.look(Vector2(100, 0))
	check(absf(angle_difference(yaw, camera.yaw)) < absf(turned) * 0.5, "the mouse turns it more slowly")
	var ahead := camera.global_position - camera.global_basis.z * 20.0
	check(camera.from_crosshair(ahead).length() < 0.02, "the crosshair is the centre")
	game.player.paused = true
	check(not game.player._wants_scope(), "a menu lets go of it")
	game.hud.close_menu()
	Input.action_release(&"fire_secondary")
	await _close()


func _settle() -> void:
	await get_tree().process_frame
	for i in 10:
		game.player.camera.update(0.05)
