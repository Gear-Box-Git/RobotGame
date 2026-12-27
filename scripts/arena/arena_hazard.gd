class_name ArenaHazard
extends AnimatableBody3D
## Something in an arena that acts on a schedule. Its pose is a pure function of the clock;
## tick() runs only on the machine that simulates, and is the only place that touches robots.

enum Stage { IDLE, WARNING, ACTIVE }

var arena: Arena
## Length of a full cycle and the delay before this hazard's first one.
var period := 10.0
var offset := 0.0
## Names for GameEvents.arena_event when the warning and the strike begin. Empty for silent.
var warning_event: StringName
var strike_event: StringName
## Robots drive on it, so it belongs on the bots' map of the arena.
var is_floor := false

var _stage := Stage.IDLE
var _time := 0.0
var _next_hit: Dictionary[int, float] = {}


func _init() -> void:
	collision_layer = Layers.WORLD
	collision_mask = 0
	# Poses are written in the physics step already; syncing would delay them by a tick.
	sync_to_physics = false


## Position in the cycle, negative before the first one.
func phase(clock: float) -> float:
	return clock - offset if clock < offset else fmod(clock - offset, period)


func stage_at(_clock: float) -> Stage:
	return Stage.IDLE


func apply_clock(_clock: float) -> void:
	pass


func danger(_pos: Vector3, _clock: float) -> float:
	return 0.0


## Direction to drive in to get away, for hazards too large to see the end of. Zero if unknown.
func way_out(_pos: Vector3, _clock: float) -> Vector3:
	return Vector3.ZERO


## Where the event sounds come from.
func event_position() -> Vector3:
	return global_position


func tick(delta: float) -> void:
	_time += delta
	var now := stage_at(arena.clock)
	if now != _stage:
		_stage = now
		if now == Stage.WARNING and warning_event != &"":
			GameEvents.arena_event.emit(warning_event, event_position())
		elif now == Stage.ACTIVE and strike_event != &"":
			GameEvents.arena_event.emit(strike_event, event_position())
	if now == Stage.ACTIVE:
		strike()


## Runs every simulated tick while active.
func strike() -> void:
	pass


## Robots overlapping the shape, each with the index of its touched part closest to the middle.
func robots_in(shape: Shape3D, xf: Transform3D) -> Dictionary[Robot, int]:
	var out: Dictionary[Robot, int] = {}
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = xf
	query.collision_mask = Layers.ROBOTS
	var space := get_world_3d().direct_space_state
	# One big robot can fill the result list, so ask again without those already found.
	for attempt in 8:
		var found := space.intersect_shape(query, 32)
		var nearest: Dictionary[Robot, float] = {}
		var exclude := query.exclude
		for contact in found:
			exclude.append(contact.rid)
			var robot := contact.collider as Robot
			if robot == null or not robot.alive:
				continue
			var part := robot.part_from_shape(contact.shape as int)
			if part < 0 or part >= robot.parts.size():
				continue
			var distance := robot.parts[part].shape.global_position.distance_squared_to(xf.origin)
			if distance < nearest.get(robot, INF):
				nearest[robot] = distance
				out[robot] = part
		if found.size() < 32:
			break
		query.exclude = exclude
	return out


## True at most once per `interval` for each robot.
func may_hit(robot: Robot, interval: float) -> bool:
	var key := robot.get_instance_id()
	if _next_hit.get(key, 0.0) > _time:
		return false
	_next_hit[key] = _time + interval
	return true


## Damages every robot in the shape and returns those that were hit now.
func hurt(shape: Shape3D, xf: Transform3D, amount: float, interval: float) -> Array[Robot]:
	var out: Array[Robot] = []
	var touched := robots_in(shape, xf)
	for robot in touched:
		if may_hit(robot, interval):
			var part := touched[robot]
			var at := robot.parts[part].shape.global_position
			robot.apply_damage(part, amount, 0, at)
			out.append(robot)
	return out


func add_shape(shape: Shape3D, xf := Transform3D.IDENTITY) -> CollisionShape3D:
	var node := CollisionShape3D.new()
	node.shape = shape
	node.transform = xf
	add_child(node)
	return node
