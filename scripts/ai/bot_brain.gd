class_name BotBrain
extends Node
## Drives one server-side robot by writing to robot.input. Match adds it for bot players.
##
## Works only from what the robot has left, so a gunner that loses its guns starts ramming.
## Difficulty changes how soon it notices things, how well it aims and which tricks it knows.

enum Difficulty { EASY, NORMAL, HARD }
## CHARGE closes in, RANGE holds a distance facing the enemy, CIRCLE orbits it.
enum Style { CHARGE, RANGE, CIRCLE }

## reaction: age of what it knows about the target, seconds. aim_error: degrees. lead: 0..1 share
## of the correct lead. pause: longest rest between bursts. tricks: flanks, dodges, saves energy.
const SKILLS: Array[Dictionary] = [
	{reaction = 0.45, aim_error = 4.5, lead = 0.35, pause = 1.3, throttle = 0.8, tricks = false},
	{reaction = 0.22, aim_error = 1.8, lead = 0.8, pause = 0.35, throttle = 1.0, tricks = false},
	{reaction = 0.09, aim_error = 0.5, lead = 1.0, pause = 0.0, throttle = 1.0, tricks = true},
]
const PLAN_INTERVAL := 0.1
const DIRECTIONS := 16
const CONTACT_KINDS: Array[StringName] = [&"saw", &"drum", &"hammer", &"flipper", &"ram"]
## Guns that only reach what is almost touching.
const CLOSE_KINDS: Array[StringName] = [&"cone", &"arc"]
const LOB_DISTANCE := 12.0
const GRUDGE_SECONDS := 6.0
const WEAPON_REFRESH := 0.25
## Speed for a sharp turn next to a wall or an edge, m/s.
const CORNER_SPEED := 5.0

var robot: Robot
var difficulty := Difficulty.NORMAL
## Set rng.seed before the first think() to make a fight repeatable.
var rng := RandomNumberGenerator.new()
## What it is doing now, for tests and debugging.
var style := Style.CHARGE
var target: Robot

var _time := 0.0
var _skill: Dictionary = SKILLS[1]
var _arena: Arena
var _robots: Array[Robot] = []
var _attacker_id := 0
var _attacked_at := -100.0

var _guns: Array[Robot.PartState] = []
var _contacts: Array[Robot.PartState] = []
var _preferred_range := 20.0
var _top_speed := 12.0
## Deceleration it can count on, m/s2.
var _braking := 7.0
var _can_boost := false
var _next_refresh := 0.0

var _next_target_check := 0.0
var _seen_pos := Vector3.ZERO
var _seen_vel := Vector3.ZERO
var _seen_at := 0.0
var _next_look := 0.0
var _sight := false
var _sight_since := 0.0
var _error := Vector2.ZERO
var _error_goal := Vector2.ZERO
var _next_error := 0.0
var _burst_until := 0.0
var _rest_until := 0.0

var _next_plan := 0.0
var _move := Vector3.ZERO
var _face := Vector3.ZERO
var _reverse_ok := false
var _reversing := false
var _turn_side := 1.0
## Free distance along the chosen way, metres.
var _clear_ahead := 0.0
## Speed at which it can still stop before the next hole or hazard straight ahead (or behind
## while reversing).
var _speed_limit := INF
## Standing in danger or sliding into it, so getting away beats everything else.
var _in_danger := false
var _last_way := Vector3.ZERO
## Points away from holes and hazards right beside the robot. Zero on open ground.
var _edge_push := Vector3.ZERO
## Horizontal distance from the core to the farthest living part.
var _size := 1.5
## Distance from my nearest contact weapon to the target's nearest part.
var _gap := INF
var _orbit := 1.0
var _next_orbit := 0.0
var _stuck_for := 0.0
## Where it was when it last got anywhere, and when.
var _anchor := Vector3.ZERO
var _anchor_at := 0.0
## Next corner on the way around something, zero while it can go straight.
var _corner := Vector3.ZERO
var _escape_until := 0.0
var _escape := Vector3.ZERO
## Throttle for escaping without turning, for a robot so wedged in that it cannot turn. 0 if not needed.
var _shove := 0.0
var _grinding := 0.0
var _tipped_for := 0.0
var _stuck_count := 0
var _last_stuck := -100.0
var _saving := false
var _boosting := false
var _fleeing := false
var _ray := PhysicsRayQueryParameters3D.new()


func _init() -> void:
	rng.randomize()


func _ready() -> void:
	GameEvents.hit.connect(_on_hit)


