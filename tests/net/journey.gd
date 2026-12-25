extends Node
## A whole evening of play between separate copies of the game on one PC, through the real screens:
##   godot --headless --path . res://tests/net/journey.tscn
## takes about a minute and exits with 0 when everything passed. The copy started by hand only launches
## the others and compares what they saw:
##   host   opens a room, closes it, opens another, plays two matches in two arenas and quits in the third fight
##   alice  types the address and plays over a bad line (relay.gd: 30 ms, jitter, 3 % loss)
##   bob    finds the game in the list, leaves in the middle of a match and comes back
##   carol  is in the builder when the first room closes, and again when a match starts
##   relay  the bad line
## Options after "--": keep=<folder> keeps logs and reports there, stall=<ms> freezes bob while he loads,
## arenas=<first>,<second>, robots=<host>,<alice>,<bob>,<carol> by place in Presets.all(), fight=<seconds>.
## Started one by one, for real networks and rendered copies: role=, port=, out=, address= (a host
## found by its address instead of the list), shots=1.

const Recorder := preload("res://tests/net/recorder.gd")
const Pilot := preload("res://tests/net/pilot.gd")
const Relay := preload("res://tests/net/relay.gd")
const Check := preload("res://tests/net/journey_check.gd")
const ROLES: Array[String] = ["host", "relay", "alice", "bob", "carol"]

var _args: Dictionary[String, String] = {}
var _arenas := PackedStringArray(["foundry", "neon"])
var _robots: Dictionary[String, int] = {host = 1, alice = 2, bob = 4, carol = 7}
var _fight_time := 9.0
var _timeout := 110.0
var _role := ""
var _port := 0
var _out := ""
var _failures := PackedStringArray()
var _facts: Dictionary[String, Variant] = {}
var _recorder: Recorder
var _pilot: Pilot
var _done := false

signal _never


