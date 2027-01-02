extends Node
## Checks internet play against the real public services. Needs an open internet connection:
##   live.tscn -- services          every broker passes a note on and every STUN server answers
##   live.tscn -- host|guest <id>   two machines started with the same id meet by room code

const TIMEOUT := 100.0
## The other machine may start much later, when GitHub has few to spare.
const MEETING_TIMEOUT := 900.0

var _failures := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var limit := TIMEOUT if args[0] == "services" else MEETING_TIMEOUT
	get_tree().create_timer(limit).timeout.connect(func() -> void:
		_check(false, "gave up after %d s" % limit)
		_finish())
	match args[0]:
		"services":
			await _services()
		"host":
			await _host(_meeting(args[1]))
		"guest":
			await _guest(_meeting(args[1]))
	_finish()


func _finish() -> void:
	Net.leave()
	get_tree().quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	print("%s %s" % ["ok  " if condition else "FAIL", message])
	_failures += int(not condition)


func _until(condition: Callable, seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame


func _services() -> void:
	var brokers := OnlineServices.brokers
	var code := RoomCode.new(RoomCode.generate())
	var answered := 0
	for url in brokers:
		OnlineServices.brokers = [url]
		var host := NoteChannel.new(code, true)
		var guest := NoteChannel.new(code, false)
		var heard: Array[Dictionary] = []
		host.received.connect(heard.append)
		get_tree().process_frame.connect(func() -> void:
			host.poll(get_process_delta_time())
			guest.poll(get_process_delta_time()))
		await _until(func() -> bool: return host.is_open() and guest.is_open(), 10.0)
		guest.send({hello = url})
		await _until(func() -> bool: return not heard.is_empty(), 5.0)
		answered += int(not heard.is_empty() and heard[0] == {hello = url})
		print("     %s %s" % [url, "works" if not heard.is_empty() else "DOES NOT WORK"])
		host.close()
		guest.close()
	OnlineServices.brokers = brokers
	_check(answered >= 2, "%d of %d brokers work" % [answered, brokers.size()])
	var servers := OnlineServices.stun_servers
	var seen := {}
	for address in servers:
		OnlineServices.stun_servers = [address]
		var probe := StunProbe.new()
		probe.start(0)
		while not probe.is_done():
			probe.poll(get_process_delta_time())
			await get_tree().process_frame
		if probe.public_ip != "":
			seen[address] = probe.public_ip
		print("     %s %s" % [address, "works" if probe.public_ip != "" else "DOES NOT WORK"])
		probe.close()
	OnlineServices.stun_servers = servers
	_check(seen.size() >= 2, "%d of %d STUN servers work" % [seen.size(), servers.size()])
	_check(seen.values().all(func(ip: String) -> bool: return OnlineServices.is_public(ip) and ip == seen.values()[0]), "they agree")


## A second room, through which the host tells the guest the code of the real one.
func _meeting(id: String) -> RoomCode:
	var code := ""
	for i in RoomCode.LENGTH:
		code += RoomCode.ALPHABET[("%s %d" % [id, i]).sha256_buffer()[0] % RoomCode.ALPHABET.length()]
	return RoomCode.new(code)


func _host(meeting: RoomCode) -> void:
	Net.host_online()
	await Net.hosted
	await _until(func() -> bool: return Net.online_status() != OnlineHost.Status.STARTING, 20.0)
	_check(Net.online_status() != OnlineHost.Status.NO_SERVICE, "the room is " + OnlineHost.Status.keys()[Net.online_status()])
	var channel := NoteChannel.new(meeting, true)
	var over := [false]
	channel.received.connect(func(_note: Dictionary) -> void: over[0] = true)
	var next := 0
	while not over[0]:
		channel.poll(get_process_delta_time())
		if Time.get_ticks_msec() > next:
			next = Time.get_ticks_msec() + 1000
			channel.send({code = Net.room_code()})
		await get_tree().process_frame
	channel.close()


func _guest(meeting: RoomCode) -> void:
	var channel := NoteChannel.new(meeting, false)
	var room: Array[String] = []
	channel.received.connect(func(note: Dictionary) -> void: room.append(note.code))
	while room.is_empty():
		channel.poll(get_process_delta_time())
		await get_tree().process_frame
	var result: Array[String] = []
	Net.joined.connect(func() -> void: result.append("joined"))
	Net.join_failed.connect(result.append)
	var began := Time.get_ticks_msec()
	Net.join_code(room[0])
	while result.is_empty():
		channel.poll(get_process_delta_time())
		await get_tree().process_frame
	var seconds := (Time.get_ticks_msec() - began) / 1000.0
	if result[0] == "joined":
		await _until(func() -> bool: return Net.players.size() == 2 and Net.players[Net.local_id()].ping > 0, 5.0)
		_check(Net.players.size() == 2, "joined after %.1f s, ping %d ms" % [seconds, Net.players[Net.local_id()].ping])
	else:
		# Two strict routers cannot be joined, but the machines must at least have found each other.
		_check(result[0].contains("Found the room"), "after %.1f s: %s" % [seconds, result[0]])
	channel.send({over = true})
	await _until(func() -> bool:
		channel.poll(get_process_delta_time())
		return false, 1.0)
	channel.close()
