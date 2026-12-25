class_name Match
extends Node3D
## Runs a match: builds the arena, spawns robots, counts rounds, replicates state.
## Works from Net.players and Net.config on every machine.
##
## Only the host decides anything here. Clients change state when MatchReplicator
## tells them to, through the client_* functions.

signal paused_changed(paused: bool)

enum State { LOADING, COUNTDOWN, FIGHT, ROUND_END, MATCH_END }

const SCORE_INTERVAL := 0.2
## Replays in a row before the match is settled on the score so far.
const MAX_DRAWS := 3
const HEALTH_TIE := 0.005

## Builds robots; same signature as Robot.create. Tests swap in their own.
static var robot_factory: Callable = Robot.create

var state := State.LOADING
## Seconds left in the current state.
var time_left := 0.0
var round_number := 0
var arena: Arena
var robots: Dictionary[int, Robot] = {}
## id -> {wins: int, kills: int, deaths: int, damage: float}
var scores: Dictionary = {}
var local_robot: Robot

var is_host := false
var local_id := 1
## Seconds the host has simulated in this match. Snapshots are stamped with it.
var server_time := 0.0
## Differs for every round ever played, so stray packets can be told apart.
var epoch := -1
## Last info sent with match_state_changed.
var info: Dictionary = {}
## True once the match is being torn down; no packets are sent or accepted any more.
var closing := false

var replicator: MatchReplicator
var loader: MatchLoader
var player: PlayerControl
var hud: Hud
var notice: ConnectionNotice

## How long the others wait for a slow computer, from when the host has loaded. It joins the running
## round if it takes longer.
var loading_timeout := 45.0
var countdown_time := 3.0
var round_end_time := 4.0

## Net.players as it was when the match began; keeps names of people who left.
var _roster: Dictionary[int, Dictionary] = {}
var _left: Dictionary[int, bool] = {}
var _dead: Dictionary[int, bool] = {}
## Everything that lives for one round hangs below this node.
var _round_root: Node3D
var _arena_used := false
var _started_with_opponents := false
var _draws := 0
var _winner: Dictionary = {}
var _scores_dirty := false
var _score_timer := 0.0
var _force_killing := false
## This machine has already decided to change screens.
var _leaving := false


func _ready() -> void:
	if not Net.is_active():
		# The session ended while this screen was loading, too early for the signal below.
		_leaving = true
		closing = true
		set_physics_process(false)
		App.goto(&"menu", {message = Net.last_error})
		return
	is_host = multiplayer.is_server()
	local_id = Net.local_id()
	# Input and bots must act before the robots simulate in the same tick.
	process_physics_priority = -100
	_capture_roster()

	replicator = MatchReplicator.new()
	replicator.name = "Replicator"
	replicator.game = self
	player = PlayerControl.new()
	player.name = "Player"
	player.game = self
	hud = Hud.new()
	hud.name = "Hud"
	hud.game = self
	loader = MatchLoader.new()
	loader.name = "Loader"
	loader.game = self

	Net.session_ended.connect(_on_session_ended)
	if is_host:
		Net.players_changed.connect(_on_players_changed)
		multiplayer.peer_disconnected.connect(_on_player_left)
		GameEvents.hit.connect(_on_hit)
		GameEvents.robot_destroyed.connect(_on_robot_destroyed)
	add_child(replicator)
	add_child(player)
	add_child(hud)
	add_child(loader)
	if not is_host:
		notice = ConnectionNotice.new()
		notice.name = "ConnectionNotice"
		notice.game = self
		add_child(notice)
	_apply_state(State.LOADING, loading_timeout, _make_info(loading_timeout))
	replicator.start()
	loader.run()


func _physics_process(delta: float) -> void:
	if closing:
		return
	if arena != null and round_number > 0:
		arena.clock += delta
	if state != State.LOADING or loader.done:
		time_left = maxf(time_left - delta, 0.0)
	if not is_host:
		return
	server_time += delta
	if state == State.FIGHT:
		_think_bots(delta)
	_kill_fallen()
	_send_scores(delta)
	match state:
		State.LOADING:
			if loader.done and (time_left <= 0.0 or replicator.everyone_loaded(human_ids())):
				_begin_round()
		State.COUNTDOWN:
			if time_left <= 0.0:
				_enter(State.FIGHT, maxf(float(Net.config.get("time", 180)), 1.0))
		State.FIGHT:
			_check_round_over()
		State.ROUND_END:
			if time_left <= 0.0:
				if _match_is_decided():
					_finish_match()
				else:
					_begin_round()


