extends TestCase
## Internet play against stand-ins for the public services. tests/net/nat/run.sh does it through real NAT.

const NetDouble := preload("res://tests/net/net_double.gd")
const FakeServices := preload("res://tests/net/fake_services.gd")

var _port := 0
var _services: FakeServices


func _ready() -> void:
	_port = 20000 + (OS.get_process_id() * 11 + Time.get_ticks_msec()) % 9000
	OnlineServices.use_upnp = false
	OnlineServices.patience = 3.0
	_services = FakeServices.new()
	add_child(_services)
	_services.start(_port)
	FakeServices.use("127.0.0.1", _port)


func _make(player: String) -> NetDouble:
	var branch := Node.new()
	add_child(branch)
	get_tree().set_multiplayer(MultiplayerAPI.create_default_interface(), branch.get_path())
	var net := NetDouble.new()
	net.name = "Net"
	net.player = player
	net.use_discovery_ports([_port + 7])
	net.hosted.connect(func() -> void: net.log.append("hosted"))
	net.host_failed.connect(func(reason: String) -> void: net.log.append("host failed: " + reason))
	branch.add_child(net)
	return net


func _wait(condition: Callable, message: String, seconds := 8.0) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	check(condition.call(), "timed out: " + message)


func test_room_codes() -> void:
	var made := RoomCode.generate()
	check_eq(made.length(), RoomCode.LENGTH)
	check_eq(RoomCode.clean(RoomCode.pretty(made).to_lower()), made)
	check_eq(RoomCode.clean("  k7qm 4xbd "), "K7QM4XBD")
	for bad: String in ["", "K7QM", "K7QM-4XBDA", "K7QM-4XB0", "192.168.1.20", "K7QM/4XBD"]:
		check_eq(RoomCode.clean(bad), "", bad)


func test_notes_are_sealed() -> void:
	var code := RoomCode.new("K7QM4XBD")
	var other := RoomCode.new("K7QM4XBE")
	var sealed := code.seal({ticket = "abc"})
	check_eq(RoomCode.new("K7QM4XBD").open(sealed), {ticket = "abc"})
	check_eq(other.open(sealed), null, "another code")
	check(code.topic != other.topic and not code.topic.contains("K7QM"), "topic")
	for i in sealed.size():
		var changed := sealed.duplicate()
		changed[i] ^= 1
		check_eq(code.open(changed), null, "byte %d" % i)
	for rubbish: PackedByteArray in [PackedByteArray(), "hello".to_utf8_buffer(), sealed.slice(0, 48), sealed.slice(16)]:
		check_eq(code.open(rubbish), null, "rubbish")


func test_addresses_from_others_are_checked() -> void:
	check_eq(OnlineServices.clean_addresses([["8.8.8.8", 5.0], ["8.8.8.8", 5], ["127.0.0.1", 5], ["255.255.255.255", 5],
		["224.0.0.1", 5], ["example.org", 5], ["::1", 5], ["8.8.8.8", 0], ["8.8.8.8", 70000], [8, 8], "x", null], 20), [["8.8.8.8", 5]] as Array[Array])
	check_eq(OnlineServices.clean_addresses("x", 5).size(), 0)
	for ip: String in ["10.1.2.3", "172.20.0.1", "192.168.0.1", "100.64.0.1", "169.254.1.1", "127.0.0.1"]:
		check(not OnlineServices.is_public(ip), ip)
	for ip: String in ["8.8.8.8", "172.15.0.1", "100.63.0.1", "192.167.0.1"]:
		check(OnlineServices.is_public(ip), ip)


func test_stun_answers() -> void:
	var ticket := PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12])
	# The example of RFC 5769, section 2.2, without its text and checksum attributes.
	var answer := PackedByteArray([1, 1, 0, 12, 0x21, 0x12, 0xA4, 0x42]) + ticket
	answer += PackedByteArray([0, 0x20, 0, 8, 0, 1, 0xA1, 0x47, 0xE1, 0x12, 0xA6, 0x43])
	check_eq(StunProbe.read_answer(answer, ticket), ["192.0.2.1", 32853])
	check_eq(StunProbe.read_answer(answer, ticket.slice(1) + PackedByteArray([0])), [], "someone else's answer")
	for length in answer.size():
		check_eq(StunProbe.read_answer(answer.slice(0, length), ticket), [], "cut at %d" % length)


