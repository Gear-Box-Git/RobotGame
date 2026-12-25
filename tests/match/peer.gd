extends Node
## One machine of the network test; run.sh starts a host and a client. Writes what it
## saw to a JSON file, which compare.gd checks.
## Arguments: host|client <port> <output file>
##
## First match: three rounds, then a rematch the host abandons. Second match, only while
## Net is a stub: the client loads late, into a running round.

const FakeRobotScript := preload("res://tests/match/fake_robot.gd")
const EVENTS_PER_KIND := 30

var _hosting := false
var _output := ""
var _raw := false
var _states: Array = []
var _events: Dictionary[String, int] = {}
var _report: Dictionary = {}
var _reason := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_hosting = args[0] == "host"
	_output = args[2]
	# Outlives the screens: App swaps the current scene, so stop being it.
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await tree_entered
	get_tree().current_scene = null
	GameEvents.match_state_changed.connect(func(state: int, info: Dictionary) -> void:
		_states.append([state, info.round, info.winner_id, info.scores]))
	for event: StringName in [&"shot", &"explosion", &"arena_event", &"robot_destroyed", &"parts_destroyed", &"hit"]:
		GameEvents.connect(event, _count.bind(String(event)))
	Net.session_ended.connect(func(reason: String) -> void: _reason = reason)
	get_tree().create_timer(60.0).timeout.connect(_finish.bind("timed out"))
	await _connect(int(args[1]))
	_report.used_net_autoload = not _raw
	if _robot_is_stub():
		Match.robot_factory = FakeRobotScript.make
	if _hosting:
		await _host_first_match()
	else:
		await _client_first_match()
	_report.states = _states.duplicate()
	_report.events = _events.duplicate()
	if _raw:
		await _late_match()
	_finish("")


func _count(...args: Array) -> void:
	var event: String = args[-1]
	_events[event] = _events.get(event, 0) + 1


func _robot_is_stub() -> bool:
	var robot := Robot.create(Presets.all()[0], 1, "Probe", true)
	add_child(robot)
	var stub := robot.get_snapshot().is_empty()
	robot.free()
	return stub


func _finish(problem: String) -> void:
	_report.problem = problem
	var file := FileAccess.open(_output, FileAccess.WRITE)
	file.store_string(var_to_str(_report))
	file.close()
	get_tree().quit()


func _until(condition: Callable) -> void:
	while not condition.call():
		await get_tree().process_frame


func _seconds(time: float) -> void:
	await get_tree().create_timer(time).timeout


func _game() -> Match:
	return get_tree().current_scene as Match


func _in_state(state: Match.State) -> bool:
	return _game() != null and _game().state == state and _game().is_node_ready()


# --- Session -----------------------------------------------------------------

func _connect(port: int) -> void:
	var error: Error = Net.host(port) if _hosting else Net.join("127.0.0.1", port)
	_raw = error == ERR_UNAVAILABLE
	if not _raw:
		if _hosting:
			await _until(func() -> bool: return Net.players.size() == 2)
			_configure()
			Net.set_ready(true)
			await _until(func() -> bool: return Net.start_blocker() == "")
			Net.start_match()
		else:
			await _until(func() -> bool: return Net.players.has(Net.local_id()))
			Net.set_ready(true)
		return
	var peer := ENetMultiplayerPeer.new()
	if _hosting:
		peer.create_server(port)
		multiplayer.multiplayer_peer = peer
		await multiplayer.peer_connected
	else:
		peer.create_client("127.0.0.1", port)
		multiplayer.multiplayer_peer = peer
		await multiplayer.connected_to_server
	var other := multiplayer.get_peers()[0] if _hosting else multiplayer.get_unique_id()
	for id: int in [1, other]:
		Net.players[id] = {name = "Player %d" % (1 if id == 1 else 2), blueprint = Presets.all()[0].to_dict(),
			ready = true, team = 0, bot = false, difficulty = 0, ping = 0}
	_configure()
	App.goto(&"match")