func _on_hit(target_id: int, _part: int, _amount: float, _pos: Vector3, source_id: int) -> void:
	if not is_instance_valid(robot) or target_id != robot.robot_id or source_id == 0 or source_id == target_id:
		return
	_attacker_id = source_id
	_attacked_at = _time
	if _skill.tricks and _time > _next_orbit - 2.0 and rng.randf() < 0.15:
		_flip_orbit()


## Match calls this every physics tick. `robots` holds everyone in the round.
func think(delta: float, robots: Array[Robot], arena: Arena) -> void:
	if not is_instance_valid(robot) or not robot.is_inside_tree():
		return
	var input := robot.input
	input.throttle = 0.0
	input.steer = 0.0
	input.primary = false
	input.secondary = false
	input.boost = false
	input.self_right = false
	if not robot.alive:
		return
	_time += delta
	_skill = SKILLS[clampi(difficulty, 0, SKILLS.size() - 1)]
	_arena = arena
	_robots = robots
	if is_instance_valid(arena):
		arena.routes.update()
	if _time >= _next_refresh:
		_next_refresh = _time + WEAPON_REFRESH
		_inspect_parts()
	if _time >= _next_target_check or not _is_enemy(target):
		_next_target_check = _time + 0.5 + _skill.reaction
		_choose_target()
	if target != null:
		_observe(delta)
	if not robot.controls_enabled:
		_seen_at = _time if target == null else _seen_at
		input.aim = _aim_point(null) if target != null else robot.core_position() + _forward() * 10.0
		return
	if _handle_tipping(delta):
		return
	if _time >= _next_plan:
		# Bots that start together would otherwise all plan in the same tick, forever.
		_next_plan = _time + PLAN_INTERVAL + (absi(robot.robot_id) % 6 / 60.0 if _next_plan == 0.0 else 0.0)
		_plan()
		_check_stuck()
	_drive()
	# Backing out did not help, so it is hung up on something: hop.
	input.self_right = _stuck_count >= 3 and _time - _last_stuck < 0.3
	if target == null:
		input.aim = robot.core_position() + _forward() * 10.0
		return
	_fight()


# --- knowing itself -------------------------------------------------------------------------

func _inspect_parts() -> void:
	_guns.clear()
	_contacts.clear()
	var ranged := 0.0
	var contact := 0.0
	var range_sum := 0.0
	var speed_sum := 0.0
	var movers := 0
	var push := 0.0
	var force := 0.0
	var arcing := 0.0
	var core_cell := robot.blueprint.parts[robot.blueprint.core_index()].cell
	_size = 0.5
	for part in robot.parts:
		if not part.alive:
			continue
		var offset := Vector3(part.placement.cell - core_cell) * RobotBlueprint.CELL
		_size = maxf(_size, Vector2(offset.x, offset.z).length() + 0.25)
		var stats := part.def.stats
		match part.def.category:
			PartDef.Category.MOBILITY:
				if stats.kind == &"thruster":
					push += part.placement.transform().basis.y.z
				else:
					movers += 1
					speed_sum += stats.speed
					force += stats.force
			PartDef.Category.WEAPON:
				if CONTACT_KINDS.has(stats.kind):
					_contacts.append(part)
					contact += _threat(stats)
				else:
					_guns.append(part)
					var threat := _threat(stats)
					if stats.kind in CLOSE_KINDS:
						contact += threat
					else:
						ranged += threat
						arcing += threat if stats.kind == &"projectile" else 0.0
						range_sum += threat * _ideal_distance(stats)
	_can_boost = push > 0.5
	# Not all of the drive force reaches the ground, and there is a moment's delay.
	_braking = clampf(force / maxf(robot.mass, 1.0) * 0.55, 3.5, 8.0)
	_top_speed = speed_sum / movers if movers > 0 else 0.0
	if ranged <= contact:
		style = Style.CHARGE
		_preferred_range = 0.0
		return
	_preferred_range = range_sum / ranged
	style = Style.CIRCLE if _top_speed >= 15.0 and arcing < ranged * 0.5 else Style.RANGE


## Rough damage per second, only for weighing weapons against each other.
static func _threat(stats: Dictionary) -> float:
	match stats.kind:
		&"saw": return stats.damage
		&"ram": return stats.damage * 3.0
		&"drum": return stats.damage
		&"flipper": return 45.0
		_: return stats.damage * stats.get("pellets", 1) / stats.interval


static func _reach_of(stats: Dictionary) -> float:
	# Shells live long; this is how far they are still likely to hit something.
	return stats.range if stats.has("range") else stats.speed * (1.5 if stats.get("homing", 0.0) > 0.0 else 1.0)


static func _ideal_distance(stats: Dictionary) -> float:
	var wanted := minf(_reach_of(stats) * 0.45, 26.0)
	var spread: float = stats.get("spread", 0.0)
	return minf(wanted, 0.8 / tan(deg_to_rad(spread))) if spread > 0.0 else wanted


