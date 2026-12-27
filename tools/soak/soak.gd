extends Node
## Plays whole matches between bots in every arena and reports what looks broken: robots outside
## the arena, stuck, spinning or shaking, wrong energy or shield values, loose parts, idle hazards.
##
##   godot --headless --fixed-fps 60 --path . res://tools/soak/soak.tscn -- [--name=value ...]
##
##   arena    arena id or "all" (all)      robots   how many (8)
##   mode     ffa or teams (ffa)           rounds   to win (1)
##   time     seconds per round (90)       seed     (1)

const DEFAULTS := {arena = "all", robots = 8, mode = "ffa", rounds = 1, time = 90, seed = 1}


class Watch:
	extends RefCounted
	var anchor := Vector3.ZERO
	var still := 0.0
	var outside := 0.0
	var tipped := 0.0
	var shake := 0.0
	var spinning := 0
	var spin_before := Vector3.ZERO
	var reported := {}


var _options: Dictionary = DEFAULTS.duplicate()
var _watch: Dictionary[int, Watch] = {}
var _arena_damage: Dictionary[int, float] = {}
var _events: Dictionary[StringName, int] = {}
var _falls := 0
var _problems := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=", true, 1)
		if pair.size() != 2 or not DEFAULTS.has(pair[0]):
			printerr("Unknown option ", arg)
			get_tree().quit(2)
			return
		_options[pair[0]] = type_convert(pair[1], typeof(DEFAULTS[pair[0]]))
	seed(_options.seed)
	reparent.call_deferred(get_tree().root)
	await _frames(2)
	get_tree().current_scene = null
	GameEvents.hit.connect(_on_hit)
	GameEvents.arena_event.connect(func(event: StringName, _pos: Vector3) -> void: _events[event] = _events.get(event, 0) + 1)
	for entry in Arena.list():
		if _options.arena == "all" or _options.arena == String(entry.id):
			await _play(entry.id)
	print("%d problems" % _problems)
	get_tree().quit(0 if _problems == 0 else 1)


func _on_hit(id: int, _part: int, amount: float, _pos: Vector3, source_id: int) -> void:
	if source_id == 0:
		_arena_damage[id] = _arena_damage.get(id, 0.0) + amount


func _play(arena_id: StringName) -> void:
	_arena_damage.clear()
	_events.clear()
	_falls = 0
	var presets := Presets.all()
	Settings.put("robot", presets[_options.seed % presets.size()].name)
	Net.start_solo()
	for pair: Array in [["arena", arena_id], ["mode", _options.mode], ["rounds", _options.rounds], ["time", _options.time]]:
		Net.set_config(pair[0], pair[1])
	for i in int(_options.robots) - 1:
		Net.add_bot(presets[(i + _options.seed + 1) % presets.size()], 2)
	Net.start_match()
	await _frames(3)
	var game := get_tree().current_scene as Match
	var slow := 0
	var total := 0
	var ticks := 0
	var fight := 0.0
	while game.state != Match.State.MATCH_END:
		var start := Time.get_ticks_usec()
		await get_tree().physics_frame
		if not is_instance_valid(game):
			return
		var took := Time.get_ticks_usec() - start
		if game.state != Match.State.FIGHT:
			_watch.clear()
			continue
		fight += 1.0 / 60.0
		ticks += 1
		total += took
		slow = maxi(slow, took)
		var everyone: Array[Robot] = []
		everyone.assign(game.robots.values())
		var mine := game.local_robot
		if mine != null and mine.alive:
			if not mine.has_node(^"Brain"):
				var brain := BotBrain.new()
				brain.name = "Brain"
				brain.difficulty = BotBrain.Difficulty.HARD
				brain.robot = mine
				mine.add_child(brain)
		for robot in everyone:
			if robot.alive:
				_check(robot, everyone, game, 1.0 / 60.0)
			elif robot.core_position().y < game.arena.kill_height:
				_falls += int(not _watch.get_or_add(robot.robot_id, Watch.new()).reported.has("fell"))
				_watch[robot.robot_id].reported["fell"] = true
	var hurt := 0.0
	for id in _arena_damage:
		hurt += _arena_damage[id]
	print("%s, %d robots, %s: %.0f s of fighting, %.1f ms a tick, worst %.1f, arena damage %.0f, falls %d, events %s" % [
		arena_id, _options.robots, _options.mode, fight, total / 1000.0 / maxi(ticks, 1), slow / 1000.0, hurt, _falls, _events])
	game.closing = true
	Net.leave()
	game.queue_free()
	get_tree().current_scene = null
	await _frames(5)


