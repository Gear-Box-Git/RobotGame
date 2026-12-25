extends TestCase
## Several Net nodes in one process, each in a branch with its own MultiplayerAPI, talking over localhost.

const NetDouble := preload("res://tests/net/net_double.gd")

var _port := 0


func _ready() -> void:
	_port = 30000 + (OS.get_process_id() * 7 + Time.get_ticks_msec()) % 20000


func _make(player: String) -> NetDouble:
	var branch := Node.new()
	add_child(branch)
	get_tree().set_multiplayer(MultiplayerAPI.create_default_interface(), branch.get_path())
	var net := NetDouble.new()
	net.name = "Net"
	net.player = player
	net.use_discovery_ports([_port + 1, _port + 2])
	branch.add_child(net)
	return net


func _wait(condition: Callable, message: String, seconds := 4.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call():
		if Time.get_ticks_msec() > end:
			check(false, "timed out: " + message)
			return false
		await get_tree().process_frame
	return true


func _join(net: NetDouble) -> void:
	net.log.clear()
	net.join("127.0.0.1", _port)
	await _wait(func() -> bool: return not net.log.is_empty(), "%s gets an answer" % net.player)


func _count(net: NetDouble, count: int) -> void:
	await _wait(func() -> bool: return net.players.size() == count, "%s sees %d players" % [net.player, count])


func test_join_sync_and_match_flow() -> void:
	var server := _make("Ann")
	check_eq(server.host(_port), OK)
	var a := _make("Bob")
	var b := _make("bob")
	await _join(a)
	check_eq(a.log, PackedStringArray(["joined"]))
	await _join(b)
	await _count(a, 3)
	check_eq(a.players, server.players, "roster")
	check_eq(b.players, server.players, "roster")
	check_eq(server.players[b.local_id()].name, "bob 2")
	check_eq(server.players[a.local_id()].team, 1, "balanced team")

	server.set_config("mode", "teams")
	server.set_config("rounds", 99)
	server.set_config("arena", "nowhere")
	server.set_config("time", "soon")
	await _wait(func() -> bool: return a.config == server.config and a.config.mode == "teams", "config reaches clients")
	check_eq(server.config, {arena = &"foundry", mode = "teams", rounds = 9, time = 180})
	a.set_config("mode", "ffa")
	check_eq(a.config.mode, "teams", "client cannot change config")

	check(server.start_blocker().contains("ready"), "blocked until ready")
	a.set_ready(true)
	b.set_ready(true)
	b.set_team(1)
	var renamed := Presets.all()[0]
	renamed.colors[0] = Color("112233")
	b.set_blueprint(renamed)
	var bot := server.add_bot(renamed, 2)
	await _wait(func() -> bool: return (a.players == server.players and server.start_blocker() == ""
		and a.players.has(bot) and a.players[b.local_id()].blueprint == renamed.to_dict()), "requests reach everyone")
	check_eq(a.players[b.local_id()].team, 1)

	server.start_match()
	await _wait(func() -> bool: return a.screens == [&"match"] and b.screens == [&"match"], "everyone enters the match")
	var late := _make("Late")
	await _join(late)
	check(late.log[0].contains("match is running"), late.log[0])
	server.return_to_lobby()
	await _wait(func() -> bool: return a.screens.size() == 2 and a.screens[1] == &"lobby", "everyone returns")
	check_eq(a.players, server.players, "roster after match")
	check(not a.players[a.local_id()].ready and a.players[1].ready, "ready is reset")

	server.remove_player(bot)
	server.remove_player(b.local_id())
	await _wait(func() -> bool: return b.log.size() == 2, "kicked player hears")
	check(b.log[1].begins_with("ended: The host removed you"), b.log[1])
	await _count(a, 2)
	server.leave()
	await _wait(func() -> bool: return a.log.size() == 2, "client hears the host leave")
	check_eq(a.log[1], "ended: The host closed the game.")
	check(not a.is_active() and not server.is_active() and a.local_id() == 1, "clean after the session")


func test_refusals() -> void:
	var server := _make("Ann")
	server.host(_port)
	var old := _make("Old")
	old.use_protocol(0)
	await _join(old)
	check(old.log[0].contains("newer version") and old.log[0].contains("same build"), old.log[0])
	check_eq(old.last_error, old.log[0].trim_prefix("failed: "))
	var cheat := _make("Cheat")
	cheat.robot = RobotBlueprint.new()
	await _join(cheat)
	check(cheat.log[0].contains("robot"), cheat.log[0])
	for i in 7:
		check(server.add_bot(Presets.all()[0], 1) < 0, "bot %d" % i)
	check_eq(server.add_bot(Presets.all()[0], 1), 0, "no ninth player")
	var ninth := _make("Ninth")
	await _join(ninth)
	check_eq(ninth.log[0], "failed: The game is full.")
	check_eq(server.players.size(), 8)
	server.remove_player(-3)
	await _join(ninth)
	check_eq(ninth.log[0], "joined")


func test_modified_client_cannot_break_the_roster() -> void:
	var server := _make("Ann")
	server.host(_port)
	var client := _make("Mallory")
	await _join(client)
	var id := client.local_id()
	var before := server.players[id].duplicate(true)
	var over := RobotBlueprint.create_default()
	for y in 6:
		over.parts.append(RobotBlueprint.Placement.new(&"core", Vector3i(0, y, 0)))
	var huge := PackedByteArray()
	huge.resize(200000)
	huge.fill(0x7b)
	for bad: Variant in [null, 5, "x", {}, huge, "{}".to_utf8_buffer(), "[[[".to_utf8_buffer(),
			JSON.stringify(over.to_dict()).to_utf8_buffer()]:
		client.send_raw(&"_request_blueprint", bad)
	client.send_raw(&"_request_team", "red")
	client.send_raw(&"_request_ready", 1)
	client.send_raw(&"_request_team", 0)
	await _wait(func() -> bool: return server.players[id].team == 0, "the legal request arrives")
	before.team = 0
	before.ping = server.players[id].ping
	check_eq(server.players[id], before)
	for i in 100:
		client.send_raw(&"_request_ready", i % 2 == 0)
	await _wait(func() -> bool: return client.log.size() == 2, "flooding is punished")
	check_eq(client.log[1], "ended: Too many requests.")
	check_eq(server.players.size(), 1)


func test_sessions_can_repeat() -> void:
	var server := _make("Ann")
	var client := _make("Bob")
	for i in 3:
		check_eq(server.host(_port), OK, "host again")
		await _join(client)
		check_eq(client.log[0], "joined")
		client.leave()
		await _count(server, 1)
		server.leave()
	# The two swap roles.
	check_eq(client.host(_port), OK)
	await _join(server)
	check_eq(server.log[0], "joined")
	var third := _make("Eve")
	check(third.host(_port) != OK, "port is taken")
	check(third.last_error.contains("port %d" % _port), third.last_error)
	check(not third.is_active(), "no half-open session")
	client.join("999.1.1.1:x")
	await _wait(func() -> bool: return client.log.size() == 2, "bad address")
	check(client.log[1].contains("not a valid address"), client.log[1])
	client.join("127.0.0.1", _port + 4)
	client._join_timer = 0.2
	await _wait(func() -> bool: return client.log.size() == 3, "nobody there")
	check(client.log[2].begins_with("failed: No answer from 127.0.0.1"), client.log[2])
	client.join("127.0.0.1", _port + 4)
	client.leave()
	check(not client.is_connecting(), "cancelled")
	client.start_solo()
	check_eq(client.players.size(), 1)
	check(client.start_blocker() != "", "nobody to fight")
	client.add_bot(Presets.all()[0], 1)
	check_eq(client.start_blocker(), "")
	client.start_match()
	check_eq(client.screens, [&"match"])


func test_discovery() -> void:
	var server := _make("Ann")
	server.host(_port)
	var a := _make("Bob")
	var b := _make("Eve")
	b.use_protocol(99)
	a.start_discovery()
	b.start_discovery()
	var noise := PacketPeerUDP.new()
	noise.set_dest_address("127.0.0.1", _port + 1)
	for bad: String in ["hello", "RobotGameLAN ", "RobotGameLAN {}", "RobotGameLAN {\"key\":\"k\",\"port\":-4}",
			"RobotGameLAN {\"key\":[],\"port\":{}}", "RobotGameLAN {" + "x".repeat(2000)]:
		noise.put_packet(bad.to_utf8_buffer())
	await _wait(func() -> bool: return a.hosts.size() > 0 and b.hosts.size() > 0, "both copies find the host")
	server.start_match()
	await _wait(func() -> bool: return a.hosts[0].in_match, "the entry is updated")
	check_eq(a.hosts, [{name = "Ann", port = _port, players = 1, max_players = 8, in_match = true, compatible = true,
		ip = "127.0.0.1"}] as Array[Dictionary])
	check(not b.hosts[0].compatible, "other version is marked")
	server.leave()
	await _wait(func() -> bool: return a.hosts.is_empty(), "the entry expires", 7.0)
	a.stop_discovery()
	b.stop_discovery()


func test_lobby_screen() -> void:
	App.args = {mode = "solo"}
	var lobby: Control = load("res://scenes/lobby.tscn").instantiate()
	add_child(lobby)
	check(Net.is_solo() and Net.players.size() == 2 and Net.start_blocker() == "", "solo can start at once")
	check_eq(App.args, {}, "the mode is used once")
	for i in 7:
		lobby._room._add_bot()
	check_eq(Net.players.size(), 8)
	Net.set_config("mode", "teams")
	Net.set_player_team(-2, 0)
	Net.remove_player(-1)
	await get_tree().process_frame
	check_eq(lobby._room._cards.filter(func(card: LobbyCard) -> bool: return card._id != 0).size(), 7, "cards")
	lobby.free()

	# As after a match: the session goes on.
	lobby = load("res://scenes/lobby.tscn").instantiate()
	add_child(lobby)
	check(lobby._room != null and Net.players.size() == 7, "the room is still there")
	Net.leave()
	Net.session_ended.emit("The host closed the game.")
	check(lobby._room == null and lobby._browse._error.text == "The host closed the game.", "back to the list with the reason")
	lobby._join("127.0.0.1:%d" % _port, Net.PORT)
	check(Net.is_connecting() and lobby._connecting.visible, "connecting")
	lobby.free()
	check(not Net.is_connecting(), "leaving the screen gives up")