# --- For the HUD -------------------------------------------------------------

## Host only: plays the match again with whoever is still here.
func request_rematch() -> void:
	if not is_host or closing or state != State.MATCH_END:
		return
	_capture_roster()
	if _started_with_opponents and _sides(participants()).size() < 2:
		request_leave()
		return
	round_number = 0
	_draws = 0
	_winner = {}
	_begin_round()


## The host takes everyone back to the lobby. A client leaves the session alone.
func request_leave() -> void:
	if _leaving:
		return
	_leaving = true
	closing = true
	if not is_host:
		Net.leave()
		App.goto(&"menu")
		return
	# Clients stop sending before this scene goes away, or their packets hit nothing.
	await replicator.announce_closing()
	if not is_inside_tree():
		return
	# Their last packets may still be on the way.
	await get_tree().create_timer(0.1).timeout
	var next := App.after_match
	App.after_match = &""
	if next != &"" and Net.is_solo():
		Net.leave()
		App.goto(next)
	else:
		Net.return_to_lobby()


## The people whose machines are still loading, as far as this one knows.
func waiting_for() -> Array[int]:
	var out: Array[int] = []
	for id: int in Net.players:
		if not Net.players[id].get("bot", false) and not replicator.loaded.has(id) and not (id == local_id and loader.done):
			out.append(id)
	return out


func can_rematch() -> bool:
	return is_host and state == State.MATCH_END


func is_teams() -> bool:
	return Net.config.get("mode", "ffa") == "teams"


func player_name(id: int) -> String:
	return str(_roster[id].get("name", "?")) if _roster.has(id) else ""


## The robot the camera follows: the player's own, or the one being spectated.
func viewed_robot() -> Robot:
	return player.target() if player != null else null


# --- Who plays ---------------------------------------------------------------

func _capture_roster() -> void:
	_roster.clear()
	_left.clear()
	scores = {}
	for id in Net.players:
		_roster[id] = Net.players[id].duplicate()
		scores[id] = {wins = 0, kills = 0, deaths = 0, damage = 0.0}


## Everyone still in the match, in a stable order.
func participants() -> Array[int]:
	var out: Array[int] = []
	for id in _roster:
		if not _left.has(id):
			out.append(id)
	out.sort()
	return out


func human_ids() -> Array[int]:
	return participants().filter(func(id: int) -> bool: return not _roster[id].get("bot", false))


## Side a player fights for: the team, or the player alone in a free for all.
func side_of(id: int) -> int:
	return int(_roster[id].get("team", 0)) if is_teams() else id


func _sides(ids: Array[int]) -> Array[int]:
	var out: Array[int] = []
	for id in ids:
		if not out.has(side_of(id)):
			out.append(side_of(id))
	return out


func living_ids() -> Array[int]:
	var out: Array[int] = []
	for id in robots:
		if not _dead.has(id) and robots[id].alive:
			out.append(id)
	return out


func _on_players_changed() -> void:
	for id in participants():
		if not Net.players.has(id):
			_on_player_left(id)


func _on_player_left(id: int) -> void:
	if closing or not _roster.has(id) or _left.has(id):
		return
	_left[id] = true
	if robots.has(id):
		kill_robot(id)


func _on_session_ended(reason: String) -> void:
	if _leaving:
		return
	_leaving = true
	closing = true
	App.goto(&"menu", {message = reason})


# --- Host: match flow --------------------------------------------------------

func _begin_round() -> void:
	# A draw is replayed under the same number.
	if _draws == 0 or round_number == 0:
		round_number += 1
	epoch = randi() & 0x3fffffff if epoch < 0 else epoch + 1
	var ids := participants()
	if round_number == 1:
		_started_with_opponents = _sides(ids).size() > 1
	var spawns := _choose_spawns(ids)
	_build_round(spawns)
	replicator.send_round(spawns)
	_winner = {}
	_enter(State.COUNTDOWN, countdown_time)


