class_name OnlineGuest
extends RefCounted
## Finds the way to the host of a room code: learns this PC's public address, exchanges addresses with the
## host, and sends packets at all of the host's addresses until one of the host's packets gets through.
## ENet then connects from the same local port, which both routers now let pass.

## Connect to `address` ([ip, port]) from `local_port`.
signal try_address(address: Array, local_port: int)
signal failed(reason: String)

const ASK_INTERVAL := 1.2
const PUNCH_INTERVAL := 0.2
## Some hosts can be reached although none of their packets arrive here.
const PUNCH_PATIENCE := 4.0
const ATTEMPT_SECONDS := 4.0
const MAX_ADDRESSES := 8

var code: RoomCode

var _local_ips: PackedStringArray
var _probe := StunProbe.new()
var _channel: NoteChannel
var _ticket := Crypto.new().generate_random_bytes(16)
var _local_port := 0
var _host_addresses: Array[Array] = []
var _tried: Array[Array] = []
var _connecting := false
var _found: Array = []
var _asked := false
var _ask_timer := 0.0
var _punch_timer := 0.0
var _waited := 0.0


func _init(room: String, local_ips: PackedStringArray) -> void:
	code = RoomCode.new(room)
	_local_ips = local_ips
	_channel = NoteChannel.new(code, false)
	_channel.received.connect(_on_note)


func start() -> Error:
	var error := _probe.start(0)
	_local_port = _probe.socket.get_local_port()
	return error


func poll(delta: float) -> void:
	_channel.poll(delta)
	_waited += delta
	if not _connecting and not _probe.is_done():
		_probe.poll(delta)
		return
	if not _channel.is_open() and not _asked:
		if _waited > OnlineServices.patience:
			failed.emit("Could not reach the service that finds rooms by code. Check your internet connection and try again.")
		return
	_ask_timer -= delta
	if _ask_timer <= 0.0:
		_ask_timer = ASK_INTERVAL
		if not _asked:
			_asked = true
			_waited = 0.0
		_channel.send({ticket = _ticket.hex_encode(), addresses = _own_addresses()})
	if _host_addresses.is_empty():
		if _waited > OnlineServices.patience:
			failed.emit("No open room has the code %s. Check the code, and that the host still has the room open."
				% RoomCode.pretty(code.text))
	elif _connecting:
		if _waited > ATTEMPT_SECONDS:
			_try_next()
	else:
		_punch(delta)
		if not _found.is_empty() or _waited > PUNCH_PATIENCE:
			_try_next()


func close() -> void:
	_probe.close()
	_channel.close()


func _own_addresses() -> Array[Array]:
	var out: Array[Array] = []
	if _probe.public_ip != "":
		out.append([_probe.public_ip, _probe.public_port])
	for ip in _local_ips.slice(0, 3):
		out.append([ip, _local_port])
	return out


func _on_note(note: Dictionary) -> void:
	if not note.get("ticket") is String or note.ticket != _ticket.hex_encode():
		return
	var addresses := OnlineServices.clean_addresses(note.get("addresses"), MAX_ADDRESSES)
	if _host_addresses.is_empty() and not addresses.is_empty():
		_waited = 0.0
	# A later answer can hold more, once the host's router has opened its port.
	_host_addresses = addresses if not addresses.is_empty() else _host_addresses


func _punch(delta: float) -> void:
	var socket := _probe.socket
	while socket.get_available_packet_count() > 0:
		if socket.get_packet() == OnlineHost.PUNCH_MAGIC.to_ascii_buffer() + _ticket:
			_found = [socket.get_packet_ip(), socket.get_packet_port()]
			return
	_punch_timer -= delta
	if _punch_timer > 0.0:
		return
	_punch_timer = PUNCH_INTERVAL
	for address in _host_addresses:
		if socket.set_dest_address(address[0], address[1]) == OK:
			socket.put_packet(OnlineHost.PUNCH_MAGIC.to_ascii_buffer())


func _try_next() -> void:
	if not _connecting:
		_connecting = true
		_probe.close()
	var next: Array = []
	if not _found.is_empty() and not _tried.has(_found):
		next = _found
	else:
		# A host in the same home would have been found already.
		var likely := _host_addresses.filter(func(address: Array) -> bool: return OnlineServices.is_public(address[0]))
		for address: Array in likely if not likely.is_empty() else _host_addresses:
			if not _tried.has(address):
				next = address
				break
	if next.is_empty():
		failed.emit(("Found the room, but the routers do not let the two PCs connect directly. It helps when the host turns on "
			+ "UPnP in the router, or forwards UDP port %d to their PC. Mobile hotspots often block this.") % Net.PORT)
		return
	_tried.append(next)
	_waited = 0.0
	try_address.emit(next, _local_port)