# --- choosing and watching a target -----------------------------------------------------------

func _is_enemy(other: Variant) -> bool:
	if not is_instance_valid(other) or not other is Robot:
		return false
	var candidate: Robot = other
	return candidate != robot and candidate.alive and candidate.is_inside_tree() and not _is_ally(candidate)


func _is_ally(other: Robot) -> bool:
	return other != robot and Net.config.get("mode") == "teams" and other.team == robot.team


## Closest wins, but weak ones, whoever hurt it lately and the current target seem closer.
func _choose_target() -> void:
	var best: Robot = null
	var best_score := INF
	var here := robot.core_position()
	for other: Variant in _robots:
		if not _is_enemy(other):
			continue
		var enemy: Robot = other
		var score := here.distance_to(enemy.core_position())
		if difficulty != Difficulty.EASY:
			score -= (1.0 - minf(enemy.health_fraction(), enemy.core_fraction())) * 14.0
		if enemy.robot_id == _attacker_id and _time - _attacked_at < GRUDGE_SECONDS:
			score -= 10.0
		if enemy == target:
			score -= 5.0
		if score < best_score:
			best_score = score
			best = enemy
	if best != target:
		target = best
		_sight = false
		_gap = INF
		_grinding = 0.0
		if target != null:
			_look()


func _look() -> void:
	_seen_pos = target.core_position()
	_seen_vel = target.linear_velocity
	_seen_at = _time


func _observe(delta: float) -> void:
	if _time - _seen_at >= _skill.reaction:
		_look()
	if _time >= _next_look:
		_next_look = _time + 0.12
		var seen := _has_line_to(target)
		if seen and not _sight:
			_sight_since = _time
		_sight = seen
	if _time >= _next_error:
		_next_error = _time + rng.randf_range(0.25, 0.6)
		_error_goal = Vector2(rng.randfn(), rng.randfn()).limit_length(2.0) * deg_to_rad(_skill.aim_error)
	_error = _error.lerp(_error_goal, 1.0 - exp(-6.0 * delta))


## Where it believes the target is now.
func _target_pos() -> Vector3:
	return _seen_pos + _seen_vel * minf(_time - _seen_at, 0.6) * float(_skill.lead)


func _eye() -> Vector3:
	return _pose(robot, _guns[0]).origin if not _guns.is_empty() else robot.core_position()


func _has_line_to(enemy: Robot) -> bool:
	var query := PhysicsRayQueryParameters3D.create(_eye(), enemy.core_position(), Layers.WORLD | Layers.ROBOTS, [robot.get_rid()])
	var found := robot.get_world_3d().direct_space_state.intersect_ray(query)
	return found.is_empty() or _is_enemy(found.collider)


## World pose of a part. Works for parts that were just shot off too, unlike their nodes.
static func _pose(owner_robot: Robot, part: Robot.PartState) -> Transform3D:
	return owner_robot.global_transform * part.placement.transform()


# --- movement -----------------------------------------------------------------------------------

func _forward() -> Vector3:
	return _flat(-robot.global_basis.z)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()


func _handle_tipping(delta: float) -> bool:
	if robot.global_basis.y.y > 0.35:
		_tipped_for = 0.0
		return false
	_tipped_for += delta
	if _tipped_for < 0.3 + _skill.reaction:
		return false
	# Released now and then in case it only acts on a fresh press.
	robot.input.self_right = fmod(_tipped_for, 1.2) < 0.9
	if target != null:
		_fight()
		robot.input.boost = false
	_stuck_for = 0.0
	return true


func _plan() -> void:
	var here := robot.core_position()
	_face = Vector3.ZERO
	_reverse_ok = false
	_corner = Vector3.ZERO
	var heading := _forward() * (-1.0 if _reversing else 1.0)
	_speed_limit = _safe_speed(_free_distance(here, heading, _stopping(_top_speed) + _size, false))
	_edge_push = Vector3.ZERO
	for i in 8:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0)
		# Faint danger marks places not to linger, which is no reason to shy away.
		_edge_push -= dir * maxf(_danger_at(here, dir, _size + 1.0) - 0.4, 0.0) / 0.6
	_edge_push = _edge_push.limit_length(1.0)
	var want := Vector3.ZERO
	var away_from_hole := _way_out(here)
	_in_danger = away_from_hole != Vector3.ZERO
	if _in_danger:
		_move = away_from_hole
		_reverse_ok = true
		_clear_ahead = 0.0
		return
	if _time < _escape_until:
		want = _escape
		_reverse_ok = true
	elif target != null:
		want = _wish(here)
	elif is_instance_valid(_arena):
		# Nobody to fight: drift back to the middle.
		var middle := _next_point(here, _arena.global_position) - here
		middle.y = 0.0
		want = middle.limit_length(1.0) if middle.length() > 6.0 else Vector3.ZERO
	want += _spread_from_allies(here)
	_move = _safest(here, want.limit_length(1.0))
	if _corner != Vector3.ZERO and is_instance_valid(_arena):
		# Slow enough to turn there, unless overshooting does not matter.
		var way := _corner - here
		way.y = 0.0
		if _arena.routes.free_way(_corner, way, 5.0, 0.0) < 5.0:
			_speed_limit = minf(_speed_limit, sqrt(CORNER_SPEED * CORNER_SPEED + _braking * 2.0 * way.length()))


