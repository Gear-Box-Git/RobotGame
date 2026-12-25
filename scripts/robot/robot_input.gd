class_name RobotInput
extends RefCounted
## One frame of driving input, from the local player, the network or a bot.

var throttle := 0.0
var steer := 0.0 ## positive turns right
var primary := false
var secondary := false
var boost := false
var self_right := false
## World position the weapons should point at.
var aim := Vector3.FORWARD * 10.0


## Lets go of every control but keeps the turrets where they point.
func release() -> void:
	throttle = 0.0
	steer = 0.0
	primary = false
	secondary = false
	boost = false
	self_right = false


func to_array() -> Array:
	return [throttle, steer, int(primary) | int(secondary) << 1 | int(boost) << 2 | int(self_right) << 3, aim]


## Copies network data in. Returns false and changes nothing if it is malformed.
func from_array(data: Array) -> bool:
	if data.size() != 4 or not data[0] is float or not data[1] is float \
			or not data[2] is int or not data[3] is Vector3:
		return false
	if not (is_finite(data[0]) and is_finite(data[1]) and (data[3] as Vector3).is_finite()):
		return false
	throttle = clampf(data[0], -1.0, 1.0)
	steer = clampf(data[1], -1.0, 1.0)
	primary = data[2] & 1
	secondary = data[2] & 2
	boost = data[2] & 4
	self_right = data[2] & 8
	aim = (data[3] as Vector3).limit_length(2000.0)
	return true
