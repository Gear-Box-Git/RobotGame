extends Node
## Plays a match the way a person does: presses the real actions and turns the real camera.

var driving := true


func _init() -> void:
	# Before the match reads the controls.
	process_physics_priority = -200


func _physics_process(_delta: float) -> void:
	var game := get_tree().current_scene as Match
	if game == null or not game.is_node_ready() or not driving or game.state != Match.State.FIGHT \
			or game.local_robot == null or not game.local_robot.alive:
		release()
		return
	var me := game.local_robot
	var here := me.core_position()
	var target := Vector3.INF
	for robot: Robot in game.robots.values():
		if robot != me and robot.alive and here.distance_to(robot.core_position()) < here.distance_to(target):
			target = robot.core_position()
	if not target.is_finite():
		release()
		return
	var camera := game.player.camera
	var offset := target - camera._pivot
	camera.yaw = atan2(-offset.x, -offset.z)
	camera.pitch = clampf(atan2(offset.y, Vector2(offset.x, offset.z).length()), OrbitCamera.PITCH_MIN, OrbitCamera.PITCH_MAX)
	var local := me.global_transform.affine_inverse() * target
	var angle := atan2(local.x, -local.z)
	var away := here.distance_to(target)
	_axis(&"left", &"right", clampf(angle * 1.5, -1.0, 1.0))
	_axis(&"back", &"forward", 1.0 if away > 3.0 and absf(angle) < 1.2 else 0.3)
	Input.action_press(&"fire_primary")
	Input.action_press(&"fire_secondary")
	_hold(&"boost", away > 12.0 and absf(angle) < 0.4)
	_hold(&"self_right", me.global_basis.y.y < 0.3)


func release() -> void:
	for action: StringName in [&"left", &"right", &"back", &"forward", &"fire_primary", &"fire_secondary", &"boost", &"self_right"]:
		_hold(action, false)


func _axis(negative: StringName, positive: StringName, value: float) -> void:
	for side: Array in [[negative, -value], [positive, value]]:
		if side[1] > 0.0:
			Input.action_press(side[0], side[1])
		else:
			_hold(side[0], false)


func _hold(action: StringName, down: bool) -> void:
	if down:
		Input.action_press(action)
	elif Input.is_action_pressed(action):
		Input.action_release(action)