## The direction and speed the fighting style asks for, before looking where it leads.
func _wish(here: Vector3) -> Vector3:
	var goal := _target_pos()
	var to := goal - here
	to.y = 0.0
	var distance := to.length()
	var toward := to / distance if distance > 0.01 else _forward()
	var side := Vector3(-toward.z, 0.0, toward.x)
	_gap = _measure_gap(distance)
	if style == Style.CHARGE:
		_fleeing = false
		return _wish_charge(goal, here, toward, side, distance)
	_grinding = 0.0
	_fleeing = false
	if not _sight:
		return _flat(_next_point(here, goal) - here)
	var ideal := _preferred_range
	if difficulty != Difficulty.EASY and robot.health_fraction() < 0.4 and robot.health_fraction() < target.health_fraction():
		ideal *= 1.4
	if _time >= _next_orbit:
		_flip_orbit()
	_reverse_ok = true
	_face = toward
	var off := (distance - ideal) / maxf(ideal * 0.35, 2.0)
	if off > 1.0:
		# Something may stand in the way that it can see over.
		var next := _next_point(here, goal)
		if next != goal:
			_reverse_ok = false
			return _flat(next - here)
	if style == Style.CIRCLE:
		# Turrets keep firing sideways and backwards, so it runs nose first: faster, and it can boost.
		_reverse_ok = false
		_fleeing = off < -1.0
		if _fleeing:
			return (-toward + side * _orbit * 0.5).normalized()
		return (side * _orbit + toward * clampf(off, -1.3, 1.3)).normalized()
	if off > 1.0:
		return (toward + side * _orbit * 0.3).normalized()
	if off < -0.8:
		return (-toward + side * _orbit * 0.25).normalized()
	# In the band: rock back and forth across the line of fire instead of sitting still.
	return (toward * _orbit * 0.6 + side * 0.35) * (0.6 if _skill.tricks else 0.45)


func _wish_charge(goal: Vector3, here: Vector3, toward: Vector3, side: Vector3, distance: float) -> Vector3:
	var next := _next_point(here, goal)
	if next != goal:
		_grinding = 0.0
		return _flat(next - here)
	var speed := maxf(robot.linear_velocity.length(), _top_speed * 0.5)
	var meet: Vector3 = goal + _seen_vel * clampf(distance / maxf(speed, 1.0), 0.0, 1.2) * float(_skill.lead)
	var way := _flat(meet - here)
	if way == Vector3.ZERO:
		way = toward
	if _skill.tricks and distance > 7.0 and distance < 22.0:
		# Come in from the side when it is looking this way.
		var facing := _flat(-target.global_basis.z).dot(-toward)
		if facing > 0.7:
			way = (way + side * _orbit * 0.45).normalized()
	var flames := _guns.any(func(gun: Robot.PartState) -> bool: return gun.def.kind() in CLOSE_KINDS)
	if flames and _contacts.is_empty() and distance < 4.0:
		_face = toward
		return Vector3.ZERO
	# Pushing against someone wears off: back away and take another run.
	if _gap < 0.6 and robot.linear_velocity.distance_to(target.linear_velocity) < 2.5:
		_grinding += PLAN_INTERVAL
	else:
		_grinding = maxf(_grinding - PLAN_INTERVAL * 0.5, 0.0)
	if _grinding > _patience():
		_grinding = 0.0
		_start_escape((-toward + side * rng.randf_range(-0.5, 0.5)).normalized(), rng.randf_range(0.7, 1.2))
		_reverse_ok = true
		return _escape
	return way


## Saws and flames work while touching; spikes and drums need a run-up.
func _patience() -> float:
	var patience := 1.2
	for part in _contacts:
		if part.def.kind() == &"saw":
			patience = maxf(patience, 3.0)
		elif part.def.kind() in [&"flipper", &"hammer"]:
			patience = maxf(patience, 2.2)
	return patience if _contacts.size() > 0 else 3.0


