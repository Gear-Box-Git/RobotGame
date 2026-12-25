class_name NoteChannel
extends RefCounted
## Passes sealed notes between the host and the guests of a room through every broker at once.
## A note can therefore arrive several times.

signal received(note: Dictionary)

var _code: RoomCode
var _send_topic: String
var _links: Array[MqttLink] = []


func _init(code: RoomCode, hosting: bool) -> void:
	_code = code
	_send_topic = code.topic + ("/guest" if hosting else "/host")
	for url in OnlineServices.brokers:
		var link := MqttLink.new(url, code.topic + ("/host" if hosting else "/guest"))
		link.received.connect(_on_received)
		_links.append(link)


func is_open() -> bool:
	return _links.any(func(link: MqttLink) -> bool: return link.is_open())


func poll(delta: float) -> void:
	for link in _links:
		link.poll(delta)


## Connecting costs a little time, which a running match can do without.
func allow_reconnect(allowed: bool) -> void:
	for link in _links:
		link.may_reconnect = allowed


func send(note: Dictionary) -> void:
	var bytes := _code.seal(note)
	for link in _links:
		link.publish(_send_topic, bytes)


func close() -> void:
	for link in _links:
		link.close()


func _on_received(payload: PackedByteArray) -> void:
	var note: Variant = _code.open(payload)
	if note != null:
		received.emit(note)
