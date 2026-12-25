extends SceneTree
## godot --headless --path . --script res://tests/match/compare.gd -- host.txt client.txt

const TOLERANCE := 0.6

var _failed := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var host: Dictionary = str_to_var(FileAccess.get_file_as_string(args[0]))
	var client: Dictionary = str_to_var(FileAccess.get_file_as_string(args[1]))
	_check("host finished %s" % host.problem, host.problem == "")
	_check("client finished %s" % client.problem, client.problem == "")
	print("     Net autoload in use: %s" % host.used_net_autoload)
	for part: String in ["first", "second"]:
		if part == "second" and host.used_net_autoload:
			continue
		if not host.has(part) or not client.has(part):
			_check(part + " match was played", false)
			continue
		for key: String in ["state", "round", "winner", "name", "scores", "epoch"]:
			_check("%s match: same %s (%s)" % [part, key, host[part][key]], host[part][key] == client[part][key])
		_check(part + " match: ended with a winner", host[part].state == 4 and host[part].winner != 0)
		_check(part + " match: same robots", host[part].robots.keys() == client[part].robots.keys())
		for id: int in host[part].robots:
			var ours: Array = host[part].robots[id]
			var theirs: Array = client[part].robots.get(id, [Vector3.INF, false])
			_check("%s match: robot %d within %.2f m, alive %s" % [part, id, ours[0].distance_to(theirs[0]), ours[1]],
				# A wreck is invisible, so nothing moves it to its last position.
				(ours[0].distance_to(theirs[0]) < TOLERANCE or not ours[1]) and ours[1] == theirs[1])
	var played: Array = host.states.filter(_not_loading)
	_check("same sequence of states, rounds, winners and scores (%d)" % played.size(),
		played.size() > 8 and played == client.states.filter(_not_loading))
	_check("client input drove its robot %.1f m on the host" % host.get("driven", 0.0), host.get("driven", 0.0) > 1.0)
	_check("rematch started from zero", client.get("rematch_round") == 1 and client.get("rematch_wins") == 0)
	for event: String in ["explosion", "arena_event", "robot_destroyed", "parts_destroyed"]:
		# The late client rightly misses what happened before it arrived.
		var missed := int(host.events.get(event, 0)) - int(client.events.get(event, 0))
		var allowed := 1 if not host.used_net_autoload and event.ends_with("destroyed") else 0
		_check("%s arrived %d of %d" % [event, client.events.get(event, 0), host.events.get(event, 0)],
			missed >= 0 and missed <= allowed)
	_check("shots arrived %d of %d" % [client.events.get("shot", 0), host.events.get("shot", 0)],
		client.events.get("shot", 0) >= host.events.get("shot", 0) * 0.8)
	if host.used_net_autoload:
		_check("client was told while the host was silent, and only then",
			client.get("early_notice") == false and client.get("noticed", false) and client.get("recovered", false))
	else:
		_check("late client saw the robot that was already dead", client.get("late_saw_dead", false))
	print("%d failed" % _failed)
	quit(1 if _failed > 0 else 0)


## Autoloads do not exist in a --script run, so Match cannot be named here.
func _not_loading(entry: Array) -> bool:
	return entry[0] != 0


func _check(what: String, passed: bool) -> void:
	print("%s %s" % ["ok  " if passed else "FAIL", what])
	_failed += int(not passed)
