extends Node3D
## Lets every preset fight every other one and prints who wins and with what.
##
##   godot --headless --fixed-fps 60 --path . res://tools/balance/balance.tscn -- [options]
##
## --fixed-fps 60 runs one normal 60 Hz physics tick per frame as fast as the machine can,
## so results match real play. Options, all as --name=value:
##   rounds      fights per pair, sides swapped every other one (2)
##   time        seconds until a fight is decided on remaining health (90)
##   stall       end early after this many seconds without damage (30)
##   difficulty  0 easy, 1 normal, 2 hard (2)
##   arena       arena id, or "all" to take turns (foundry)
##   only        comma-separated preset names; the pairs that involve one of them ("")
##   seed        number that makes a run repeatable (1)
##   verbose     1 prints every fight (0)

const DEFAULTS := {rounds = 2, time = 90.0, stall = 30.0, difficulty = 2, arena = "foundry", only = "", seed = 1, verbose = 0}
## Long enough for a hammer or flipper to land after it was triggered.
const SWING_MEMORY := 0.35
const DRAW_MARGIN := 0.02


class Tally:
	extends RefCounted
	var wins := 0
	var losses := 0
	var draws := 0
	var knockouts := 0
	var falls := 0
	var fights := 0
	var seconds := 0.0
	var dealt := 0.0
	var taken := 0.0
	var arena_damage := 0.0

	func score() -> float:
		return (wins + draws * 0.5) / maxf(fights, 1.0)


class WeaponTally:
	extends RefCounted
	var damage := 0.0
	var hits := 0
	## Seconds in fights, times the number mounted.
	var carried := 0.0


## One action of this tick (or a swing a moment ago) that a hit may belong to.
class Cause:
	extends RefCounted
	var robot_id: int
	var weapon: StringName
	var from: Vector3
	var to: Vector3
	## Hits this far away still belong to it.
	var slack := 0.0
	var expires := 0.0


var _options: Dictionary = DEFAULTS.duplicate()
var _presets: Array[RobotBlueprint] = []
var _queue: Array[Array] = []
var _fight := -1
var _stage: Node3D
var _arena: Arena
var _robots: Array[Robot] = []
var _brains: Array[BotBrain] = []
## Preset index by robot id.
var _who: Dictionary[int, int] = {}
var _clock := 0.0
var _last_damage := 0.0

var _tallies: Array[Tally] = []
## Wins of row over column, draws count half.
var _matrix: Array[PackedFloat32Array] = []
var _weapons: Dictionary[StringName, WeaponTally] = {}
var _lengths := PackedFloat32Array()
var _weapon_by_fx: Dictionary[StringName, StringName] = {}

var _hits: Array[Array] = []
var _causes: Array[Cause] = []
## Projectile id -> [owner id, weapon].
var _projectiles: Dictionary[int, Array] = {}
var _started_at := 0
var _ticks := 0
var _watched_ticks := -1
var _watched_at := 0


func _ready() -> void:
	process_physics_priority = -100
	set_physics_process(false)
	if not _read_options():
		get_tree().quit(2)
		return
	_presets = Presets.all()
	for i in _presets.size():
		_tallies.append(Tally.new())
		var row := PackedFloat32Array()
		row.resize(_presets.size())
		_matrix.append(row)
	for def in PartCatalog.by_category(PartDef.Category.WEAPON):
		_weapons[def.id] = WeaponTally.new()
		_weapon_by_fx[def.stats.fx] = def.id
	if not _fill_queue():
		get_tree().quit(2)
		return
	Net.config["mode"] = "ffa"
	_silence_presentation()
	GameEvents.hit.connect(_on_hit)
	GameEvents.shot.connect(_on_shot)
	GameEvents.projectile_spawned.connect(_on_projectile_spawned)
	GameEvents.projectile_ended.connect(_on_projectile_ended)
	GameEvents.weapon_action.connect(_on_weapon_action)
	print("%d fights, difficulty %d, up to %d s each" % [_queue.size(), _options.difficulty, _options.time])
	_started_at = Time.get_ticks_msec()
	_next_fight()


func _read_options() -> bool:
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=", true, 1)
		if pair.size() != 2 or not DEFAULTS.has(pair[0]):
			printerr("Unknown option %s. Options: %s, as --name=value" % [arg, ", ".join(DEFAULTS.keys())])
			return false
		var value: Variant = type_convert(pair[1], typeof(DEFAULTS[pair[0]]))
		_options[pair[0]] = value
	_options.rounds = maxi(_options.rounds, 1)
	_options.time = maxf(_options.time, 1.0)
	_options.difficulty = clampi(_options.difficulty, 0, 2)
	return true