func test_host_and_join_by_code() -> void:
	var server := _make("Ann")
	server.host_online(_port + 5)
	check(server.is_opening() and server.room_code() == "", "opening")
	await _wait(func() -> bool: return server.log == PackedStringArray(["hosted"]), "the room opens")
	check(server.is_host() and server.players.size() == 1, "hosts")
	await _wait(func() -> bool: return server.online_status() == OnlineHost.Status.READY, "ready for guests")
	var guests: Array[NetDouble] = [_make("Bob"), _make("Cid")]
	for guest in guests:
		guest.join_code(server.room_code().to_lower())
	for guest in guests:
		await _wait(func() -> bool: return guest.log == PackedStringArray(["joined"]), "%s joins: %s" % [guest.player, guest.log])
	await _wait(func() -> bool: return (server.players.size() == 3
		and guests[0].players == server.players and guests[1].players == server.players), "same roster")
	check(guests[0]._online_guest == null, "the search is over")

	# The packets that keep the router awake must not disturb ENet.
	server._online_host._keep_alive = 0.0
	server.start_match()
	await _wait(func() -> bool: return guests[0].screens == [&"match"], "the match starts")
	var late := _make("Late")
	late.join_code(server.room_code())
	await _wait(func() -> bool: return not late.log.is_empty(), "the late one hears")
	check(late.log[0].contains("match is running"), late.log[0])
	server.leave()
	check_eq(server.room_code(), "")
	await _wait(func() -> bool: return guests[1].log.size() == 2, "the end is noticed")
	check_eq(guests[1].log[1], "ended: The host closed the game.")


func test_failures_are_explained() -> void:
	var server := _make("Ann")
	server.host(_port + 5)
	var second := _make("Bob")
	second.host_online(_port + 5)
	await _wait(func() -> bool: return not second.log.is_empty(), "port taken")
	check(second.log[0].begins_with("host failed: Could not open port"), second.log[0])
	check(not second.is_active() and second.last_error != "", "nothing is left")
	second.log.clear()
	second.join_code("hello")
	await _wait(func() -> bool: return not second.log.is_empty(), "bad code")
	check(second.log[0].contains("not a room code"), second.log[0])
	second.log.clear()
	second.join_code("ABCD-EFGH")
	await _wait(func() -> bool: return not second.log.is_empty(), "no such room", 16.0)
	check(second.log[0].contains("No open room has the code ABCD-EFGH"), second.log[0])
	second.log.clear()
	second.join_code("ABCD-EFGH")
	second.leave()
	check(not second.is_connecting() and second._online_guest == null, "cancelled")
	OnlineServices.brokers = ["ws://127.0.0.1:%d/" % (_port + 6)]
	second.join_code("ABCD-EFGH")
	await _wait(func() -> bool: return not second.log.is_empty(), "no service", 16.0)
	check(second.log[0].contains("internet connection"), second.log[0])
	server.host_online(_port + 5)
	await _wait(func() -> bool: return server.online_status() == OnlineHost.Status.NO_SERVICE, "host learns it too", 18.0)
	check(server.is_host(), "the room stays open for the LAN")
	FakeServices.use("127.0.0.1", _port)


func test_lobby_screens() -> void:
	Net.host_port = _port + 5
	App.args = {mode = "online"}
	var lobby: Control = load("res://scenes/lobby.tscn").instantiate()
	add_child(lobby)
	check(lobby._connecting.visible, "says that it is opening the room")
	await _wait(func() -> bool: return lobby._room != null, "the room shows")
	await _wait(func() -> bool: return Net.online_status() == OnlineHost.Status.READY, "ready")
	var label := lobby.find_child("RoomCode", true, false) as Label
	check(label != null and label.text == Net.room_code() and RoomCode.clean(label.text) != "", "shows the code")
	check(lobby._room._online_text.text.begins_with("Open."), lobby._room._online_text.text)
	lobby.free()
	Net.leave()

	App.args = {mode = "join"}
	lobby = load("res://scenes/lobby.tscn").instantiate()
	add_child(lobby)
	lobby._browse._code.text = "not a code"
	lobby._browse._join_with_code()
	check(lobby._browse._error_panel.visible and not Net.is_connecting(), "a wrong code is explained at once")
	lobby._browse._code.text = "abcd efgh"
	lobby._browse._join_with_code()
	check(lobby._connecting.visible and Net.is_connecting(), "searches")
	lobby._cancel()
	check(not lobby._connecting.visible and not Net.is_connecting(), "cancelled")
	lobby.free()
	Net.host_port = Net.PORT
