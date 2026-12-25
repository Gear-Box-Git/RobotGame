extends Node
## Stands in for the internet services in tests: an MQTT broker over WebSocket and two STUN servers.
## tests/net/nat/run.sh runs it as a process of its own.

var notes := 0
## Shown to everyone who asks, instead of the address they come from.
var pretend_ip := ""

var _server := TCPServer.new()
var _stun: Array[PacketPeerUDP] = []
## [WebSocketPeer, topic, unread bytes]
var _clients: Array[Array] = []


func start(port: int, bind_ip := "127.0.0.1") -> void:
	assert(_server.listen(port, bind_ip) == OK)
	for i in 2:
		var socket := PacketPeerUDP.new()
		assert(socket.bind(port + i, bind_ip) == OK)
		_stun.append(socket)


## Points the game at these services.
static func use(ip: String, port: int) -> void:
	OnlineServices.brokers = ["ws://%s:%d/mqtt" % [ip, port]]
	OnlineServices.stun_servers = ["%s:%d" % [ip, port], "%s:%d" % [ip, port + 1]]


func stop() -> void:
	_server.stop()
	_clients.clear()
	for socket in _stun:
		socket.close()
	_stun.clear()


func _process(_delta: float) -> void:
	for socket in _stun:
		while socket.get_available_packet_count() > 0:
			_answer_stun(socket, socket.get_packet())
	while _server.is_connection_available():
		var peer := WebSocketPeer.new()
		peer.supported_protocols = ["mqtt"]
		peer.accept_stream(_server.take_connection())
		_clients.append([peer, "", PackedByteArray()])
	for client: Array in _clients.duplicate():
		var peer: WebSocketPeer = client[0]
		peer.poll()
		while peer.get_ready_state() == WebSocketPeer.STATE_OPEN and peer.get_available_packet_count() > 0:
			client[2] = client[2] + peer.get_packet()
			_read(client)
		if peer.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			_clients.erase(client)


func _answer_stun(socket: PacketPeerUDP, bytes: PackedByteArray) -> void:
	if bytes.size() < 20 or bytes[0] != 0 or bytes[1] != 1:
		return
	var port := socket.get_packet_port() ^ 0x2112
	var ip := (pretend_ip if pretend_ip != "" else socket.get_packet_ip()).split(".")
	var value := PackedByteArray([0, 1, port >> 8, port & 0xFF, ip[0].to_int() ^ 0x21, ip[1].to_int() ^ 0x12,
		ip[2].to_int() ^ 0xA4, ip[3].to_int() ^ 0x42])
	socket.set_dest_address(socket.get_packet_ip(), socket.get_packet_port())
	# An attribute of odd length comes first, as real servers may send.
	socket.put_packet(PackedByteArray([1, 1, 0, 20]) + bytes.slice(4, 20) + PackedByteArray([0x80, 0x22, 0, 3, 82, 71, 33, 0])
		+ PackedByteArray([0, 0x20, 0, 8]) + value)


func _read(client: Array) -> void:
	var data: PackedByteArray = client[2]
	while data.size() >= 2:
		var length := data[1] & 0x7F
		var at := 2
		if data[1] >= 0x80:
			if data.size() < 3:
				break
			length |= data[2] << 7
			at = 3
		if data.size() < at + length:
			break
		var body := data.slice(at, at + length)
		match data[0] >> 4:
			1:
				client[0].send(PackedByteArray([0x20, 2, 0, 0]))
			8:
				client[1] = body.slice(4, 4 + (body[2] << 8 | body[3])).get_string_from_utf8()
				client[0].send(PackedByteArray([0x90, 3, body[0], body[1], 0]))
			3:
				notes += 1
				var topic := body.slice(2, 2 + (body[0] << 8 | body[1])).get_string_from_utf8()
				for other in _clients:
					if other[1] == topic:
						# In two halves: a broker may split packets anywhere.
						other[0].send(data.slice(0, 5))
						other[0].send(data.slice(5, at + length))
			12:
				client[0].send(PackedByteArray([0xD0, 0]))
		data = data.slice(at + length)
	client[2] = data