func _fill_queue() -> bool:
	var only: Array[int] = []
	for wanted: String in (_options.only as String).split(",", false):
		var index := -1
		for i in _presets.size():
			if _presets[i].name.to_lower() == wanted.strip_edges().to_lower():
				index = i
		if index < 0:
			printerr("No preset called %s" % wanted)
			return false
		only.append(index)
	var arenas: Array[StringName] = []
	for info in Arena.list():
		if _options.arena == "all" or String(info.id) == _options.arena:
			arenas.append(info.id)
	if arenas.is_empty():
		printerr("No arena called %s" % _options.arena)
		return false
	for round_number: int in _options.rounds:
		for a in _presets.size():
			for b in range(a + 1, _presets.size()):
				if only.is_empty() or only.has(a) or only.has(b):
					var arena := arenas[(_queue.size() + round_number) % arenas.size()]
					_queue.append([a, b, arena] if round_number % 2 == 0 else [b, a, arena])
	return true


## Particles and sounds only cost time here.
func _silence_presentation() -> void:
	for info in GameEvents.get_signal_list():
		for connection in GameEvents.get_signal_connection_list(info.name):
			var listener := (connection.callable as Callable).get_object() as Node
			if listener != null and (listener == Fx or listener == Sfx or Fx.is_ancestor_of(listener) or Sfx.is_ancestor_of(listener)):
				GameEvents.disconnect(info.name, connection.callable)


## An error in the game code can stop a fight from starting. Give up instead of hanging.
func _process(_delta: float) -> void:
	if _ticks != _watched_ticks:
		_watched_ticks = _ticks
		_watched_at = Time.get_ticks_msec()
	elif _started_at > 0 and Time.get_ticks_msec() - _watched_at > 15000:
		printerr("Stuck in fight %d, see the errors above" % (_fight + 1))
		if not _lengths.is_empty():
			_report()
		get_tree().quit(3)
		set_process(false)


func _next_fight() -> void:
	set_physics_process(false)
	if is_instance_valid(_stage):
		_stage.queue_free()
		await get_tree().physics_frame
		await get_tree().process_frame
	_robots.clear()
	_brains.clear()
	_who.clear()
	_causes.clear()
	_hits.clear()
	_projectiles.clear()
	_fight += 1
	if _fight >= _queue.size():
		_report()
		get_tree().quit()
		return
	var pairing := _queue[_fight]
	_stage = Node3D.new()
	add_child(_stage)
	_arena = Arena.create(pairing[2])
	_arena.simulate = true
	_stage.add_child(_arena)
	var spawns := _arena.spawn_points()
	if spawns.size() < 2:
		push_warning("Arena %s has no spawn points" % pairing[2])
		for z: float in [18.0, -18.0]:
			var at := Vector3(0, 0, z)
			spawns.append(Transform3D(Basis.looking_at(-at), at))
	for side in 2:
		var bp := _presets[pairing[side]].duplicate_blueprint()
		var robot := Robot.create(bp, side + 1, bp.name, true)
		robot.team = side
		_stage.add_child(robot)
		_place(robot, spawns[side * spawns.size() / 2])
		robot.controls_enabled = true
		var fight_seed := hash([_options.seed, _fight, side])
		if &"rng" in robot.weapons:
			(robot.weapons.get(&"rng") as RandomNumberGenerator).seed = fight_seed
		var brain := BotBrain.new()
		brain.robot = robot
		brain.difficulty = _options.difficulty as BotBrain.Difficulty
		brain.rng.seed = fight_seed
		_stage.add_child(brain)
		_robots.append(robot)
		_brains.append(brain)
		_who[robot.robot_id] = pairing[side]
	seed(hash([_options.seed, _fight]))
	_clock = 0.0
	_last_damage = 0.0
	set_physics_process(true)


func _place(robot: Robot, at: Transform3D) -> void:
	if robot.has_method(&"place_on_ground"):
		robot.call(&"place_on_ground", at)
		return
	var lowest := 0.0
	for part in robot.parts:
		var pose := part.placement.transform()
		var stats := part.def.stats
		lowest = minf(lowest, (pose * part.def.local_aabb()).position.y)
		if part.def.category == PartDef.Category.MOBILITY:
			lowest = minf(lowest, pose.origin.y - float(stats.get("radius", stats.get("height", 0.0))))
	robot.global_transform = at.translated(Vector3.UP * (0.05 - lowest))
	robot.reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	_ticks += 1
	_settle_hits()
	if _is_over():
		_finish()
		return
	_clock += delta
	_arena.clock += delta
	for brain in _brains:
		brain.think(delta, _robots, _arena)


