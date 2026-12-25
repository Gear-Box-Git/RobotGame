extends Node
## Writes down what one machine sees of a match, for journey_check.gd to compare.
## The host keeps its state of every tick, clients a sample a few times a second.

const EVENTS: Array[StringName] = [&"projectile_spawned", &"projectile_ended", &"weapon_action",
	&"parts_destroyed", &"robot_destroyed", &"explosion", &"arena_event"]
const LOSSY: Array[StringName] = [&"shot", &"hit"]
const SAMPLE_FRAMES := 6
## A puppet that moves this much further in a frame than its speed explains has jumped.
const JUMP := 0.3


class Errors:
	extends Logger
	var lines: PackedStringArray = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_notify: bool, _type: int, _traces: Array[ScriptBacktrace]) -> void:
		var text := "%s (%s, %s:%d)" % [rationale if rationale != "" else code, function, file, line]
		if not lines.has(text):
			lines.append(text)


var errors := Errors.new()
## epoch -> [[name, args], ...]
var events: Dictionary[int, Array] = {}
## epoch -> name -> count
var lossy: Dictionary[int, Dictionary] = {}
## [[epoch, state, info], ...]
var states: Array = []
## epoch -> final scores as last announced
var scores: Dictionary[int, Dictionary] = {}
## Host: epoch -> [[server time, clock, robots, hazards], ...]. Clients: see _sample().
var ticks: Dictionary[int, Array] = {}
var samples: Dictionary[int, Array] = {}
var blueprints: Dictionary[int, Dictionary] = {}
## Clients: frames looked at, jumps, worst jump in metres, frames without fresh snapshots
var frames := 0
var jumps: Array = []
## The same for the player's own, predicted robot.
var own_jumps: Array = []
var starved := 0

var _last: Dictionary[int, Array] = {}
var _tick := 0


func _init() -> void:
	OS.add_logger(errors)
	# After the replicator, so that events of a tick and its state are written together.
	process_physics_priority = 2000
	process_priority = 2000


func _ready() -> void:
	for event in EVENTS:
		GameEvents.connect(event, _on_event.bind(event))
	for event in LOSSY:
		GameEvents.connect(event, _on_lossy.bind(event))
	GameEvents.match_state_changed.connect(func(state: int, info: Dictionary) -> void:
		states.append([_epoch(), state, info.duplicate(true)]))
	GameEvents.scores_changed.connect(func(now: Dictionary) -> void: scores[_epoch()] = now.duplicate(true))


func report() -> Dictionary:
	return {events = events, lossy = lossy, states = states, scores = scores, ticks = ticks, samples = samples,
		blueprints = blueprints, frames = frames, jumps = jumps, own_jumps = own_jumps, starved = starved, errors = errors.lines}


static func game() -> Match:
	var scene := (Engine.get_main_loop() as SceneTree).current_scene
	return scene as Match if scene is Match and scene.is_node_ready() and not scene.is_queued_for_deletion() else null


func _epoch() -> int:
	return game().epoch if game() != null else -1


func _on_event(...args: Array) -> void:
	var event: StringName = args.pop_back()
	if game() != null:
		events.get_or_add(_epoch(), []).append([event, args])


func _on_lossy(...args: Array) -> void:
	var counts: Dictionary = lossy.get_or_add(_epoch(), {})
	counts[args[-1]] = counts.get(args[-1], 0) + 1


static func picture(robot: Robot) -> Array:
	var health := PackedByteArray()
	for part in robot.parts:
		health.append(ceili(part.hp / part.def.hp * 255.0) if part.alive else 0)
	return [robot.global_position, robot.linear_velocity, health, robot.energy, robot.shield, robot.boosting, robot.alive]


func _physics_process(_delta: float) -> void:
	if game() != null and game().is_host:
		_look(game())


func _look(match_now: Match) -> void:
	if match_now.round_number == 0 or match_now.closing:
		return
	_tick += 1
	if not blueprints.has(match_now.epoch):
		var designs := {}
		for id in match_now.robots:
			designs[id] = match_now.robots[id].blueprint.to_dict()
		blueprints[match_now.epoch] = designs
	if not match_now.is_host and _tick % SAMPLE_FRAMES != 0:
		return
	var robots := {}
	for id in match_now.robots:
		robots[id] = picture(match_now.robots[id])
	var hazards := PackedVector3Array()
	for hazard in match_now.arena.hazards:
		hazards.append(hazard.global_position)
		hazards.append(hazard.global_basis.x)
	var into: Dictionary[int, Array] = ticks if match_now.is_host else samples
	into.get_or_add(match_now.epoch, []).append([match_now.server_time, match_now.arena.clock, robots, hazards,
		_shown_time(match_now), match_now.state, match_now.time_left, _predicted(match_now)])


## [id, host time shown] of the robot this machine predicts, or nothing.
static func _predicted(match_now: Match) -> Array:
	var own := match_now.local_robot
	if own == null or own.prediction == null or not own.prediction.active:
		return []
	return [own.robot_id, own.prediction.shown_time()]


## The host time that the puppets are showing right now.
static func _shown_time(match_now: Match) -> float:
	for robot: Robot in match_now.robots.values():
		if not robot.simulate and robot.alive and not robot._frames.is_empty():
			return Robot._now() + robot._clock_offset - Robot.INTERPOLATION_DELAY
	return match_now.server_time


func _process(delta: float) -> void:
	var match_now := game()
	if match_now == null or match_now.is_host:
		return
	# Puppets move once per drawn frame, so this is when they can be compared.
	_look(match_now)
	if match_now.state != Match.State.FIGHT:
		_last.clear()
		return
	for id in match_now.robots:
		var robot := match_now.robots[id]
		if not robot.alive or robot._frames.is_empty():
			_last.erase(id)
			continue
		var predicted := robot.prediction != null and robot.prediction.active
		var pos := robot.get_global_transform_interpolated() * (robot.global_transform.affine_inverse() * robot.core_position())
		if _last.has(id):
			frames += 1
			var was: Array = _last[id]
			var spin := robot.angular_velocity.length() * 1.5
			var speed := maxf(robot.linear_velocity.length(), (was[1] as Vector3).length()) + spin
			var extra := pos.distance_to(was[0]) - speed * maxf(delta, 0.001)
			if extra > JUMP:
				(own_jumps if predicted else jumps).append([snappedf(extra, 0.01), id, match_now.epoch, snappedf(delta, 0.001), snappedf(speed, 0.1)])
			if not predicted and Robot._now() + robot._clock_offset - Robot.INTERPOLATION_DELAY > robot._frames[-1].time + Robot.MAX_EXTRAPOLATION:
				starved += 1
		_last[id] = [pos, robot.linear_velocity]
