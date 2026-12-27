class_name PlayerControl
extends Node
## The local player: mouse capture, camera, driving input and spectating.

## Seconds the camera stays on the player's wreck before it moves to the living.
const WRECK_TIME := 2.0

var game: Match
var camera: OrbitCamera
## What the player is pressing now. The replicator sends it to the host.
var input := RobotInput.new()
## The pointer is free and the robot ignores the keyboard. The match itself goes on.
var paused := false: set = set_paused

var _spectated: Robot
var _wreck_timer := 0.0
## A click that grabbed the mouse, or picked a robot to watch, must not fire as well.
var _fire_blocked := false
var _seen_mouse_mode := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	# After the interpolated robots have their transform for this frame, before the HUD.
	process_priority = 10
	# Before the robots simulate, so that they use what is pressed in this tick.
	process_physics_priority = -50
	camera = OrbitCamera.new()
	camera.name = "Camera"
	add_child(camera)
	camera.current = true
	GameEvents.match_state_changed.connect(_on_state_changed)
	GameEvents.local_robot_changed.connect(_on_local_robot_changed)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_inside_tree() and _in_play():
		paused = true


func set_paused(value: bool) -> void:
	if paused == value:
		return
	paused = value
	_apply_mouse()
	if game != null:
		game.paused_changed.emit(paused)


func target() -> Robot:
	return _spectated if is_instance_valid(_spectated) else null


func is_spectating() -> bool:
	return target() != null and target() != game.local_robot


func _in_play() -> bool:
	return game.state == Match.State.COUNTDOWN or game.state == Match.State.FIGHT \
		or game.state == Match.State.ROUND_END


func _apply_mouse() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _in_play() and not paused else Input.MOUSE_MODE_VISIBLE
	_seen_mouse_mode = Input.mouse_mode


func _unhandled_input(event: InputEvent) -> void:
	if not _in_play():
		return
	if event.is_action_pressed(&"pause"):
		paused = not paused
	elif paused:
		if event is InputEventMouseButton and event.is_pressed() \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_fire_blocked = true
			paused = false
	elif event is InputEventMouseMotion:
		camera.look((event as InputEventMouseMotion).screen_relative)
	elif event is InputEventMouseButton and event.is_pressed():
		match (event as InputEventMouseButton).button_index:
			MOUSE_BUTTON_WHEEL_UP:
				camera.zoom_by(-1.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				camera.zoom_by(1.0)
			_:
				if event.is_action_pressed(&"fire_primary") and _can_switch():
					_fire_blocked = true
					spectate_next()


func _physics_process(_delta: float) -> void:
	_read_controls()


func _process(delta: float) -> void:
	_follow_mouse_mode()
	_update_spectating(delta)
	camera.scoped = _wants_scope()
	camera.update(delta)
	var robot := game.local_robot
	if robot != null and robot.alive:
		input.aim = camera.aim_point(robot)
		robot.input.aim = input.aim


## The HUD may free or grab the pointer itself, for a pause menu say. Go along with it.
func _follow_mouse_mode() -> void:
	if Input.mouse_mode == _seen_mouse_mode:
		return
	_seen_mouse_mode = Input.mouse_mode
	if _in_play():
		var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		if captured:
			_fire_blocked = true
		paused = not captured


func _read_controls() -> void:
	if paused or not _in_play():
		input.release()
	else:
		input.throttle = Input.get_axis(&"back", &"forward")
		input.steer = Input.get_axis(&"left", &"right")
		if not Input.is_action_pressed(&"fire_primary"):
			_fire_blocked = false
		input.primary = Input.is_action_pressed(&"fire_primary") and not _fire_blocked
		input.secondary = Input.is_action_pressed(&"fire_secondary")
		input.boost = Input.is_action_pressed(&"boost")
		input.self_right = Input.is_action_pressed(&"self_right")
	var robot := game.local_robot
	if robot != null and game.state <= Match.State.FIGHT:
		robot.input.from_array(input.to_array())


func _wants_scope() -> bool:
	var robot := game.local_robot
	return not paused and _in_play() and Input.is_action_pressed(&"fire_secondary") \
		and robot != null and robot.alive and WeaponSystem.can_zoom(robot)


# --- Spectating --------------------------------------------------------------

func _can_switch() -> bool:
	return game.local_robot == null or (not game.local_robot.alive and _wreck_timer <= 0.0)


func spectate_next() -> void:
	var ids := game.living_ids()
	if ids.is_empty():
		return
	ids.sort()
	var current := target()
	var index := ids.find(current.robot_id) if current != null else -1
	_watch(game.robots[ids[(index + 1) % ids.size()]])


func _watch(robot: Robot) -> void:
	var same := robot == target()
	_spectated = robot
	if not same:
		camera.attach(robot)


func _update_spectating(delta: float) -> void:
	var own := game.local_robot
	if own != null and own.alive:
		_wreck_timer = WRECK_TIME
		_watch(own)
		return
	_wreck_timer -= delta
	if _wreck_timer > 0.0 and target() != null or game.state != Match.State.FIGHT:
		return
	var watched := target()
	if watched == null or not watched.alive:
		spectate_next()


func _on_local_robot_changed(robot: Node3D) -> void:
	_wreck_timer = WRECK_TIME if robot != null else 0.0
	_spectated = null
	if robot != null:
		_watch(robot as Robot)
	else:
		spectate_next()


func _on_state_changed(state: int, info: Dictionary) -> void:
	camera.drift = 0.0
	if state == Match.State.LOADING:
		camera.drift = 0.12
		camera.zoom = 16.0
		camera.pitch = -0.6
	elif state == Match.State.MATCH_END:
		paused = false
		# A slow lap around the winner behind the results.
		var winner: Robot = game.robots.get(info.get("winner_id", 0))
		if winner != null:
			_spectated = winner
			camera.attach(winner, true)
		camera.drift = 0.25
	_apply_mouse()
