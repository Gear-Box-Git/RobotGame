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


func test_probe() -> void:
	for line: Array in [[0, 0, 0.0], [1, 1, 0.0], [2, 1, 0.03], [6, 2, 0.03]]:
		for preset in Presets.all().size():
			await _start(preset, line[0], line[1], line[2])
			await _run(60, _pressing(1.0))
			await _run(40, _pressing(1.0, 1.0))
			await _run(30, _pressing(1.0, -1.0, true))
			await _run(20, _pressing(0.0))
			await _run(40, _pressing(-1.0, 0.5))
			var calm := _errors()
			var calm_step := _worst_step()
			var t := now
			host.kick(Vector3(3, 4, 0) * host.mass, Vector3(0, 0, 0.3))
			await _run(60, _pressing(0.5))
			await _run(20, _pressing(0.0))
			var all := _errors(t)
			print("%s %-12s 50%% %.3f 95%% %.3f max %.3f step %.3f | kick 50%% %.3f 95%% %.3f max %.3f step %.3f" % [line, Presets.all()[preset].name,
				calm[calm.size() / 2], calm[calm.size() * 95 / 100], calm[-1], calm_step, all[all.size() / 2], all[all.size() * 95 / 100], all[-1], _worst_step()])
			await _close()
	check(true, "")