func _ready() -> void:
	if get_parent().name != "Driver":
		# Screens replace the current scene, so the test itself must live outside it.
		var holder := Node.new()
		holder.name = "Driver"
		holder.add_child(load("res://tests/net/journey.gd").new())
		get_tree().root.add_child.call_deferred(holder)
		return
	for arg in OS.get_cmdline_user_args():
		_args[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	_role = _args.get("role", "")
	if _args.has("arenas"):
		_arenas = _args.arenas.split(",")
	if _args.has("robots"):
		for i in _robots.size():
			_robots[_robots.keys()[i]] = int(_args.robots.get_slice(",", i))
	if _args.has("fight"):
		_fight_time = float(_args.fight)
		_timeout += maxf(_fight_time - 9.0, 0.0) * 4.0
	_port = int(_args.get("port", str(20000 + OS.get_process_id() % 20000)))
	_out = _args.get("out", "")
	get_tree().create_timer(_timeout).timeout.connect(_give_up)
	if _role == "":
		await _run_all()
		return
	if _args.has("shots"):
		# Drawing without a graphics card takes seconds a frame, so only the pictures are drawn.
		RenderingServer.render_loop_enabled = false
	Engine.max_fps = 400 if _role == "relay" else 60
	if _role != "relay":
		_recorder = Recorder.new()
		add_child(_recorder)
		_pilot = Pilot.new()
		add_child(_pilot)
		Net.host_port = _port
		var ports: Array[int] = [_port + 1, _port + 2, _port + 3]
		Net._discovery_ports = ports
		Settings._values.player_name = _role.capitalize()
		await _frames(3)
		App.goto(&"menu")
		await _until(func() -> bool: return _screen() != null and _screen().name == "Menu", "the menu opens")
	await call("_run_" + _role)
	_finish()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_finish()


func _give_up() -> void:
	_fail("gave up after %d s" % _timeout)
	_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	if _role == "":
		get_tree().quit(0 if _failures.is_empty() else 1)
		return
	var report := {failures = _failures, facts = _facts}
	if _recorder != null:
		report.merge(_recorder.report())
	var file := FileAccess.open(_out.path_join(_role + ".report.tmp"), FileAccess.WRITE)
	file.store_var(report)
	file.close()
	DirAccess.rename_absolute(_out.path_join(_role + ".report.tmp"), _out.path_join(_role + ".report"))
	# As closing the window does; Net says goodbye by itself.
	get_tree().quit()


# --- Helpers -----------------------------------------------------------------

func _fail(message: String) -> void:
	_failures.append(message)
	print("FAIL %-6s %s" % [_role, message])


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("ok   %-6s %5.1f %s" % [_role, Time.get_ticks_msec() / 1000.0, message])
	else:
		_fail(message)


func _until(condition: Callable, message: String, seconds := 20.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	var aborted := _out.path_join("abort.flag")
	while not condition.call() and Time.get_ticks_msec() < end:
		if Engine.get_process_frames() % 60 == 0 and FileAccess.file_exists(aborted):
			break
		await get_tree().process_frame
	var fine: bool = condition.call()
	if not fine:
		var game := Recorder.game()
		message += " (now in %s, %s, %s)" % [_screen(), game.info if game != null else {}, Net.last_error]
	_expect(fine, message)
	if not fine and _role != "":
		# The steps after this one make no sense, for the others either.
		_flag("abort")
		_finish()
		await _never
	return fine


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _seconds(time: float) -> void:
	await get_tree().create_timer(time).timeout


## The copies tell each other how far they are through files in the shared folder.
func _flag(flag_name: String) -> void:
	FileAccess.open(_out.path_join(flag_name + ".flag"), FileAccess.WRITE).close()


func _flagged(flag_name: String, seconds := 40.0) -> void:
	await _until(func() -> bool: return FileAccess.file_exists(_out.path_join(flag_name + ".flag")), "(%s)" % flag_name, seconds)


func _screen() -> Node:
	var scene := get_tree().current_scene
	return scene if scene != null and scene.is_node_ready() and not scene.is_queued_for_deletion() else null


func _find_button(text: String) -> BaseButton:
	for node in get_tree().root.find_children("*", "Button", true, false):
		var button := node as Button
		if button.is_visible_in_tree() and not button.disabled and (button.name == text or button.text == text):
			return button
	return null


## Clicks with the mouse, so that a covered or unreachable button fails the test.
func _click(text: String, seconds := 20.0) -> void:
	if not await _until(func() -> bool: return _find_button(text) != null, "can press \"%s\"" % text, seconds):
		return
	await _frames(3)
	var button := _find_button(text)
	if button == null:
		_fail("\"%s\" went away" % text)
		return
	var pressed := [false]
	button.pressed.connect(func() -> void: pressed[0] = true, CONNECT_ONE_SHOT)
	var at := button.get_global_transform_with_canvas() * (button.size * 0.5)
	for down: Variant in [null, true, false]:
		var event: InputEventMouse = InputEventMouseMotion.new() if down == null else InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		if down != null:
			(event as InputEventMouseButton).button_index = MOUSE_BUTTON_LEFT
			(event as InputEventMouseButton).pressed = down
		button.get_viewport().push_input(event, true)
	if not pressed[0] and DisplayServer.get_name() == "headless" and button.get_canvas_layer_node() != null:
		# Without a window the mouse does not reach canvas layers.
		button.pressed.emit()
	if not pressed[0]:
		_fail("a click on \"%s\" does nothing" % text)


func _choose(picker: OptionButton, index: int) -> void:
	picker.select(index)
	picker.item_selected.emit(index)


func _room() -> LobbyRoom:
	var lobby := _screen()
	return lobby._room if lobby != null and lobby.name == "Lobby" else null


func _in_room(message := "is in the room", seconds := 20.0) -> void:
	await _until(func() -> bool: return _room() != null and Net.players.has(Net.local_id()), message, seconds)


func _pick_robot(which: int) -> void:
	var wanted := Presets.all()[which].name
	_choose(_room()._robot, _room()._robot_names.find(wanted))
	await _until(func() -> bool: return Net.players[Net.local_id()].blueprint.name == wanted, "drives " + wanted)


func _state(state: Match.State, seconds := 30.0) -> void:
	await _until(func() -> bool: return Recorder.game() != null and Recorder.game().state == state,
		"match state " + Match.State.keys()[state], seconds)


func _leave_through_menu(entry: String) -> void:
	Recorder.game().hud.open_menu()
	await _click(entry)
	await _click("SURE? PRESS AGAIN")


func _shot(shot_name: String) -> void:
	if not _args.has("shots"):
		return
	RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(_out.path_join("%s_%s.jpg" % [_role, shot_name]), 0.9)
	RenderingServer.render_loop_enabled = false


func _notice() -> String:
	var label := get_tree().current_scene.find_child("Message", true, false) as Label if _screen() != null else null
	return label.text if label != null else ""


# --- Host --------------------------------------------------------------------

func _run_host() -> void:
	await _click("HostLanGame")
	await _in_room()
	_flag("room0")
	await _flagged("carol_building")
	await _click("‹  Leave")
	await _until(func() -> bool: return _screen()._confirm.visible, "is asked before throwing guests out")
	_screen()._confirm.get_ok_button().pressed.emit()
	await _until(func() -> bool: return _screen().name == "Menu", "is back in the menu")
	await _flagged("carol_told")

	await _click("HostLanGame")
	await _in_room("hosts again on the same port")
	_flag("room")
	await _pick_robot(_robots.host)
	_choose(_room()._rounds, 0)
	_choose(_room()._arena, _arena_index(_arenas[0]))
	await _click("+  Add bot")
	await _until(func() -> bool: return Net.players.size() == 5, "three friends and a bot are here")
	_expect(_room()._action.disabled, "cannot start yet: " + _room()._status.text)
	await _until(func() -> bool: return Net.start_blocker() == "", "everyone is ready", 30.0)
	await _shot("lobby")
	await _click("START")
	await _state(Match.State.FIGHT)
	_facts.epoch1 = Recorder.game().epoch
	_facts.arena1 = Recorder.game().arena.id
	await _seconds(_fight_time)
	await _shot("fight1")
	_call_time()
	await _state(Match.State.MATCH_END)
	await _seconds(1.5)
	await _click("Rematch")
	await _state(Match.State.FIGHT)
	_facts.epoch2 = Recorder.game().epoch
	_expect(Recorder.game().round_number == 1, "the rematch starts from round one")
	await _until(func() -> bool: return Net.players.size() == 4, "bob has left")
	_expect(Recorder.game().state == Match.State.FIGHT, "the fight goes on")
	await _seconds(1.5)
	await _leave_through_menu("LeaveMatch")

	await _in_room("is back in the lobby with everyone")
	_flag("lobby_again")
	_choose(_room()._arena, _arena_index(_arenas[1]))
	await _until(func() -> bool: return Net.players.size() == 5, "bob is back")
	for i in 3:
		await _click("+  Add bot")
	await _flagged("carol_building_again")
	await _until(func() -> bool: return Net.start_blocker().contains("Carol") and not Net.start_blocker().contains(" and "),
		"only waits for Carol: " + Net.start_blocker())
	# The screen does not allow this, but the message to start and the click on Edit can cross.
	Net.start_match()
	await _state(Match.State.FIGHT)
	_facts.epoch3 = Recorder.game().epoch
	_facts.arena2 = Recorder.game().arena.id
	_expect(Recorder.game().robots.size() == 8, "eight robots fight")
	var connection := Net._enet.host
	connection.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)
	connection.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA)
	var before := Time.get_ticks_msec()
	await _seconds(_fight_time)
	var seconds := (Time.get_ticks_msec() - before) / 1000.0
	_facts.sent_per_client = connection.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA) / seconds / 3.0
	_facts.received_per_client = connection.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA) / seconds / 3.0
	await _shot("fight3")
	_expect(Recorder.game().state == Match.State.FIGHT, "quits in the middle of the fight")