func _check(robot: Robot, everyone: Array[Robot], game: Match, delta: float) -> void:
	var watch: Watch = _watch.get_or_add(robot.robot_id, Watch.new())
	var here := robot.core_position()
	if not here.is_finite():
		_report(game, robot, watch, "not finite")
		return
	var space := game.arena.bounds()
	var past := maxf(maxf(space.position.x - here.x, here.x - space.end.x), maxf(space.position.z - here.z, here.z - space.end.z))
	watch.outside = watch.outside + delta if past > (3.0 if game.arena.id in [&"quarry", &"caldera", &"highlands"] else 0.3) or here.y > space.end.y + 3.0 else 0.0
	if watch.outside > 0.5 and game.arena.id != &"skydeck":
		_report(game, robot, watch, "outside")
	if robot.energy < -0.001 or robot.energy > robot.energy_max + 0.001 or robot.shield < -0.001 or robot.shield > robot.shield_max + 0.001:
		_report(game, robot, watch, "energy %.1f/%.1f shield %.1f/%.1f" % [robot.energy, robot.energy_max, robot.shield, robot.shield_max])
	watch.spinning = watch.spinning + 1 if robot.angular_velocity.length() > 14.0 else 0
	if watch.spinning > 2:
		_report(game, robot, watch, "spins at %.0f" % robot.angular_velocity.length())
	if robot.linear_velocity.y > 14.0:
		_report(game, robot, watch, "rises at %.0f m/s" % robot.linear_velocity.y)
	if robot.linear_velocity.length() > 32.0:
		_report(game, robot, watch, "flies at %.0f m/s" % robot.linear_velocity.length())
	watch.tipped = watch.tipped + delta if robot.global_basis.y.y < 0.3 else 0.0
	if watch.tipped > 7.0:
		_report(game, robot, watch, "tipped for 7 s")
	# Rotation that keeps changing direction from tick to tick.
	var change := (robot.angular_velocity - watch.spin_before).length()
	var flips := robot.angular_velocity.dot(watch.spin_before) < 0.0 and change > 1.5
	watch.spin_before = robot.angular_velocity
	watch.shake = maxf(watch.shake + (0.1 if flips else -0.01), 0.0)
	if watch.shake > 1.5:
		_report(game, robot, watch, "shakes")
	var touching := false
	for other in everyone:
		touching = touching or (other != robot and other.alive and other.core_position().distance_to(here) < robot.reach + other.reach + 0.5)
	if here.distance_to(watch.anchor) > 1.5 or touching or absf(robot.input.throttle) < 0.4 or robot.drive.units.is_empty():
		watch.anchor = here
		watch.still = 0.0
	watch.still += delta
	if watch.still > 5.0:
		_report(game, robot, watch, "stuck, grounded feet %d/%d tilt %.2f" % [robot.drive.grounded_feet, robot.drive._foot_count, robot.global_basis.y.y])
	for i in robot.parts.size():
		if robot.parts[i].alive and robot.parts[i].hp <= 0.0:
			_report(game, robot, watch, "living part without health")
	if Engine.get_physics_frames() % 60 == 0:
		var living := PackedByteArray()
		for part in robot.parts:
			living.append(int(part.alive))
		if robot.blueprint.connected_to_core(living).size() != living.count(1):
			_report(game, robot, watch, "loose parts")


func _report(game: Match, robot: Robot, watch: Watch, what: String) -> void:
	var key := what.left(5)
	if watch.reported.has(key):
		return
	watch.reported[key] = true
	_problems += 1
	print("  %s %5.1f s %s: %s at %.1v" % [game.arena.id, float(_options.time) - game.time_left, robot.display_name, what, robot.core_position()])


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
