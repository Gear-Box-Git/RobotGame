extends Node
## Real copies of the game talking over localhost, through the lobby, a match and back:
##   godot --headless --path . res://tests/net/processes.tscn
## Exits with 0 when everything passed. The copy started by hand hosts and launches the others:
##   alice  finds the game on the LAN, plays, and is still there when the host leaves
##   bob    joins by address and quits during the match
##   old    has another protocol version
##   cheat  offers illegal robots
##   vandal gets into the match and sends rubbish to everything a client can reach

const NetDouble := preload("res://tests/net/net_double.gd")
const TIMEOUT := 40.0

var _role := "host"
var _port := 0
var _failures := 0
var _ended := ""


func _ready() -> void:
	if get_parent().name != "Driver":
		# Screens replace the current scene, so the test itself must live outside it.
		var holder := Node.new()
		holder.name = "Driver"
		holder.add_child(load("res://tests/net/processes.gd").new())
		get_tree().root.add_child.call_deferred(holder)
		return
	var args := OS.get_cmdline_user_args()
	_port = 30000 + OS.get_process_id() % 20000
	if args.size() == 2:
		_role = args[0]
		_port = args[1].to_int()
	Settings._values["player_name"] = _role.capitalize()
	Net.session_ended.connect(func(reason: String) -> void: _ended = reason)
	get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
		_check(false, "gave up after %d s" % TIMEOUT)
		_finish())
	await call("_run_" + _role)
	_finish()


func _finish() -> void:
	Net.leave()
	get_tree().quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	print("%s %-6s %s" % ["ok  " if condition else "FAIL", _role, message])
	_failures += int(not condition)


func _until(condition: Callable, message: String, seconds := 15.0) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	_check(condition.call(), message)


func _launch(role: String) -> int:
	return OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"res://tests/net/processes.tscn", "--", role, str(_port)])


func _exited_well(pid: int, role: String) -> void:
	await _until(func() -> bool: return not OS.is_process_running(pid), "%s has quit" % role)
	_check(OS.get_process_exit_code(pid) == 0, "%s reports success" % role)


func _run_host() -> void:
	_check(Net.host(_port) == OK, "hosts on port %d" % _port)
	var pids: Dictionary[String, int] = {}
	for role: String in ["alice", "bob", "old", "cheat", "vandal"]:
		pids[role] = _launch(role)
	await _exited_well(pids.old, "old")
	await _exited_well(pids.cheat, "cheat")
	await _until(func() -> bool: return Net.players.size() == 4, "alice, bob and vandal are in")
	_check(Net.start_blocker() != "", "cannot start yet: " + Net.start_blocker())
	Net.set_config("rounds", 3)
	Net.add_bot(Presets.all()[0], 2)
	await _until(func() -> bool: return Net.start_blocker() == "", "everyone is ready")
	Net.start_match()
	await _until(func() -> bool: return get_tree().current_scene is Match, "the match opens")
	var game := get_tree().current_scene as Match
	await _until(func() -> bool: return game.state == Match.State.FIGHT, "the fight begins")
	await _exited_well(pids.vandal, "vandal")
	_check(is_instance_valid(game) and game.state == Match.State.FIGHT, "the fight survives the vandal")
	_check(game.robots.size() == 5 and Net.players.has(-1) and Net.players[1].name == "Host" and Net.config.rounds == 3, "nothing was changed")
	_check(game.robots.values().all(func(robot: Robot) -> bool:
		return robot.global_position.is_finite() and robot.input.aim.is_finite() and absf(robot.input.throttle) <= 1.0), "all robots are sound")
	await _exited_well(pids.bob, "bob")
	await _until(func() -> bool: return Net.players.size() == 3, "bob is gone from the roster")
	Net.return_to_lobby()
	await _until(func() -> bool: return Net.start_blocker() == "", "alice is ready again after the match")
	Net.leave()
	await _exited_well(pids.alice, "alice")


func _run_alice() -> void:
	Net.start_discovery()
	var found := {}
	await _until(func() -> bool:
		for entry in Net.hosts:
			if entry.port == _port:
				found.merge(entry, true)
		return not found.is_empty(), "the host shows up on the LAN")
	Net.stop_discovery()
	Net.join(found.get("ip", "127.0.0.1"), _port)
	await _play()
	await _until(func() -> bool: return App.current == &"lobby", "returns to the lobby")
	_check(not Net.players[Net.local_id()].ready, "must get ready again")
	Net.set_ready(true)
	await _until(func() -> bool: return _ended != "", "the host leaving ends the session")
	_check(_ended == "The host closed the game.", _ended)
	_check(not Net.is_active(), "nothing is left of the session")


