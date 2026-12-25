class_name OnlineHost
extends RefCounted
## Makes a hosted game reachable over the internet. Before ENet opens the port it learns the port's public
## address; afterwards it answers guests who know the room code, and sends packets towards each of them so
## that this side's router lets theirs in ("hole punching").

signal changed

enum Status { STARTING, READY, STRICT, NO_SERVICE }

const PUNCH_SECONDS := 4.0
const PUNCH_INTERVAL := 0.2
## Keeps the router from forgetting the port while nobody is connected.
const KEEP_ALIVE := 15.0
const MAX_GUESTS := 16
const MAX_ADDRESSES := 6
const PUNCH_MAGIC := "RGpunch1"

var code: RoomCode
var status := Status.STARTING

var _port: int
var _local_ips: PackedStringArray
var _probe := StunProbe.new()
var _probing := true
var _connection: ENetConnection
var _channel: NoteChannel
var _opener: PortOpener
## guest's ticket (hex) -> {bytes: what to send, addresses: Array, left: seconds}
var _guests: Dictionary[String, Dictionary] = {}
var _punch_timer := 0.0
var _keep_alive := KEEP_ALIVE
var _without_service := 0.0


func _init(port: int, local_ips: PackedStringArray) -> void:
	_port = port
	_local_ips = local_ips


## Fails when the port is taken.
func start() -> Error:
	return _probe.start(_port)


## Before serve(): true once the port is free for ENet.
func is_port_known() -> bool:
	if _probing and _probe.is_done():
		_probing = false
		_probe.close()
	return not _probing


func serve(connection: ENetConnection) -> void:
	_connection = connection
	code = RoomCode.new(RoomCode.generate())
	_channel = NoteChannel.new(code, true)
	_channel.received.connect(_on_note)
	if OnlineServices.use_upnp:
		_opener = PortOpener.new(_port)


func poll(delta: float, in_match: bool) -> void:
	if _probing:
		_probe.poll(delta)
	if _connection == null:
		return
	_channel.allow_reconnect(not in_match)
	_channel.poll(delta)
	_keep_alive -= delta
	if _keep_alive <= 0.0 and not _probe.server.is_empty():
		_keep_alive = KEEP_ALIVE
		# ENet throws the answer away, but the packet has done its work on the way out.
		_connection.socket_send(_probe.server[0], _probe.server[1], StunProbe.request(Crypto.new().generate_random_bytes(12)))
	_punch(delta)
	_without_service = 0.0 if _channel.is_open() else _without_service + delta
	_update_status()


## Returns what is still busy closing the port, or null.
func close() -> PortOpener:
	_probe.close()
	if _channel != null:
		_channel.close()
	if _opener != null:
		_opener.stop()
	_connection = null
	return _opener


## Where guests can try to reach this PC, likeliest first.
func addresses() -> Array[Array]:
	var out: Array[Array] = []
	var opened := _opener.opened() if _opener != null else []
	var public_ip := _probe.public_ip
	if not opened.is_empty():
		# The router's own idea of its address is wrong when the provider has another router behind it.
		if public_ip == "" and OnlineServices.is_public(opened[0]):
			public_ip = opened[0]
		if public_ip != "":
			out.append([public_ip, opened[1]])
	if _probe.public_ip != "":
		out.append([_probe.public_ip, _probe.public_port])
		# Right when the player forwarded the port by hand, and a strict router leaves no other chance.
		out.insert(out.size() - int(_probe.strict), [_probe.public_ip, _port])
	for ip in _local_ips.slice(0, 3):
		out.append([ip, _port])
	var unique: Array[Array] = []
	for address in out:
		if not unique.has(address):
			unique.append(address)
	return unique


func _update_status() -> void:
	var now := status
	if _channel.is_open():
		var opened := _opener != null and not _opener.opened().is_empty()
		now = Status.STRICT if (_probe.strict or _probe.public_ip == "") and not opened else Status.READY
	elif _without_service > OnlineServices.patience:
		now = Status.NO_SERVICE
	if now != status:
		status = now
		changed.emit()


func _on_note(note: Dictionary) -> void:
	var ticket: Variant = note.get("ticket")
	if not ticket is String or ticket.length() != 32 or not ticket.is_valid_hex_number():
		return
	if not _guests.has(ticket) and _guests.size() >= MAX_GUESTS:
		return
	_guests[ticket] = {bytes = PUNCH_MAGIC.to_ascii_buffer() + (ticket as String).hex_decode(), left = PUNCH_SECONDS,
		addresses = OnlineServices.clean_addresses(note.get("addresses"), MAX_ADDRESSES)}
	_channel.send({ticket = ticket, addresses = addresses()})


func _punch(delta: float) -> void:
	_punch_timer -= delta
	if _punch_timer > 0.0:
		return
	_punch_timer = PUNCH_INTERVAL
	for ticket: String in _guests.keys():
		var guest := _guests[ticket]
		for address: Array in guest.addresses:
			_connection.socket_send(address[0], address[1], guest.bytes)
		guest.left -= PUNCH_INTERVAL
		if guest.left <= 0.0:
			_guests.erase(ticket)