## Ends the round by the clock. Equal health would be a draw and replay the round, so prevent that.
func _call_time() -> void:
	var game := Recorder.game()
	var ids := game.living_ids()
	for attempt in 30:
		if not game._healthiest().is_empty():
			break
		for id: int in ids.slice(1):
			var robot := game.robots[id]
			var part := robot.parts.find_custom(func(state: Robot.PartState) -> bool: return state.alive and state.def.id != &"core")
			robot.apply_damage(part, robot.shield + 20.0, 0, robot.core_position())
	game.time_left = 0.0


func _arena_index(id: StringName) -> int:
	return Arena.list().find_custom(func(entry: Dictionary) -> bool: return entry.id == id)


# --- Guests ------------------------------------------------------------------

func _join_from_list() -> void:
	if _args.has("address"):
		await _join_by_address(_args.address)
		return
	await _click("JoinLanGame")
	await _until(func() -> bool: return Net.hosts.size() == 1 and Net.hosts[0].name == "Host", "the host shows up by itself")
	await _click("Join")


func _join_by_address(address: String) -> void:
	await _click("JoinLanGame")
	await _until(func() -> bool: return _screen().name == "Lobby", "the list opens")
	_screen()._browse._address.text = address
	await _click("Join this address")


func _play_first_match() -> void:
	if _args.has("stall") and _role != "bob":
		await _until(func() -> bool: return Recorder.game() != null and _loading_status() == "Waiting for Bob to load",
			"the loading screen says who is slow")
		await _shot("waiting")
	await _state(Match.State.COUNTDOWN)
	_expect(Recorder.game().waiting_for().is_empty(), "nobody is loading any more")
	await _state(Match.State.FIGHT)
	await _seconds(_fight_time * 0.6)
	await _shot("fight1")
	await _state(Match.State.MATCH_END)
	await _frames(5)
	_expect(_find_button("Rematch") == null, "only the host may start a rematch")
	_expect(_find_button("Leave") != null, "may leave from the results")
	await _shot("results")
	await _state(Match.State.FIGHT)


