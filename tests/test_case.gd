class_name TestCase
extends Node
## Base for tests. Functions starting with test_ run in order and may await.

var failures := PackedStringArray()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func check_eq(actual: Variant, expected: Variant, message := "") -> void:
	check(actual == expected, "%s expected %s, got %s" % [message, expected, actual])


func physics_frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
