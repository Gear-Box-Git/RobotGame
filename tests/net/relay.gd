extends Node
## A bad network on localhost: passes UDP between one client port and the host, late, out of
## order and with holes.

const DELAY_MS := 30.0
const JITTER_MS := 10.0
const LOSS := 0.03

var passed := 0
var dropped := 0

var _front := PacketPeerUDP.new()
var _host_port := 0
## "ip:port" of a client -> the socket that speaks to the host for it
var _links: Dictionary[String, PacketPeerUDP] = {}
var _clients: Dictionary[String, Array] = {}
## [due in ms, socket, bytes, ip, port]
var _queue: Array[Array] = []
var _rng := RandomNumberGenerator.new()


func start(port: int, host_port: int) -> Error:
	_host_port = host_port
	_rng.seed = 7
	return _front.bind(port, "127.0.0.1")


func _process(_delta: float) -> void:
	while _front.get_available_packet_count() > 0:
		var bytes := _front.get_packet()
		var ip := _front.get_packet_ip()
		var port := _front.get_packet_port()
		var key := "%s:%d" % [ip, port]
		if not _links.has(key):
			var link := PacketPeerUDP.new()
			link.bind(0, "127.0.0.1")
			_links[key] = link
			_clients[key] = [ip, port]
		_send_late(_links[key], bytes, "127.0.0.1", _host_port)
	for key in _links:
		while _links[key].get_available_packet_count() > 0:
			_send_late(_front, _links[key].get_packet(), _clients[key][0], _clients[key][1])
	var now := Time.get_ticks_usec() / 1000.0
	var waiting: Array[Array] = []
	for entry in _queue:
		if entry[0] > now:
			waiting.append(entry)
			continue
		var socket: PacketPeerUDP = entry[1]
		socket.set_dest_address(entry[3], entry[4])
		socket.put_packet(entry[2])
	_queue = waiting


func _send_late(socket: PacketPeerUDP, bytes: PackedByteArray, ip: String, port: int) -> void:
	if _rng.randf() < LOSS:
		dropped += 1
		return
	passed += 1
	var due := Time.get_ticks_usec() / 1000.0 + DELAY_MS + _rng.randf_range(-JITTER_MS, JITTER_MS)
	_queue.append([due, socket, bytes, ip, port])
