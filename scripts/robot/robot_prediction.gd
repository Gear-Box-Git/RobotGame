class_name RobotPrediction
extends RefCounted
## Client only. Lets the robot this player drives answer the controls at once instead of after the
## trip to the host and back: the client simulates its driving itself, and every snapshot says how
## far that was off.
##
## Each input carries the client's tick number, and each snapshot the tick it answers. The host's
## state is compared with what this machine had at that same tick, and only the difference is added
## to the present, so nothing needs to be simulated twice. The host stays the only judge: damage,
## energy, weapons and blasts still come from it.

## About a second and a half.
const HISTORY := 90
## With no news for this long the host has let go of the controls (MatchReplicator.INPUT_TIMEOUT).
const SILENCE := 0.4
## Share of the remaining position error taken away per tick, so that corrections do not show.
const EASE := 0.18
## Beyond this many metres, or radians, easing would look worse than a jump.
const SNAP_DISTANCE := 3.0
const SNAP_ANGLE := 1.2
## Speed errors below this are mostly timing noise and are only taken over in part.
const SPEED_NOISE := 0.6
const SPIN_NOISE := 0.6
## Ticks for which the host must refuse to boost before this machine believes it is out of energy.
const BOOST_DOUBT := 6


class State:
	extends RefCounted
	var position: Vector3
	var rotation: Quaternion
	var velocity: Vector3
	var spin: Vector3
	var boosting: bool


## Number of the current tick. Sent along with the input.
var tick := 0
## False until the host has answered an input; the robot is an ordinary puppet until then.
var active := false
## Ticks by which this machine's count is ahead of the host's, smoothed over the jitter of the line.
var lead := 0.0
## Seconds since the last answer.
var silence := 0.0

var _robot: Robot
## The states of the most recent ticks, the current one last.
var _history: Array[State] = []
var _owed_position := Vector3.ZERO
var _owed_turn := Vector3.ZERO
var _owed_velocity := Vector3.ZERO
var _owed_spin := Vector3.ZERO
var _refused := 0


func _init(robot: Robot) -> void:
	_robot = robot


## One physics tick, before the physics engine moves the body.
func step(delta: float) -> void:
	tick += 1
	silence += delta
	if not active:
		_robot.drive.puppet_tick()
		return
	if silence > SILENCE:
		_robot.input.release()
	_pay()
	_robot.limit_speed()
	var now := State.new()
	now.position = _robot.global_position
	now.rotation = _robot.global_basis.get_rotation_quaternion()
	now.velocity = _robot.linear_velocity
	now.spin = _robot.angular_velocity
	_history.append(now)
	if _history.size() > HISTORY:
		_history.pop_front()
	_robot.drive.simulate(delta)
	now.boosting = _robot.boosting


## The host had `truth` at its tick `host_tick`, after it had used the input of `answered_tick`.
func correct(truth: Robot.Frame, boosting: bool, host_tick: float, answered_tick: int) -> void:
	if answered_tick <= 0 or answered_tick > tick:
		return
	silence = 0.0
	var sample := answered_tick - host_tick
	if not active:
		lead = sample
		_begin(truth)
		return
	var change := sample - lead
	if absf(change) > 8.0:
		lead = sample
	else:
		lead += change * (0.05 if absf(change) < 1.5 else 0.25)
	# In ticks before the current state.
	var ago := tick - (host_tick + lead)
	var index := _history.size() - 1 - ago
	if index < 0.0:
		return
	index = minf(index, _history.size() - 1)
	var a := _history[floori(index)]
	var b := _history[ceili(index)]
	var part := index - floorf(index)
	_check_boost(floori(index), boosting)

	_owed_velocity = _soften(truth.velocity - a.velocity.lerp(b.velocity, part), SPEED_NOISE)
	_owed_spin = _soften(truth.spin - a.spin.lerp(b.spin, part), SPIN_NOISE)
	_owed_position = truth.position - a.position.lerp(b.position, part)
	_owed_turn = _turn_between(a.rotation.slerp(b.rotation, part), truth.rotation)
	# What a wrong speed has added to the error since then.
	var since := maxf(ago, 0.0) / Engine.physics_ticks_per_second
	_owed_position += _owed_velocity * since
	_owed_turn += _owed_spin * since


## Where the host had, or will have, the robot that is shown now: its server time in seconds.
func shown_time() -> float:
	return (tick - lead) / Engine.physics_ticks_per_second


func _begin(truth: Robot.Frame) -> void:
	active = true
	_robot.freeze = false
	# The others are shown in the past and cannot be pushed here, so bumping into them would mostly
	# throw the robot off course. The host's word on a collision arrives soon enough.
	_robot.collision_mask = Layers.WORLD
	_robot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	_robot.global_transform = Transform3D(Basis(truth.rotation), truth.position)
	_robot.linear_velocity = truth.velocity
	_robot.angular_velocity = truth.spin
	_robot.reset_physics_interpolation()


## Moves the robot towards where it should be, and the past along with it, so that the same error
## is not found and corrected again.
func _pay() -> void:
	var jump := _owed_position.length() > SNAP_DISTANCE or _owed_turn.length() > SNAP_ANGLE
	var share := 1.0 if jump else EASE
	var move := _owed_position * share
	var turn := _owed_turn * share
	var moved := move.length() > 0.0005 or turn.length() > 0.0005
	if moved:
		_owed_position -= move
		_owed_turn -= turn
	else:
		move = Vector3.ZERO
		turn = Vector3.ZERO
	var rotate := _rotation_by(turn)
	for state in _history:
		state.position += move
		state.rotation = (rotate * state.rotation).normalized()
		state.velocity += _owed_velocity
		state.spin += _owed_spin
	if moved:
		_robot.global_transform = Transform3D(Basis(rotate) * _robot.global_basis.orthonormalized(),
			_robot.global_position + move)
		if jump:
			_robot.reset_physics_interpolation()
	if _owed_velocity != Vector3.ZERO or _owed_spin != Vector3.ZERO:
		_robot.linear_velocity += _owed_velocity
		_robot.angular_velocity += _owed_spin
		_owed_velocity = Vector3.ZERO
		_owed_spin = Vector3.ZERO


## The host stops the thrusters of an empty robot until the player lets go of the key. Snapshots
## arrive too rarely to see the moment, so its refusal is taken as the sign.
func _check_boost(index: int, boosting: bool) -> void:
	var expected := index >= BOOST_DOUBT
	for i in BOOST_DOUBT:
		expected = expected and _history[index - i].boosting
	if expected and not boosting:
		_refused += 1
		if _refused >= 2:
			_robot.drive.stop_boost()
	else:
		_refused = 0


static func _soften(error: Vector3, noise: float) -> Vector3:
	return error * clampf(error.length() / noise, 0.25, 1.0)


static func _turn_between(from: Quaternion, to: Quaternion) -> Vector3:
	var turn := (to * from.inverse()).normalized()
	if turn.w < 0.0:
		turn = -turn
	var angle := turn.get_angle()
	return turn.get_axis() * angle if angle > 0.0001 else Vector3.ZERO


static func _rotation_by(turn: Vector3) -> Quaternion:
	var angle := turn.length()
	return Quaternion(turn / angle, angle) if angle > 0.00001 else Quaternion.IDENTITY