func _loading_status() -> String:
	return (Recorder.game().hud._root.find_children("*", "HudLoading", true, false)[0] as HudLoading).status()


func _play_last_match() -> void:
	await _state(Match.State.FIGHT, 40.0)
	_expect(Recorder.game().arena.id == StringName(_arenas[1]), "in the other arena")
	await _seconds(_fight_time * 0.7)
	await _shot("fight3")
	await _until(func() -> bool: return _screen() != null and _screen().name == "Menu", "lands in the menu when the host quits", 30.0)
	await _frames(3)
	_facts.reason = _notice()
	_expect(_facts.reason in ["The host closed the game.", "Lost the connection to the host."], "is told why: " + _facts.reason)
	await _shot("notice")
	await _click("Dismiss")
	_expect(not Net.is_active(), "nothing is left of the session")


func _run_alice() -> void:
	await _flagged("room")
	await _join_by_address(_args.get("address", "127.0.0.1:%d" % (_port + 9)))
	await _in_room()
	await _pick_robot(_robots.alice)
	await _click("I'M READY")
	await _play_first_match()
	await _in_room("returns to the lobby with the host", 40.0)
	_expect(not Net.players[Net.local_id()].ready, "must get ready again")
	await _click("I'M READY")
	await _play_last_match()


func _run_bob() -> void:
	await _flagged("room")
	await _join_from_list()
	await _in_room()
	await _pick_robot(_robots.bob)
	if _args.has("stall"):
		GameEvents.match_state_changed.connect(func(_state: int, _info: Dictionary) -> void:
			OS.delay_msec(int(_args.stall)), CONNECT_ONE_SHOT)
	await _click("I'M READY")
	await _play_first_match()
	await _seconds(2.0)
	await _leave_through_menu("LeaveMatch")
	await _until(func() -> bool: return _screen() != null and _screen().name == "Menu", "is in the menu")
	await _frames(3)
	_expect(_notice() == "", "leaving on purpose needs no explanation")
	if not _args.has("address"):
		await _click("JoinLanGame")
		await _until(func() -> bool: return Net.hosts.size() == 1 and Net.hosts[0].in_match, "sees that the match is running")
		_expect(_find_button("Join") == null, "cannot join a running match")
		await _shot("list")
		await _click("Join")
	else:
		await _flagged("lobby_again")
		await _join_from_list()
	await _in_room("is back in the room")
	await _click("I'M READY")
	await _play_last_match()


