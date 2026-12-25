class_name StunProbe
extends RefCounted
## Asks STUN servers (RFC 8489) which address and port the router gives one local UDP port. The socket has
## to be closed before ENet can take the port over; the router remembers the port for a while.

const TIMEOUT := 3.0
## How long to wait for a second opinion.
const PATIENCE := 1.0
const RESEND := 0.4
const COOKIE := 0x2112A442

var socket := PacketPeerUDP.new()
var public_ip := ""
var public_port := 0
## True when the router shows different destinations different ports, so that friends cannot be told one.
var strict := false
## [ip, port] of a server that answered.
var server: Array = []

## [resolver id, port, ip once known, answered]
var _servers: Array[Array] = []
var _ticket := Crypto.new().generate_random_bytes(12)
var _answers := 0
var _age := 0.0
var _first_answer := INF
var _resend := 0.0


## Port 0 takes any free one.
func start(port: int) -> Error:
	var error := socket.bind(port, "0.0.0.0")
	if error != OK:
		return error
	for address in OnlineServices.stun_servers:
		var parts := OnlineServices.split_address(address)
		_servers.append([IP.resolve_hostname_queue_item(parts[0], IP.TYPE_IPV4), parts[1], "", false])
	return OK


func is_done() -> bool:
	return _answers >= 2 or _age > TIMEOUT or _age > _first_answer + PATIENCE


func poll(delta: float) -> void:
	_age += delta
	_resend -= delta
	for entry in _servers:
		if entry[0] != IP.RESOLVER_INVALID_ID and IP.get_resolve_item_status(entry[0]) != IP.RESOLVER_STATUS_WAITING:
			entry[2] = IP.get_resolve_item_address(entry[0])
			IP.erase_resolve_item(entry[0])
			entry[0] = IP.RESOLVER_INVALID_ID
			if entry[2] != "":
				_ask(entry)
	if _resend <= 0.0:
		_resend = RESEND
		for entry in _servers:
			if entry[2] != "" and not entry[3]:
				_ask(entry)
	while socket.get_available_packet_count() > 0:
		var bytes := socket.get_packet()
		_on_answer(bytes, socket.get_packet_ip(), socket.get_packet_port())


func close() -> void:
	socket.close()
	for entry in _servers:
		if entry[0] != IP.RESOLVER_INVALID_ID:
			IP.erase_resolve_item(entry[0])
	_servers.clear()


static func request(ticket: PackedByteArray) -> PackedByteArray:
	return PackedByteArray([0, 1, 0, 0, 0x21, 0x12, 0xA4, 0x42]) + ticket


## [ip, port], or an empty array when these bytes are not the answer to `ticket`.
static func read_answer(bytes: PackedByteArray, ticket: PackedByteArray) -> Array:
	if bytes.size() < 20 or bytes[0] != 1 or bytes[1] != 1 or bytes.slice(8, 20) != ticket:
		return []
	var at := 20
	while at + 4 <= bytes.size():
		var kind := bytes[at] << 8 | bytes[at + 1]
		var length := bytes[at + 2] << 8 | bytes[at + 3]
		var value := bytes.slice(at + 4, at + 4 + length)
		# XOR-MAPPED-ADDRESS, IPv4
		if kind == 0x0020 and value.size() == 8 and value[1] == 1:
			var port := (value[2] << 8 | value[3]) ^ (COOKIE >> 16)
			return ["%d.%d.%d.%d" % [value[4] ^ 0x21, value[5] ^ 0x12, value[6] ^ 0xA4, value[7] ^ 0x42], port]
		at += 4 + ((length + 3) & ~3)
	return []


func _ask(entry: Array) -> void:
	if socket.set_dest_address(entry[2], entry[1]) == OK:
		socket.put_packet(request(_ticket))


func _on_answer(bytes: PackedByteArray, ip: String, port: int) -> void:
	for entry in _servers:
		if entry[2] != ip or entry[1] != port or entry[3]:
			continue
		var seen := read_answer(bytes, _ticket)
		if seen.is_empty():
			return
		entry[3] = true
		_answers += 1
		if _answers == 1:
			public_ip = seen[0]
			public_port = seen[1]
			server = [ip, port]
			_first_answer = _age
		elif seen[1] != public_port:
			strict = true
		return