func _measure_gap(distance: float) -> float:
	if distance > 9.0 or not is_instance_valid(target):
		return INF
	var best := INF
	for part in _contacts:
		best = minf(best, _distance_to_target(_pose(robot, part).origin))
	return best if not _contacts.is_empty() else _distance_to_target(robot.core_position()) - 1.0


## From a point to the surface of the nearest living part, near enough.
func _distance_to_target(from: Vector3) -> float:
	var best := INF
	for part in target.parts:
		if part.alive:
			var bounds := part.def.local_aabb()
			var local := _pose(target, part).affine_inverse() * from
			best = minf(best, local.distance_to(local.clamp(bounds.position, bounds.end)))
	return maxf(best - 0.25, 0.0)


func _flip_orbit() -> void:
	_orbit = -_orbit if _next_orbit > 0.0 or rng.randf() < 0.5 else _orbit
	_next_orbit = _time + (rng.randf_range(1.2, 2.6) if style == Style.RANGE else rng.randf_range(3.0, 7.0))


func _spread_from_allies(here: Vector3) -> Vector3:
	var push := Vector3.ZERO
	for other: Variant in _robots:
		if is_instance_valid(other) and other is Robot and (other as Robot).alive and _is_ally(other):
			var from := here - (other as Robot).core_position()
			from.y = 0.0
			var distance := from.length()
			if distance < 5.0 and distance > 0.01:
				push += from / distance * (1.0 - distance / 5.0)
	return push


## Where to drive now to end up at `goal`: `goal` itself, or a corner to go around first.
func _next_point(here: Vector3, goal: Vector3) -> Vector3:
	if not is_instance_valid(_arena):
		return goal
	var next := _arena.routes.next_point(here, goal, _size)
	_corner = next if next != goal else Vector3.ZERO
	return next


## Looks around and picks the way closest to `want` that does not end in a hole, hazard or wall.
func _safest(here: Vector3, want: Vector3) -> Vector3:
	var effort := want.length()
	_clear_ahead = 0.0
	if effort < 0.05:
		return Vector3.ZERO
	var wish := want / effort
	var speed := Vector2(robot.linear_velocity.x, robot.linear_velocity.z).length()
	var near := _size + 0.8
	var look := near + 2.0 + speed * 0.5
	# An enemy pinned against a wall must stay a valid goal.
	var wall_look := look
	if target != null and style == Style.CHARGE and _sight:
		wall_look = minf(look, maxf(here.distance_to(_seen_pos) - 1.0, 0.5))
	var push := _edge_push * 1.2
	if _corner != Vector3.ZERO and _time >= _escape_until:
		# The map keeps this way clear of edges, and what lies behind the corner does not matter.
		push = _edge_push * 0.6
		look = clampf(here.distance_to(_corner) + 0.5, near + 0.5, look)
		wall_look = minf(wall_look, look)
	var best := wish
	var best_score := -INF
	var best_danger := 0.0
	for i in DIRECTIONS:
		# Starts at the wish itself and fans out, so open ground keeps the exact direction.
		var angle := TAU / DIRECTIONS * ceilf(i / 2.0) * (1.0 if i % 2 == 0 else -1.0)
		var dir := wish.rotated(Vector3.UP, angle)
		var danger := 1.0 - clampf((_free_distance(here, dir, look, false) - near) / (look - near), 0.0, 1.0)
		danger = maxf(danger, _wall_ahead(here, dir, wall_look) * 0.8)
		if is_instance_valid(_arena):
			# The rays above are thin, but the robot is not: a pole must not catch its side.
			var reach := minf(wall_look, near + 1.0)
			danger = maxf(danger, (1.0 - _arena.routes.free_way(here, dir, reach, _size) / reach) * 0.8)
		# Sticking to the last choice avoids dithering in front of an obstacle.
		var score := dir.dot(wish) + dir.dot(_last_way) * 0.4 - danger * 2.6
		score += dir.dot(push)
		if i == 0 and danger < 0.05 and push.length() < 0.1:
			score = INF
		if score > best_score:
			best_score = score
			best_danger = danger
			best = dir
		if score == INF:
			break
	_last_way = best
	var free := _free_distance(here, best, maxf(_stopping(speed) + 4.0, 14.0), true)
	if best_danger < 0.05:
		_clear_ahead = free
	elif style != Style.CHARGE and best.dot(wish) < 0.3 and _time > _next_orbit - 2.0:
		_flip_orbit()
	return best * effort * (1.0 - best_danger * 0.6)


## Speed from which it can stop `free` metres on, with the nose still on safe ground.
func _safe_speed(free: float) -> float:
	return sqrt(_braking * 2.0 * maxf(free - _size - 0.3, 0.0))


func _stopping(speed: float) -> float:
	return speed * 0.2 + speed * speed / (2.0 * _braking)