func _standing(index: int) -> bool:
	var robot := _robots[index]
	return is_instance_valid(robot) and robot.alive and robot.global_position.is_finite() \
		and robot.global_position.y > _arena.kill_height


func _is_over() -> bool:
	return not _standing(0) or not _standing(1) or _clock >= _options.time or _clock - _last_damage >= _options.stall


func _finish() -> void:
	set_physics_process(false)
	var pairing := _queue[_fight]
	var standing := [_standing(0), _standing(1)]
	var winner := -1
	var how := "time"
	if standing[0] != standing[1]:
		winner = 0 if standing[0] else 1
		var loser := _robots[1 - winner]
		var fell := is_instance_valid(loser) and loser.global_position.y <= _arena.kill_height
		how = "fall" if fell else "knockout"
		_tallies[pairing[winner]].knockouts += int(not fell)
		_tallies[pairing[1 - winner]].falls += int(fell)
	elif standing[0]:
		var lead := _robots[0].health_fraction() - _robots[1].health_fraction()
		if absf(lead) > DRAW_MARGIN:
			winner = 0 if lead > 0.0 else 1
		how = "time" if _clock >= _options.time else "stall"
	else:
		how = "both"
	for side in 2:
		var tally := _tallies[pairing[side]]
		tally.fights += 1
		tally.seconds += _clock
		tally.wins += int(winner == side)
		tally.losses += int(winner == 1 - side)
		tally.draws += int(winner < 0)
		_matrix[pairing[side]][pairing[1 - side]] += 1.0 if winner == side else (0.5 if winner < 0 else 0.0)
		for part in _presets[pairing[side]].parts:
			if _weapons.has(part.id):
				_weapons[part.id].carried += _clock
	_lengths.append(_clock)
	if _options.verbose:
		print("%3d/%d  %-12s vs %-12s  %-12s %-8s %5.1f s  %s" % [_fight + 1, _queue.size(), _presets[pairing[0]].name,
			_presets[pairing[1]].name, _presets[pairing[winner]].name if winner >= 0 else "draw", how, _clock, pairing[2]])
	_next_fight()


# --- which weapon did it ----------------------------------------------------------------------
# GameEvents.hit does not name the weapon, so hits wait until the end of the tick and go to the
# action of that robot that passed closest to them.

func _on_hit(target_id: int, _part: int, amount: float, pos: Vector3, source_id: int) -> void:
	_hits.append([target_id, amount, pos, source_id])


func _remember(robot_id: int, weapon: StringName, from: Vector3, to: Vector3, slack: float, seconds := 0.0) -> void:
	var cause := Cause.new()
	cause.robot_id = robot_id
	cause.weapon = weapon
	cause.from = from
	cause.to = to
	cause.slack = slack
	cause.expires = _clock + seconds
	_causes.append(cause)


func _on_shot(robot_id: int, _part: int, fx: StringName, from: Vector3, to: Vector3) -> void:
	var weapon: StringName = _weapon_by_fx.get(fx, &"")
	if weapon != &"":
		var is_cone := PartCatalog.get_def(weapon).kind() == &"cone"
		_remember(robot_id, weapon, from, to, 2.0 if is_cone else 0.1)


func _on_projectile_spawned(proj_id: int, owner_id: int, fx: StringName, _pos: Vector3, _vel: Vector3) -> void:
	_projectiles[proj_id] = [owner_id, _weapon_by_fx.get(fx, &"")]


func _on_projectile_ended(proj_id: int, pos: Vector3, _normal: Vector3) -> void:
	var known: Array = _projectiles.get(proj_id, [])
	_projectiles.erase(proj_id)
	if not known.is_empty() and known[1] != &"":
		_remember(known[0], known[1], pos, pos, float(PartCatalog.get_def(known[1]).stats.radius) + 0.5)


func _on_weapon_action(robot_id: int, part_index: int, action: StringName) -> void:
	if robot_id < 1 or robot_id > _robots.size() or not is_instance_valid(_robots[robot_id - 1]):
		return
	if action == &"flip" or action == &"swing":
		var part := _robots[robot_id - 1].parts[part_index]
		var at := _robots[robot_id - 1].global_transform * part.placement.transform().origin
		_remember(robot_id, part.def.id, at, at, 2.2, SWING_MEMORY)


