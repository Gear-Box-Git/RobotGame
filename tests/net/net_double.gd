extends "res://scripts/net/net.gd"
## A Net that can live beside others in one process: own identity, no screen changes.

var player := "Tester"
var robot: RobotBlueprint = Presets.all()[0]
var screens: Array[StringName] = []
var log: PackedStringArray = []


func _init() -> void:
	joined.connect(func() -> void: log.append("joined"))
	join_failed.connect(func(reason: String) -> void: log.append("failed: " + reason))
	session_ended.connect(func(reason: String) -> void: log.append("ended: " + reason))


func _change_screen(screen: StringName) -> void:
	screens.append(screen)


func _local_name() -> String:
	return player


func _local_blueprint() -> RobotBlueprint:
	return robot


func use_protocol(version: int) -> void:
	_protocol = version


func use_discovery_ports(ports: Array[int]) -> void:
	_discovery_ports = ports


## Sends a request as a modified client would, skipping every local check.
func send_raw(method: StringName, argument: Variant) -> void:
	rpc_id(1, method, argument)