## Metres until a hole or hazard in that direction, or a wall if asked, at most `limit`.
func _free_distance(here: Vector3, dir: Vector3, limit: float, walls: bool) -> float:
	if walls:
		var from := here + Vector3.UP * 0.2
		var found := _look_along(from, from + dir * limit, Layers.WORLD | Layers.HAZARDS)
		if not found.is_empty() and (found.normal as Vector3).y < 0.6:
			limit = from.distance_to(found.position)
	var distance := 1.5
	while distance < limit:
		if _danger_at(here, dir, distance) > 0.5:
			return distance - 1.0
		distance += 1.5
	return limit


## If it stands in danger or is about to slide into a hole, the way back to safety.
func _way_out(here: Vector3) -> Vector3:
	var velocity := robot.linear_velocity
	velocity.y = 0.0
	var speed := velocity.length()
	var sliding := speed > 2.0 and _danger_at(here, velocity / speed, _stopping(speed) * 0.8 + _size * 0.5) > 0.9
	if not sliding and _danger_at(here, Vector3.ZERO, 0.0) < 0.5:
		return Vector3.ZERO
	if is_instance_valid(_arena):
		var known := _arena.way_out(here)
		if known != Vector3.ZERO:
			_last_way = known
			return known
		var way := _flat(_arena.routes.way_out(here) - here)
		if way != Vector3.ZERO:
			_last_way = way
			return way
	var best := Vector3.ZERO
	var best_score := INF
	for i in DIRECTIONS:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / DIRECTIONS)
		var score := _danger_at(here, dir, _size + 0.8) + _danger_at(here, dir, _size + 3.0) + _wall_ahead(here, dir, 4.0)
		if is_instance_valid(_arena):
			score += 1.0 - _arena.routes.free_way(here, dir, 4.0, 0.0) / 4.0
		score += dir.dot(velocity) * 0.05 if sliding else 0.0
		score -= absf(dir.dot(_forward())) * 0.25 + dir.dot(_last_way) * 0.2
		if is_instance_valid(_arena):
			score -= dir.dot(_flat(_arena.global_position - here)) * 0.15
		if score < best_score:
			best_score = score
			best = dir
	_last_way = best
	return best


