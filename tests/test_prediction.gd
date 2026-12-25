extends TestCase
## A host and a client that predicts its own robot, each in a physics world of its own, joined by a
## line with delay, jitter and loss that is counted in ticks, so that results do not depend on speed.

const ARENA := &"foundry"


class Line:
	extends RefCounted
	var delay := 0
	var jitter := 0
	var loss := 0.0
	var _rng := RandomNumberGenerator.new()
	var _queue: Array[Array] = []
	var _newest := -1

	func _init(ticks: int, wobble: int, lost: float) -> void:
		delay = ticks
		jitter = wobble
		loss = lost
		_rng.seed = 11

	func send(now: int, data: Array) -> void:
		if _rng.randf() >= loss:
			_queue.append([now + delay + _rng.randi_range(0, jitter), now, data])

	## Like ENet's unreliable ordered packets: what was overtaken is dropped.
	func receive(now: int) -> Array[Array]:
		var out: Array[Array] = []
		for entry: Array in _queue.filter(func(e: Array) -> bool: return e[0] <= now):
			_queue.erase(entry)
			if entry[1] > _newest:
				_newest = entry[1]
				out.append(entry[2])
		return out


var host: Robot
var client: Robot
var up: Line
var down: Line
var now := 0
var _peer_lead := 0
var _heard := false
## Host tick -> position and rotation
var truth: Array[Transform3D] = []
## [host tick shown, transform, speed]
var shown: Array[Array] = []


func _world() -> SubViewport:
	var view := SubViewport.new()
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(view)
	view.add_child(Arena.create(ARENA))
	return view


func _start(preset: int, delay: int, jitter: int, loss: float) -> void:
	up = Line.new(delay, jitter, loss)
	down = Line.new(delay, jitter, loss)
	var bp := Presets.all()[preset]
	host = Robot.create(bp, 7, "Host", true)
	client = Robot.create(bp, 7, "Client", false)
	client.predict()
	for robot: Robot in [host, client]:
		_world().add_child(robot)
		robot.place_on_ground(robot.get_parent().get_child(0).spawn_points()[0])
		robot.controls_enabled = true
	now = 0
	truth.clear()
	shown.clear()
	_heard = false
	await _run(40, RobotInput.new())


## Holds `input` on the client for some ticks and carries it all over the line.
func _run(ticks: int, input: RobotInput) -> void:
	for i in ticks:
		await get_tree().physics_frame
		now += 1
		for packet in up.receive(now):
			_heard = true
			_peer_lead = int(packet[0]) - now
			host.input.from_array(packet[1])
		truth.append(host.global_transform)
		if now % 2 == 0:
			down.send(now, [host.get_snapshot(), now / 60.0, now + _peer_lead if _heard else 0])
		if client.prediction.active:
			shown.append([client.prediction.tick - client.prediction.lead - 1.0, client.prediction._history[-1].position if not client.prediction._history.is_empty() else client.global_position, now])
		for packet in down.receive(now):
			client.apply_snapshot(packet[0], packet[1], packet[2])
		client.input.from_array(input.to_array())
		up.send(now, [client.prediction.tick + 1, input.to_array()])


func _pressing(throttle: float, steer := 0.0, boost := false) -> RobotInput:
	var input := RobotInput.new()
	input.throttle = throttle
	input.steer = steer
	input.boost = boost
	return input


## Distances between what the player saw and where the host had the robot at that same tick, sorted.
func _errors(since := 0) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for entry in shown:
		# truth[0] belongs to tick 1.
		var at: float = entry[0]
		if entry[2] >= since and at >= 0.0 and at < truth.size() - 1:
			var before := truth[floori(at)].origin
			out.append(before.lerp(truth[floori(at) + 1].origin, at - floorf(at)).distance_to(entry[1]))
	out.sort()
	return out


func _worst_step() -> float:
	var worst := 0.0
	for i in range(2, shown.size()):
		var a: Vector3 = shown[i - 1][1] - shown[i - 2][1]
		var b: Vector3 = shown[i][1] - shown[i - 1][1]
		worst = maxf(worst, a.distance_to(b))
	return worst