func _configure() -> void:
	Net.set_config("rounds", 2)
	Net.set_config("mode", "ffa")
	Net.add_bot(Presets.all()[0], 1)


func _client_id() -> int:
	for id in Net.players:
		if id > 1:
			return id
	return 0


## What both machines must agree on once things have come to rest.
func _picture() -> Dictionary:
	var game := _game()
	var robots := {}
	for id in game.robots:
		robots[id] = [game.robots[id].global_position, game.robots[id].alive]
	return {state = game.state, round = game.round_number, winner = game.info.winner_id,
		name = game.info.winner_name, scores = game.scores, robots = robots, epoch = game.epoch}


# --- First match -------------------------------------------------------------

func _host_first_match() -> void:
	await _until(func() -> bool: return _game() != null)
	var game := _game()
	game.countdown_time = 1.0
	game.round_end_time = 1.0
	var client := _client_id()
	var winners: Array[int] = [client, -1, client]
	for i in 3:
		await _until(_in_state.bind(Match.State.FIGHT))
		if i == 0:
			_report.start = game.robots[client].global_position
		await _seconds(1.0)
		if i == 0:
			# The client has been holding "forward".
			_report.driven = _report.start.distance_to(game.robots[client].global_position)
			for n in EVENTS_PER_KIND:
				GameEvents.shot.emit(1, 0, &"tracer", Vector3.ZERO, Vector3.ONE)
				GameEvents.explosion.emit(Vector3(0, -50, 0), 1.0, &"small")
				GameEvents.arena_event.emit(&"test", Vector3.ZERO)
		for id: int in [1, client, -1]:
			if id != winners[i]:
				game.kill_robot(id, winners[i])
		await _until(_in_state.bind(Match.State.MATCH_END if i == 2 else Match.State.COUNTDOWN))
	await _seconds(1.5)
	_report.first = _picture()
	await _seconds(1.0)
	game.request_rematch()
	await _until(_in_state.bind(Match.State.FIGHT))
	await _seconds(0.5)
	if not _raw:
		# The host freezes, which the client has to notice and get over.
		OS.delay_msec(2500)
		await _seconds(1.0)
	game.request_leave()
	await _until(func() -> bool: return _game() == null)


func _client_first_match() -> void:
	await _until(_in_state.bind(Match.State.FIGHT))
	Input.action_press(&"forward")
	await _until(_in_state.bind(Match.State.ROUND_END))
	Input.action_release(&"forward")
	await _until(_in_state.bind(Match.State.MATCH_END))
	await _seconds(1.5)
	_report.first = _picture()
	await _until(_in_state.bind(Match.State.FIGHT))
	_report.rematch_round = _game().round_number
	_report.rematch_wins = _game().scores[Net.local_id()].wins
	if _raw:
		await _until(func() -> bool: return _game().closing)
		App.goto(&"lobby")
	else:
		_report.early_notice = _game().notice.is_shown()
		await _until(func() -> bool: return _game() == null or _game().notice.is_shown())
		_report.noticed = _game() != null
		await _until(func() -> bool: return _game() == null or not _game().notice.is_shown())
		_report.recovered = _game() != null
	await _until(func() -> bool: return _game() == null)


# --- Second match ------------------------------------------------------------

func _late_match() -> void:
	Net.config.rounds = 1
	await _seconds(0.5 if _hosting else 2.5)
	App.goto(&"match")
	await _until(func() -> bool: return _game() != null)
	var game := _game()
	if _hosting:
		game.loading_timeout = 0.5
		game.time_left = 0.5
		game.countdown_time = 0.3
		await _until(_in_state.bind(Match.State.FIGHT))
		game.kill_robot(-1, 1)
		await _seconds(4.0)
		game.kill_robot(1, _client_id())
	else:
		await _until(_in_state.bind(Match.State.FIGHT))
		_report.late_saw_dead = not game.robots[-1].alive
	await _until(_in_state.bind(Match.State.MATCH_END))
	await _seconds(1.0)
	_report.second = _picture()
	_report.events = _events.duplicate()
	if _hosting:
		await _seconds(1.5)