func _settle_hits() -> void:
	for hit in _hits:
		var target_id: int = hit[0]
		var amount: float = hit[1]
		var source_id: int = hit[3]
		if not _who.has(target_id):
			continue
		_last_damage = _clock
		_tallies[_who[target_id]].taken += amount
		if not _who.has(source_id):
			_tallies[_who[target_id]].arena_damage += amount
			continue
		if source_id == target_id:
			continue
		_tallies[_who[source_id]].dealt += amount
		var weapon := _blame(source_id, hit[2])
		if weapon != &"":
			_weapons[weapon].damage += amount
			_weapons[weapon].hits += 1
	_hits.clear()
	_causes = _causes.filter(func(cause: Cause) -> bool: return cause.expires > _clock)


func _blame(source_id: int, pos: Vector3) -> StringName:
	var best: StringName = &""
	var best_miss := INF
	for cause in _causes:
		if cause.robot_id == source_id:
			var near := Geometry3D.get_closest_point_to_segment(pos, cause.from, cause.to)
			var miss := maxf(near.distance_to(pos) - cause.slack, 0.0)
			if miss < best_miss:
				best_miss = miss
				best = cause.weapon
	var robot := _robots[source_id - 1]
	if best_miss > 0.5 and is_instance_valid(robot):
		for part in robot.parts:
			if part.def.kind() in [&"saw", &"drum", &"ram"]:
				# Contact weapons fall off in the same tick now and then, so dead ones count too.
				var at := robot.global_transform * part.placement.transform().origin
				var miss := maxf(at.distance_to(pos) - 0.8, 0.0)
				if miss < best_miss:
					best_miss = miss
					best = part.def.id
	return best


# --- report -------------------------------------------------------------------------------------

func _report() -> void:
	var order := range(_presets.size())
	order = order.filter(func(i: int) -> bool: return _tallies[i].fights > 0)
	order.sort_custom(func(a: int, b: int) -> bool: return _tallies[a].score() > _tallies[b].score())
	print("\nROBOTS       score   W   L   D  KOs falls  avg s  dealt/fight taken/fight by arena")
	for i: int in order:
		var t := _tallies[i]
		print("%-12s %4d%% %3d %3d %3d %4d %5d %6.1f %12d %11d %8d" % [_presets[i].name, roundi(t.score() * 100.0), t.wins, t.losses,
			t.draws, t.knockouts, t.falls, t.seconds / t.fights, t.dealt / t.fights, t.taken / t.fights, t.arena_damage / t.fights])

	print("\nWINS of row against column, a draw is half")
	var header := "%-12s" % ""
	for j: int in order:
		header += "%6s" % _presets[j].name.left(5)
	print(header)
	for i: int in order:
		var line := "%-12s" % _presets[i].name
		for j: int in order:
			line += "%6s" % ("-" if i == j else String.num(_matrix[i][j], 1))
		print(line)

	var total := 0.0
	for weapon in _weapons:
		total += _weapons[weapon].damage
	var ids := _weapons.keys()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return _weapons[a].damage > _weapons[b].damage)
	print("\nWEAPONS          damage  share   hits  per second mounted  per second and 100 cost")
	for id: StringName in ids:
		var t := _weapons[id]
		var rate := t.damage / t.carried if t.carried > 0.0 else 0.0
		print("%-14s %8d %5.1f%% %6d %19.1f %24.1f" % [id, t.damage, 100.0 * t.damage / maxf(total, 1.0), t.hits, rate,
			rate * 100.0 / PartCatalog.get_def(id).cost])

	var sum := 0.0
	for seconds in _lengths:
		sum += seconds
	var sorted := _lengths.duplicate()
	sorted.sort()
	print("\nFIGHTS       %d, average %.1f s, median %.1f s, shortest %.1f s, longest %.1f s" % [_lengths.size(), sum / _lengths.size(),
		sorted[sorted.size() / 2], sorted[0], sorted[-1]])
	var wall := (Time.get_ticks_msec() - _started_at) / 1000.0
	print("Simulated %d s in %.1f s (%.0f times real time)" % [_ticks / Engine.physics_ticks_per_second, wall,
		_ticks / float(Engine.physics_ticks_per_second) / maxf(wall, 0.001)])
	if _ticks / float(Engine.physics_ticks_per_second) < wall * 1.2:
		print("Slow? Start it with --fixed-fps 60 so it does not wait for real time.")