func _close() -> void:
	host.get_parent().queue_free()
	client.get_parent().queue_free()
	await get_tree().process_frame


func test_answers_the_controls_at_once() -> void:
	await _start(0, 3, 0, 0.0)
	var from := client.global_position
	var host_from := host.global_position
	await _run(4, _pressing(1.0))
	check(client.linear_velocity.length() > 0.2, "the client moves within 4 ticks, %.2f m/s" % client.linear_velocity.length())
	check(host.linear_velocity.length() < 0.1, "while the host has not heard of it yet")
	await _run(30, _pressing(1.0))
	check(client.global_position.distance_to(from) > host.global_position.distance_to(host_from) + 0.1, "and stays ahead")
	await _close()


func test_drives_like_the_host_over_a_bad_line() -> void:
	for preset in Presets.all().size():
		await _start(preset, 1, 1, 0.03)
		await _run(60, _pressing(1.0))
		await _run(40, _pressing(1.0, 1.0))
		await _run(30, _pressing(1.0, -1.0, true))
		await _run(20, _pressing(0.0))
		var errors := _errors()
		var usual := errors[errors.size() * 95 / 100]
		check(errors.size() > 100 and usual < 0.15, "%s is within %.2f m" % [Presets.all()[preset].name, usual])
		check(_worst_step() < 0.15, "%s never jerks, %.2f m" % [Presets.all()[preset].name, _worst_step()])
		await _close()


func test_blast_from_the_host_is_taken_over() -> void:
	await _start(0, 1, 1, 0.0)
	host.kick(Vector3(3, 4, 0) * host.mass, Vector3(0, 0, 0.3))
	await _run(12, _pressing(0.0))
	check(client.linear_velocity.length() > 2.0, "thrown as well")
	check(_worst_step() < 0.2, "without a jump, %.2f m" % _worst_step())
	await _run(80, _pressing(0.0))
	check(client.global_position.distance_to(host.global_position) < 0.05, "both land in the same place")
	check(client.global_basis.x.angle_to(host.global_basis.x) < 0.05, "facing the same way")
	await _close()


func test_teleport_is_followed_at_once() -> void:
	await _start(0, 1, 0, 0.0)
	host.global_position += Vector3(8, 1, 0)
	await _run(10, _pressing(0.0))
	check(client.global_position.distance_to(host.global_position) < 0.3, "off by %.2f m" % client.global_position.distance_to(host.global_position))
	await _close()


func test_lets_go_when_the_host_is_silent() -> void:
	await _start(0, 1, 0, 0.0)
	await _run(30, _pressing(1.0))
	down.loss = 1.0
	await _run(150, _pressing(1.0))
	check(client.linear_velocity.length() < 0.5, "coasts to a stop, %.2f m/s" % client.linear_velocity.length())
	down.loss = 0.0
	await _run(60, _pressing(0.0))
	check(client.global_position.distance_to(host.global_position) < 0.3, "finds the host again")
	await _close()


func test_boost_ends_with_the_hosts_energy() -> void:
	var preset := Presets.all().find_custom(func(bp: RobotBlueprint) -> bool:
		return bp.parts.any(func(part: RobotBlueprint.Placement) -> bool: return part.def().kind() == &"thruster"))
	await _start(preset, 1, 0, 0.0)
	host.energy = 3.0
	await _run(10, _pressing(0.0, 0.0, true))
	check(client.global_position.is_finite(), "still there")
	await _run(50, _pressing(0.0, 0.0, true))
	check(not host.boosting and not client.boosting, "out of energy on both, host %s client %s" % [host.boosting, client.boosting])
	await _run(5, _pressing(0.0))
	host.energy = host.energy_max
	await _run(8, _pressing(0.0))
	await _run(10, _pressing(0.0, 0.0, true))
	check(host.boosting and client.boosting, "and works again after letting go")
	await _close()