func _look_along(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	_ray.from = from
	_ray.to = to
	_ray.collision_mask = mask
	return robot.get_world_3d().direct_space_state.intersect_ray(_ray)


## 0 safe .. 1 deadly, for the floor `distance` metres away.
func _danger_at(here: Vector3, dir: Vector3, distance: float) -> float:
	var kill_height := _arena.kill_height if is_instance_valid(_arena) else -15.0
	var top := here + dir * distance + Vector3.UP * 1.5
	if top.y <= kill_height:
		return 1.0
	var found := _look_along(top, Vector3(top.x, kill_height, top.z), Layers.WORLD)
	if found.is_empty():
		return 1.0
	var floor_pos: Vector3 = found.position
	var danger := 0.0
	var drop := here.y - floor_pos.y
	if drop > 3.0 + distance * 0.7:
		danger = clampf(drop / 12.0, 0.3, 0.8)
	if is_instance_valid(_arena):
		# Easy bots see holes but walk into saws and crushers like a beginner would.
		danger = maxf(danger, _arena.danger_at(floor_pos, difficulty != Difficulty.EASY))
	return clampf(danger, 0.0, 1.0)


## 0 nothing within `look`, 1 touching a wall. Ramps do not count.
func _wall_ahead(here: Vector3, dir: Vector3, look: float) -> float:
	var from := here + Vector3.UP * 0.2
	var found := _look_along(from, from + dir * look, Layers.WORLD | Layers.HAZARDS)
	if found.is_empty() or (found.normal as Vector3).y > 0.6:
		return 0.0
	var room := from.distance_to(found.position) - 1.8
	return clampf(1.0 - room / maxf(look - 1.8, 0.5), 0.0, 1.0)


func _start_escape(dir: Vector3, seconds: float) -> void:
	_escape = dir
	_shove = 0.0
	_escape_until = _time + seconds
	_stuck_for = 0.0


func _check_stuck() -> void:
	var here := robot.core_position()
	var trying := _move.length() > 0.4 and _time >= _escape_until
	# Pushing an enemy has its own rule.
	if not trying or _gap < 0.6 or here.distance_to(_anchor) > 1.2:
		_anchor = here
		_anchor_at = _time
	var speed := Vector2(robot.linear_velocity.x, robot.linear_velocity.z).length()
	# Turning on the spot is not being stuck, unless it goes on and on.
	if not trying or speed > 0.7 or _gap < 0.6 or absf(robot.angular_velocity.y) > 0.6:
		_stuck_for = maxf(_stuck_for - PLAN_INTERVAL * 2.0, 0.0)
	else:
		_stuck_for += PLAN_INTERVAL
	if _stuck_for > 1.0 or _time - _anchor_at > 2.5:
		_stuck_count = _stuck_count + 1 if _time - _last_stuck < 6.0 else 1
		_last_stuck = _time
		_anchor_at = _time
		if is_instance_valid(_arena):
			_arena.routes.report_snag(here + _move.normalized() * _size * 0.7)
		_start_escape(_way_back(here), rng.randf_range(0.8, 1.4))
		if _stuck_count >= 2:
			_shove = _pick_shove(here)
		_flip_orbit()


## Forwards or backwards in turn, but not out of safety into a hole.
func _pick_shove(here: Vector3) -> float:
	var way := 1.0 if _stuck_count % 2 == 1 else -1.0
	var risky := func(side: float) -> bool: return _danger_at(here, _forward() * side, _size + 1.5) > 0.5
	if not _in_danger and risky.call(way):
		way = -way
		if risky.call(way):
			return 0.0
	return way


## Roughly backwards, but where there is room.
func _way_back(here: Vector3) -> Vector3:
	var back := _forward() * (1.0 if _reversing else -1.0)
	var best := back
	var best_score := -INF
	for i in 5:
		var dir := back.rotated(Vector3.UP, (i - 2) * 0.45 + rng.randf_range(-0.2, 0.2))
		var score := rng.randf() * 0.5 - _wall_ahead(here, dir, 4.0) + dir.dot(back) * 0.5
		if is_instance_valid(_arena):
			score += _arena.routes.free_way(here, dir, 4.0, 0.0) / 4.0
		if score > best_score:
			best_score = score
			best = dir
	return best


## Tank steering toward _move; turns on the spot when it points well off.
func _drive() -> void:
	var input := robot.input
	var forward := _forward()
	if forward == Vector3.ZERO:
		return
	if _shove != 0.0 and _time < _escape_until:
		input.throttle = _shove
		return
	var effort := minf(_move.length(), 1.0)
	var heading := _move
	if effort < 0.05:
		if _face == Vector3.ZERO:
			return
		heading = _face
		_reversing = false
	else:
		var off := absf(_angle_to(forward, heading))
		_reversing = _reverse_ok and off > (PI * 0.5 if _reversing else PI * 0.62)
	var angle := _angle_to(forward, -heading if _reversing else heading)
	if absf(angle) > 2.0 and _edge_push.length() > 0.1:
		# Swing the nose around over safe ground.
		_turn_side = -1.0 if _angle_to(forward, _edge_push) < 0.0 else 1.0
		angle = absf(angle) * _turn_side
	elif absf(angle) > 2.8:
		angle = absf(angle) * _turn_side
	else:
		_turn_side = -1.0 if angle < 0.0 else 1.0
	# angular_velocity.y is positive when turning left, so adding it damps a right turn.
	input.steer = clampf(angle * 2.2 + robot.angular_velocity.y * 0.22, -1.0, 1.0)
	if effort >= 0.05:
		var along := maxf(cos(angle), 0.0)
		if absf(angle) < 1.2:
			along = maxf(along, 0.35)
		var direction := -1.0 if _reversing else 1.0
		var along_speed := robot.linear_velocity.dot(forward) * direction
		# Still sliding the other way: push back with all it has, whatever lies behind.
		var limit := 1.0 if along_speed < -0.5 else _speed_limit / maxf(_top_speed, 1.0)
		if _in_danger:
			limit = maxf(limit, 0.4)
		if along_speed > _speed_limit + 1.0 and not _in_danger:
			input.throttle = -direction
		else:
			input.throttle = minf(effort * along * float(_skill.throttle), limit) * direction
	input.boost = _wants_boost(angle, effort)


## Signed angle from one flat direction to another, positive to the right.
static func _angle_to(from: Vector3, to: Vector3) -> float:
	return -from.signed_angle_to(to, Vector3.UP)


func _wants_boost(angle: float, effort: float) -> bool:
	if not _can_boost or _reversing or effort < 0.6 or absf(angle) > 0.3 or target == null or robot.energy_max <= 0.0:
		_boosting = false
		return false
	var charge := robot.energy / robot.energy_max
	var distance := robot.core_position().distance_to(_seen_pos)
	var useful := distance > 2.5 and distance < 30.0 if style == Style.CHARGE else distance > _preferred_range * 1.8
	if _fleeing:
		useful = true
	_boosting = useful and _clear_ahead > maxf(8.0 if _fleeing else minf(distance, 13.0), _stopping(robot.linear_velocity.length()) * 0.9) and charge > (0.2 if _boosting else 0.55)
	return _boosting


# --- fighting -------------------------------------------------------------------------------------

func _fight() -> void:
	var input := robot.input
	var gun := _leading_gun()
	input.aim = _aim_point(gun)
	_manage_energy()
	var may_shoot: bool = _sight and _time - _sight_since >= _skill.reaction and _in_burst()
	for part in _guns:
		if not may_shoot or not part.alive or not _can_hit(part, input.aim):
			continue
		if part.def.stats.trigger == &"primary":
			input.primary = true
		else:
			input.secondary = true
	if _saving:
		input.primary = false
		input.secondary = false
	for part in _contacts:
		if part.alive and part.def.stats.trigger == &"secondary" and _contact_ready(part):
			input.secondary = true
			# Leave the energy for the swing that is about to land.
			if _skill.tricks and part.def.kind() != &"drum" and robot.energy < float(part.def.stats.energy) * 1.5:
				input.primary = false


## Lets the battery recover instead of dribbling out single shots.
func _manage_energy() -> void:
	if robot.energy_max <= 0.0 or difficulty == Difficulty.EASY:
		_saving = false
		return
	var charge := robot.energy / robot.energy_max
	_saving = charge < (0.35 if _saving else 0.08)


func _in_burst() -> bool:
	if _skill.pause <= 0.0:
		return true
	if _time < _rest_until:
		return false
	if _burst_until <= _rest_until:
		_burst_until = _time + rng.randf_range(0.8, 2.0)
	if _time < _burst_until:
		return true
	_rest_until = _time + rng.randf_range(0.3, 1.0) * float(_skill.pause)
	_burst_until = _rest_until
	return false


## All guns share one aim point: serve a loaded shell or rocket first, then the strongest gun.
func _leading_gun() -> Robot.PartState:
	var ready: Dictionary[int, float] = {}
	if is_instance_valid(robot.weapons):
		ready = robot.weapons.readiness()
	var distance := robot.core_position().distance_to(_seen_pos)
	var best: Robot.PartState = null
	var best_score := -INF
	for part in _guns:
		var stats := part.def.stats
		var score := _threat(stats)
		if stats.kind == &"projectile":
			# Up close a slow bomb seldom lands, so the others should not wait for it.
			var worth: bool = not stats.get("lob", false) or distance > LOB_DISTANCE
			score += 200.0 if worth and float(ready.get(part.index, 1.0)) > 0.85 else -200.0
		if distance > _reach_of(stats):
			score -= 1000.0
		if score > best_score:
			best_score = score
			best = part
	return best


func _aim_point(gun: Robot.PartState) -> Vector3:
	var goal := _target_pos()
	var from := _pose(robot, gun).origin if gun != null else robot.core_position()
	if gun != null and gun.def.kind() == &"projectile":
		var stats := gun.def.stats
		var flight := 0.0
		for i in 3:
			flight = minf(Projectile.flight_time(stats, from.distance_to(goal + _seen_vel * flight)), 3.0)
		# A homing rocket corrects part of the lead by itself.
		var lead: float = _skill.lead * (0.6 if stats.homing > 0.0 else 1.0)
		# Only the lead: the weapon system raises the barrel for shells that drop.
		goal += _seen_vel * flight * lead
	var to := goal - from
	var side := to.cross(Vector3.UP).normalized()
	return goal + (side * tan(_error.x) + Vector3.UP * tan(_error.y) * 0.6) * to.length()


func _can_hit(part: Robot.PartState, aim: Vector3) -> bool:
	var from := _pose(robot, part).origin
	var stats := part.def.stats
	var distance := from.distance_to(_seen_pos)
	if distance > _reach_of(stats) + (1.0 if stats.kind in CLOSE_KINDS else 0.0):
		return false
	# A weapon cannot shoot through its own mount.
	return (aim - from).normalized().dot(_pose(robot, part).basis.y) > -0.25


func _contact_ready(part: Robot.PartState) -> bool:
	if not _is_enemy(target):
		return false
	var stats := part.def.stats
	var from := _pose(robot, part).origin
	var distance := robot.core_position().distance_to(_seen_pos)
	if stats.kind == &"drum":
		# Reach full speed just before contact.
		var closing := maxf(robot.linear_velocity.length() + 2.0, 4.0)
		return distance < closing * (float(stats.spinup) + 0.8) + 3.0 and (not _saving or distance < 6.0)
	if distance > float(stats.reach) + 6.0:
		return false
	var basis := _pose(robot, part).basis
	# Probe the middle of the swing, in front of the mount.
	var middle := from - basis.z * float(stats.reach) * 0.55
	return _distance_to_target(middle) < float(stats.reach) * 0.5 and robot.energy >= float(stats.energy)