func _check_round_over() -> void:
	var sides := _sides(living_ids())
	if sides.is_empty():
		_end_round([])
	elif sides.size() == 1 and _sides(_robot_ids()).size() > 1:
		_end_round(_members(sides[0]))
	elif time_left <= 0.0:
		_end_round(_healthiest())


func _robot_ids() -> Array[int]:
	var out: Array[int] = []
	out.assign(robots.keys())
	return out


func _members(side: int) -> Array[int]:
	return participants().filter(func(id: int) -> bool: return side_of(id) == side)


## Members of the side with the most health left, or nobody when it is a tie.
func _healthiest() -> Array[int]:
	var totals: Dictionary[int, float] = {}
	var counts: Dictionary[int, int] = {}
	var alive_ids := living_ids()
	for id in robots:
		var side := side_of(id)
		totals[side] = totals.get(side, 0.0) + (robots[id].health_fraction() if alive_ids.has(id) else 0.0)
		counts[side] = counts.get(side, 0) + 1
	var best := -1.0
	var best_side := 0
	var tie := false
	for side in totals:
		var share := totals[side] / counts[side]
		if absf(share - best) <= HEALTH_TIE:
			tie = true
		elif share > best:
			tie = false
			best_side = side
		best = maxf(best, share)
	var winners: Array[int] = []
	return winners if tie else _members(best_side)


func _end_round(winners: Array[int]) -> void:
	if winners.is_empty():
		_draws += 1
	else:
		_draws = 0
		for id in winners:
			scores[id].wins += 1
	_winner = _describe(winners)
	_enter(State.ROUND_END, round_end_time)


func _match_is_decided() -> bool:
	if _draws >= MAX_DRAWS:
		return true
	if _started_with_opponents and _sides(participants()).size() < 2:
		return true
	return participants().any(func(id: int) -> bool:
		return scores[id].wins >= maxi(int(Net.config.get("rounds", 2)), 1))


func _finish_match() -> void:
	var ids := participants()
	var sides := _sides(ids)
	if _started_with_opponents and sides.size() == 1:
		_winner = _describe(ids)
	else:
		var most := 0
		for id in ids:
			most = maxi(most, scores[id].wins)
		var leading := sides.filter(func(side: int) -> bool:
			return _members(side).any(func(id: int) -> bool: return scores[id].wins == most))
		var winners: Array[int] = []
		if leading.size() == 1 and most > 0:
			winners = _members(leading[0])
		_winner = _describe(winners)
	_enter(State.MATCH_END, 0.0)


## Winner fields of the state info. A draw is id 0, team -1 and an empty name.
func _describe(winners: Array[int]) -> Dictionary:
	if winners.is_empty():
		return {}
	var best := winners[0]
	for id in winners:
		if scores[id].damage > scores[best].damage:
			best = id
	if is_teams():
		return {id = best, name = "Team %d" % (side_of(best) + 1), team = side_of(best)}
	return {id = best, name = player_name(best), team = -1}


func _make_info(seconds: float) -> Dictionary:
	return {round = round_number, time = seconds, winner_id = _winner.get("id", 0),
		winner_name = _winner.get("name", ""), winner_team = _winner.get("team", -1),
		scores = scores.duplicate(true)}


func _enter(new_state: State, seconds: float) -> void:
	_scores_dirty = false
	replicator.send_state(new_state, seconds, _make_info(seconds))
	_apply_state(new_state, seconds, _make_info(seconds))


func _apply_state(new_state: State, seconds: float, new_info: Dictionary) -> void:
	state = new_state
	time_left = seconds
	info = new_info
	if is_host and arena != null:
		arena.simulate = state == State.FIGHT
	for robot: Robot in robots.values():
		robot.controls_enabled = state == State.FIGHT
		if is_host and state != State.FIGHT:
			robot.input.release()
	GameEvents.scores_changed.emit(scores)
	GameEvents.match_state_changed.emit(state, info)


# --- Host: fighting ----------------------------------------------------------

func _think_bots(delta: float) -> void:
	var everyone: Array[Robot] = []
	everyone.assign(robots.values())
	for robot in everyone:
		var brain := robot.get_node_or_null(^"Brain") as BotBrain
		if brain != null and robot.alive:
			brain.think(delta, everyone, arena)