func _run_carol() -> void:
	await _flagged("room0")
	await _join_from_list()
	await _in_room()
	await _click("Edit")
	await _until(func() -> bool: return _screen() != null and _screen().name == "Builder", "is in the builder")
	_flag("carol_building")
	await _until(func() -> bool: return not Net.is_active(), "the room closes meanwhile")
	await _frames(10)
	_expect(_screen().name == "Builder" and _screen()._back == &"menu", "may finish building")
	_expect(_screen().ui.find_children("*", "Label", true, false).any(func(label: Label) -> bool:
		return label.text.contains("The host closed the game.")), "is told that the room has closed")
	await _shot("builder")
	_flag("carol_told")
	await _click("‹ Back")
	await _until(func() -> bool: return _screen() != null and _screen().name == "Menu", "is in the menu")

	await _flagged("room")
	await _join_from_list()
	await _in_room()
	await _pick_robot(_robots.carol)
	await _click("Edit")
	await _until(func() -> bool: return _screen() != null and _screen().name == "Builder", "is in the builder")
	await _click("‹ Lobby")
	await _in_room("comes back from the builder")
	_expect(not Net.players[Net.local_id()].ready, "was not ready while building")
	await _click("I'M READY")
	await _play_first_match()
	await _in_room("returns to the lobby with the host", 40.0)
	await _click("I'M READY")
	await _click("Edit")
	await _until(func() -> bool: return _screen() != null and _screen().name == "Builder", "is in the builder")
	var builder := _screen()
	builder.model.set_color(0, Color("123456"))
	await _frames(3)
	_expect(builder.model.is_dirty(), "has unsaved work")
	_flag("carol_building_again")
	await _play_last_match()
	await _click("Garage")
	await _until(func() -> bool: return _screen() != null and _screen().name == "Builder", "opens the garage")
	_expect(_screen().model.bp.colors[0] == Color("123456"), "the unsaved work is still there")


# --- The bad line and the launcher -------------------------------------------

func _run_relay() -> void:
	var relay := Relay.new()
	add_child(relay)
	_expect(relay.start(_port + 9, _port) == OK, "listens")
	await _flagged("alice_done", _timeout)
	_facts.passed = relay.passed
	_facts.dropped = relay.dropped


func _run_all() -> void:
	_out = _args.get("keep", OS.get_cache_dir().path_join("robotgame-journey-%d" % OS.get_process_id()))
	_out = ProjectSettings.globalize_path(_out)
	DirAccess.make_dir_recursive_absolute(_out)
	var pids: Dictionary[String, int] = {}
	for role in ROLES:
		var data := _out.path_join(role + "-data")
		DirAccess.make_dir_recursive_absolute(data)
		# user:// must be a folder of its own, not the player's.
		for variable: String in ["XDG_DATA_HOME", "APPDATA"]:
			OS.set_environment(variable, data)
		var arguments := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", _out.path_join(role + ".log"),
			"res://tests/net/journey.tscn", "--", "role=" + role, "port=%d" % _port, "out=" + _out, "-"])
		for option: String in ["stall", "arenas", "robots", "fight"]:
			if _args.has(option):
				arguments.append("%s=%s" % [option, _args[option]])
		pids[role] = OS.create_process(OS.get_executable_path(), arguments)
	for role: String in ["host", "alice", "bob", "carol", "relay"]:
		await _until(func() -> bool: return not OS.is_process_running(pids[role]), "%s has quit" % role, _timeout + 5.0)
		if OS.is_process_running(pids[role]):
			OS.kill(pids[role])
		elif OS.get_process_exit_code(pids[role]) != 0:
			_fail("%s ended with code %d" % [role, OS.get_process_exit_code(pids[role])])
		if role == "alice":
			_flag("alice_done")
	for line in Check.compare(_out):
		if line.begins_with("ok"):
			print(line)
		else:
			_failures.append(line)
			print(line)
	print("%d failed" % _failures.size())
	if not _args.has("keep"):
		_delete(_out)
	_finish()


static func _delete(folder: String) -> void:
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	for inner in DirAccess.get_directories_at(folder):
		_delete(folder.path_join(inner))
	DirAccess.remove_absolute(folder)