func _run_bob() -> void:
	Net.join("127.0.0.1", _port)
	await _play()


func _play() -> void:
	await _until(func() -> bool: return Net.players.has(-1) and Net.config.rounds == 3, "roster and rules arrive")
	_check(Net.players[1].name == "Host" and Net.players[Net.local_id()].name == _role.capitalize(), "names are right")
	Net.set_ready(true)
	await _until(func() -> bool: return App.current == &"match", "the match opens")
	await get_tree().create_timer(1.5).timeout


func _run_vandal() -> void:
	Net.join("127.0.0.1", _port)
	await _play()
	var game := get_tree().current_scene as Match
	await _until(func() -> bool: return game.state == Match.State.FIGHT, "the fight begins")
	var deep: Array = []
	for i in 60:
		deep = [deep]
	var rubbish: Array = [null, true, -1, 1 << 62, NAN, INF, "x".repeat(3000), &"x", Vector3(NAN, INF, 0), {}, {1: {2: 3}}, [], deep,
		[NAN, NAN, 1, Vector3.INF], [1.0, 1.0, 1 << 62, Vector3(1e30, -1e30, 1e30)], [1.0, 1.0, 1.0, 1.0], ["", {}, [], null],
		PackedByteArray([255, 0, 1]), Transform3D(), NodePath("/root"), Callable(), Signal(), RID()]
	var aimed: Array[StringName] = [&"_player_input", &"_loaded", &"_welcome", &"_begin_round", &"_sync_loaded", &"_set_state", &"_set_scores", &"_closing", &"_confirm_closing",
		&"_snapshot", &"_events", &"_lossy_events"]
	var lobby: Array[StringName] = [&"_request_ready", &"_request_blueprint", &"_request_team", &"_sync_config", &"_sync_player",
		&"_sync_removed", &"_sync_pings", &"_welcome", &"_goodbye", &"_enter_match", &"_enter_lobby"]
	for thing: Variant in rubbish:
		for method in aimed:
			game.replicator.rpc_id(1, method, thing)
			game.replicator.rpc_id(1, method, game.epoch, thing)
		game.replicator.rpc_id(1, &"_player_input", game.epoch, thing)
		for method in lobby.slice(3):
			Net.rpc_id(1, method, thing)
			Net.rpc_id(1, method, 1, thing)
		Net.rpc_id(1, lobby[rubbish.find(thing) % 3], thing)
		await get_tree().create_timer(0.05).timeout
	for i in 40:
		var bytes := PackedByteArray()
		for n in 1 + i * 5:
			bytes.append(randi() % 256)
		(multiplayer as SceneMultiplayer).send_bytes(bytes, 1)
		# Past the API: what looks like RPCs, paths and spawns with nonsense in them.
		multiplayer.multiplayer_peer.set_target_peer(1)
		multiplayer.multiplayer_peer.put_packet(bytes)
	await get_tree().create_timer(0.5).timeout
	_check(Net.is_active(), "is still tolerated")
	for i in 100:
		game.replicator.rpc_id(1, &"_loaded")
	await _until(func() -> bool: return _ended != "", "is thrown out for flooding")
	_check(_ended == "Too many requests.", _ended)


## These two need more control than the autoload gives, so they use a Net of their own.
func _run_stranger(setup: Callable) -> NetDouble:
	var branch := Node.new()
	add_child(branch)
	get_tree().set_multiplayer(MultiplayerAPI.create_default_interface(), branch.get_path())
	var net := NetDouble.new()
	net.name = "Net"
	net.player = _role
	setup.call(net)
	branch.add_child(net)
	net.join("127.0.0.1", _port)
	await _until(func() -> bool: return not net.log.is_empty(), "gets an answer")
	return net


func _run_old() -> void:
	var net := await _run_stranger(func(net: NetDouble) -> void: net.use_protocol(Net.PROTOCOL + 1))
	_check(net.log[0].contains("older version"), net.log[0])


func _run_cheat() -> void:
	var net := await _run_stranger(func(net: NetDouble) -> void: net.robot = RobotBlueprint.new())
	_check(net.log[0].contains("robot"), net.log[0])
	net.robot = Presets.all()[0]
	net.join("127.0.0.1", _port)
	await _until(func() -> bool: return net.is_active() and not net.is_connecting(), "gets in with a legal robot")
	net.send_raw(&"_request_blueprint", "{\"parts\":[]}".to_utf8_buffer())
	net.send_raw(&"_request_ready", true)
	await _until(func() -> bool: return net.players[net.local_id()].ready, "a later request is answered")
	_check(net.players[net.local_id()].blueprint == Presets.all()[0].to_dict(), "the illegal robot was ignored")
	net.leave()