func _kill_fallen() -> void:
	for id in living_ids():
		var height := robots[id].core_position().y
		if height < arena.kill_height or not is_finite(height):
			kill_robot(id, robots[id].last_attacker_id)


## Host only. Destroys a robot whatever its health.
func kill_robot(id: int, killer_id := 0) -> void:
	if not is_host or _dead.has(id) or not robots.has(id):
		return
	var robot := robots[id]
	var core := robot.blueprint.core_index()
	# This is not damage anyone dealt with a weapon, so it stays out of the scores.
	_force_killing = true
	for factor: float in [1.0, 1000.0]:
		if not _dead.has(id):
			robot.apply_damage(core, (robot.parts[core].hp + robot.shield + 1.0) * factor, killer_id, robot.core_position())
	_force_killing = false
	if not _dead.has(id):
		robot.alive = false
		GameEvents.robot_destroyed.emit(id, killer_id, robot.core_position())


func _on_hit(target_id: int, _part: int, amount: float, _pos: Vector3, source_id: int) -> void:
	if state != State.FIGHT or _force_killing or not _is_enemy(source_id, target_id):
		return
	scores[source_id].damage += amount
	_scores_dirty = true


func _on_robot_destroyed(id: int, killer_id: int, _pos: Vector3) -> void:
	if _dead.has(id) or not robots.has(id):
		return
	_dead[id] = true
	if state != State.FIGHT:
		return
	scores[id].deaths += 1
	var blamed := killer_id if killer_id != 0 else robots[id].last_attacker_id
	if _is_enemy(blamed, id):
		scores[blamed].kills += 1
	_scores_dirty = true


func _is_enemy(source_id: int, target_id: int) -> bool:
	return source_id != target_id and scores.has(source_id) and _roster.has(target_id) \
		and side_of(source_id) != side_of(target_id)


func _send_scores(delta: float) -> void:
	_score_timer -= delta
	if _scores_dirty and _score_timer <= 0.0:
		_scores_dirty = false
		_score_timer = SCORE_INTERVAL
		replicator.send_scores(scores)
		GameEvents.scores_changed.emit(scores)


# --- Clients, called by MatchReplicator --------------------------------------

func client_begin_round(new_epoch: int, number: int, time: float, spawns: Array) -> void:
	epoch = new_epoch
	round_number = number
	server_time = time
	_build_round(spawns)


func client_set_state(new_state: State, seconds: float, new_info: Dictionary) -> void:
	scores = (new_info.get("scores", {}) as Dictionary).duplicate(true)
	_apply_state(new_state, seconds, new_info)


func client_set_scores(new_scores: Dictionary) -> void:
	scores = new_scores
	GameEvents.scores_changed.emit(scores)


func client_robot_destroyed(id: int, killer_id: int) -> void:
	_dead[id] = true
	if robots.has(id) and robots[id].alive:
		robots[id].alive = false
		robots[id].died.emit(killer_id)


# --- Building a round --------------------------------------------------------

func build_arena() -> void:
	if _round_root != null:
		# Out of the tree at once, so the new nodes can take over the names.
		remove_child(_round_root)
		_round_root.queue_free()
	_round_root = Node3D.new()
	_round_root.name = "Round"
	add_child(_round_root)
	move_child(_round_root, 0)
	arena = Arena.create(StringName(str(Net.config.get("arena", ""))))
	arena.name = "Arena"
	_round_root.add_child(arena)
	_arena_used = false


## spawns: [[id, team, transform], ...]
func _build_round(spawns: Array) -> void:
	robots.clear()
	_dead.clear()
	Projectile.clear_all()
	local_robot = null
	if _arena_used:
		build_arena()
	_arena_used = true
	arena.clock = 0.0
	for spawn: Array in spawns:
		_spawn(spawn[0], spawn[1], spawn[2])
	GameEvents.local_robot_changed.emit(local_robot)


