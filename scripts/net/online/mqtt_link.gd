class_name MqttLink
extends RefCounted
## One connection to an MQTT 3.1.1 broker over WebSocket: listens to one topic and publishes without
## acknowledgement. Reconnects by itself.

signal received(payload: PackedByteArray)

const MAX_PACKET := 16384
const CONNECT_TIMEOUT := 10.0
const PING_INTERVAL := 25.0
const SILENCE_LIMIT := 60.0
const LONGEST_RETRY := 60.0

## Set to false to stay away once the connection is lost.
var may_reconnect := true

var _url: String
var _topic: String
var _socket: WebSocketPeer
var _greeted := false
var _listening := false
var _buffer := PackedByteArray()
var _age := 0.0
var _ping_timer := 0.0
var _silence := 0.0
var _retry_timer := 0.0
var _retry_delay := 2.0


func _init(url: String, topic: String) -> void:
	_url = url
	_topic = topic


## True once messages can be received and sent.
func is_open() -> bool:
	return _listening


func poll(delta: float) -> void:
	if _socket == null:
		_retry_timer -= delta
		if _retry_timer <= 0.0 and may_reconnect:
			_open()
		return
	_socket.poll()
	_age += delta
	_silence += delta
	match _socket.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not _greeted:
				_greeted = true
				_greet()
			while _socket != null and _socket.get_available_packet_count() > 0:
				_silence = 0.0
				_buffer.append_array(_socket.get_packet())
				_read_packets()
			if _socket == null:
				return
			_ping_timer += delta
			if _ping_timer > PING_INTERVAL:
				_ping_timer = 0.0
				_send(0xC0, PackedByteArray())
		WebSocketPeer.STATE_CLOSED:
			_drop()
			return
	if (not _listening and _age > CONNECT_TIMEOUT) or _silence > SILENCE_LIMIT:
		_drop()


func publish(topic: String, payload: PackedByteArray) -> void:
	if _listening:
		_send(0x30, _text(topic) + payload)


func close() -> void:
	if _socket != null:
		if _greeted:
			_send(0xE0, PackedByteArray())
		_socket.close()
		_socket = null
	_listening = false
	may_reconnect = false


func _open() -> void:
	_socket = WebSocketPeer.new()
	_socket.supported_protocols = ["mqtt"]
	_greeted = false
	_listening = false
	_buffer.clear()
	_age = 0.0
	_silence = 0.0
	_ping_timer = 0.0
	if _socket.connect_to_url(_url) != OK:
		_drop()


func _drop() -> void:
	_socket = null
	_listening = false
	_retry_timer = _retry_delay
	_retry_delay = minf(_retry_delay * 2.0, LONGEST_RETRY)


func _greet() -> void:
	var client_id := "rg" + Crypto.new().generate_random_bytes(10).hex_encode()
	# Protocol level 4, clean session, 60 s keep-alive.
	_send(0x10, _text("MQTT") + PackedByteArray([4, 2, 0, 60]) + _text(client_id))


func _read_packets() -> void:
	while _buffer.size() >= 2:
		var length := 0
		var at := 1
		while true:
			if at >= _buffer.size():
				return
			length |= (_buffer[at] & 0x7F) << (7 * (at - 1))
			at += 1
			if _buffer[at - 1] < 0x80:
				break
			if at > 4:
				_drop()
				return
		if length > MAX_PACKET:
			_drop()
			return
		if _buffer.size() < at + length:
			return
		var kind := _buffer[0]
		var body := _buffer.slice(at, at + length)
		_buffer = _buffer.slice(at + length)
		_handle(kind, body)
		if _socket == null:
			return


func _handle(kind: int, body: PackedByteArray) -> void:
	match kind >> 4:
		2:  # CONNACK
			if body.size() == 2 and body[1] == 0:
				_send(0x82, PackedByteArray([0, 1]) + _text(_topic) + PackedByteArray([0]))
			else:
				_drop()
		9:  # SUBACK
			if body.size() == 3 and body[2] < 0x80:
				_listening = true
				_retry_delay = 2.0
			else:
				_drop()
		3:  # PUBLISH, always without a packet id because the subscription asks for QoS 0
			if body.size() >= 2:
				var topic_length := body[0] << 8 | body[1]
				if body.slice(2, 2 + topic_length).get_string_from_utf8() == _topic:
					received.emit(body.slice(2 + topic_length))


func _send(kind: int, body: PackedByteArray) -> void:
	var packet := PackedByteArray([kind])
	var length := body.size()
	while true:
		var byte := length & 0x7F
		length >>= 7
		packet.append(byte | 0x80 if length > 0 else byte)
		if length == 0:
			break
	_socket.send(packet + body)


static func _text(value: String) -> PackedByteArray:
	var bytes := value.to_utf8_buffer()
	return PackedByteArray([bytes.size() >> 8, bytes.size() & 0xFF]) + bytes