func _spawn(id: int, team: int, place: Transform3D) -> void:
	var robot: Robot = robot_factory.call(blueprint_of(id), id, player_name(id), is_host)
	robot.team = team
	robot.transform = place
	robot.input.aim = place * Vector3(0, 1, -30)
	if not is_host:
		# Snapshots move puppets every frame; physics interpolation would fight that.
		robot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	elif _roster[id].get("bot", false):
		var brain := BotBrain.new()
		brain.name = "Brain"
		brain.robot = robot
		brain.difficulty = clampi(int(_roster[id].get("difficulty", 1)), 0, 2) as BotBrain.Difficulty
		robot.add_child(brain)
	robots[id] = robot
	robot.tree_exiting.connect(_on_robot_gone.bind(id, robot))
	if id == local_id:
		robot.predict()
	_round_root.add_child(robot)
	robot.reset_physics_interpolation()
	if id == local_id:
		local_robot = robot


func _on_robot_gone(id: int, robot: Robot) -> void:
	if robots.get(id) == robot:
		robots.erase(id)
	if local_robot == robot:
		local_robot = null


func blueprint_of(id: int) -> RobotBlueprint:
	var bp := RobotBlueprint.from_dict(_roster[id].get("blueprint")) if _roster.has(id) else null
	if bp == null or not bp.validate().is_empty():
		bp = Presets.all()[0]
	return bp


## Height of the blueprint origin above the floor when the robot stands on it.
static func standing_height(bp: RobotBlueprint) -> float:
	var lowest := INF
	for part in bp.parts:
		lowest = minf(lowest, (part.transform() * part.def().local_aabb()).position.y)
	return -lowest


func _choose_spawns(ids: Array[int]) -> Array:
	var points := arena.spawn_points()
	var chosen: Dictionary[int, int] = {}
	if is_teams() and _sides(ids).size() == 2:
		chosen = pick_team_points(points, _split_teams(ids), round_number)
	else:
		var order := pick_spread_points(points, ids.size(), round_number)
		for i in ids.size():
			chosen[ids[i]] = order[i]
	var out: Array = []
	var used: Dictionary[int, int] = {}
	for i in ids.size():
		var id := ids[i]
		var place := points[chosen[id]]
		# Only with more robots than points: stack them, physics sorts it out.
		var level: int = used.get(chosen[id], 0)
		used[chosen[id]] = level + 1
		place.origin.y += standing_height(blueprint_of(id)) + 0.1 + level * 4.0
		out.append([id, side_of(id) if is_teams() else i, place])
	return out


func _split_teams(ids: Array[int]) -> Array:
	var sides := _sides(ids)
	sides.sort()
	return sides.map(func(side: int) -> Array:
		return ids.filter(func(id: int) -> bool: return side_of(id) == side))


## Indices of `count` points, each as far as possible from those before it.
static func pick_spread_points(points: Array[Transform3D], count: int, offset: int) -> Array[int]:
	var out: Array[int] = []
	while out.size() < count:
		if out.size() % points.size() == 0:
			out.append(posmod(offset + out.size(), points.size()))
			continue
		var best := 0
		var best_distance := -1.0
		var lap := out.slice(out.size() - out.size() % points.size())
		for i in points.size():
			var nearest := INF
			for other in lap:
				nearest = minf(nearest, points[i].origin.distance_squared_to(points[other].origin))
			if nearest > best_distance and not lap.has(i):
				best = i
				best_distance = nearest
		out.append(best)
	return out


## The teams gather around the two points farthest apart, swapping ends every round.
static func pick_team_points(points: Array[Transform3D], teams: Array, round_no: int) -> Dictionary[int, int]:
	var ends: Array[int] = [0, 0]
	var farthest := -1.0
	for a in points.size():
		for b in range(a + 1, points.size()):
			var distance := points[a].origin.distance_squared_to(points[b].origin)
			if distance > farthest + 0.01:
				farthest = distance
				ends = [a, b]
	if round_no % 2 == 0:
		ends.reverse()
	var out: Dictionary[int, int] = {}
	var free: Array[int] = []
	free.assign(range(points.size()))
	for i in maxi(teams[0].size(), teams[1].size()):
		for side in 2:
			if i >= teams[side].size():
				continue
			if free.is_empty():
				free.assign(range(points.size()))
			var best := free[0]
			for index in free:
				if points[index].origin.distance_squared_to(points[ends[side]].origin) \
						< points[best].origin.distance_squared_to(points[ends[side]].origin):
					best = index
			free.erase(best)
			out[teams[side][i]] = best
	return out
