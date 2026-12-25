class_name MatchReplicator
extends Node
## Carries a match over the network. The host pushes rounds, states, snapshots and
## simulation events to every peer that has loaded; clients push their input.
## Everything except the loading handshake names its round (epoch), and packets of
## another round are dropped.

## Simulation signals of GameEvents. The position in the list is the id on the wire.
const RELIABLE_EVENTS: Array[StringName] = [
	&"projectile_spawned", &"projectile_ended", &"weapon_action", &"parts_destroyed",
	&"robot_destroyed", &"explosion", &"arena_event",
]
## Frequent and only cosmetic, so a lost one is not worth sending again.
const LOSSY_EVENTS: Array[StringName] = [&"shot", &"hit"]

const SNAPSHOT_TICKS := 2
## Payload limit per unreliable packet; leaves room for headers in a 1400 byte MTU.
const PACKET_BYTES := 1100
const INPUT_TIMEOUT := 0.4
const HELLO_INTERVAL := 0.5
const CLOSING_TIMEOUT_MS := 1000
const CHANNEL_SNAPSHOT := 1
const CHANNEL_INPUT := 2
const CHANNEL_LOSSY := 3

var game: Match
## Client only: seconds since the last snapshot. Counted in ticks, so a hitch of this machine is
## not mistaken for one of the network.
var silence := 0.0

## Who has loaded. Clients are told once they have loaded themselves.
var loaded: Array[int] = []

var _peers: Array[int] = []
var _reliable: Array = []
var _lossy: Array = []
var _spawns: Array = []
var _tick := 0
## Peer -> server_time of the last input, only while the robot may still be acting on it.
var _input_times: Dictionary[int, float] = {}
## Peer -> how far its count of ticks, sent with the input, was ahead of ours when the last one came.
var _leads: Dictionary[int, int] = {}
## Peers that have stopped sending because the match is closing.
var _closed: Dictionary[int, bool] = {}
var _acknowledged := false
var _hello_timer := 0.0


func _init() -> void:
	# After every robot has simulated, so the tick's events leave with the tick.
	process_physics_priority = 1000


func start() -> void:
	if game.is_host:
		for i in RELIABLE_EVENTS.size():
			GameEvents.connect(RELIABLE_EVENTS[i], _queue_reliable.bind(i))
		for i in LOSSY_EVENTS.size():
			GameEvents.connect(LOSSY_EVENTS[i], _queue_lossy.bind(i))
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)


func _physics_process(delta: float) -> void:
	if game.closing:
		return
	_tick += 1
	if game.is_host:
		_release_stale_inputs()
		flush()
		if _tick % SNAPSHOT_TICKS == 0 and not _peers.is_empty():
			_send_snapshots()
		return
	silence = silence + delta if _acknowledged and game.state != Match.State.LOADING else 0.0
	if _connected():
		if not _acknowledged:
			# Nobody should be fought while their machine is busy loading.
			if not game.loader.done:
				return
			_hello_timer -= delta
			if _hello_timer <= 0.0:
				_hello_timer = HELLO_INTERVAL
				_loaded.rpc_id(1)
		else:
			_send_input()


func _connected() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


# --- Host --------------------------------------------------------------------

func everyone_loaded(humans: Array[int]) -> bool:
	return humans.all(func(id: int) -> bool: return id == game.local_id or _peers.has(id))


## Tells everyone who is waiting whom they are waiting for.
func announce_loaded() -> void:
	if not game.is_host:
		return
	loaded = _peers.duplicate()
	if game.loader.done:
		loaded.append(game.local_id)
	for peer in _peers:
		_sync_loaded.rpc_id(peer, loaded)


func send_round(spawns: Array) -> void:
	_reliable.clear()
	_lossy.clear()
	_input_times.clear()
	_leads.clear()
	_spawns = spawns
	for peer in _peers:
		_begin_round.rpc_id(peer, game.epoch, game.round_number, game.server_time, spawns, {}, [])


func send_state(state: Match.State, seconds: float, info: Dictionary) -> void:
	flush()
	for peer in _peers:
		_set_state.rpc_id(peer, game.epoch, state, seconds, info)
		if state == Match.State.FIGHT:
			Net.be_patient(peer, false)


func send_scores(scores: Dictionary) -> void:
	for peer in _peers:
		_set_scores.rpc_id(peer, game.epoch, scores)


## Tells everyone to stop sending, and returns once they have or after a second.
func announce_closing() -> void:
	for peer in _peers:
		_closing.rpc_id(peer)
	var deadline := Time.get_ticks_msec() + CLOSING_TIMEOUT_MS
	while _peers.any(func(peer: int) -> bool: return not _closed.has(peer)) and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


@rpc("any_peer", "call_remote", "reliable")
func _confirm_closing() -> void:
	if game.is_host and game.closing and is_inside_tree():
		_closed[multiplayer.get_remote_sender_id()] = true


func flush() -> void:
	if not _reliable.is_empty():
		for peer in _peers:
			_events.rpc_id(peer, game.epoch, _reliable)
		_reliable = []
	if not _lossy.is_empty():
		for batch in split_by_size(_lossy, PACKET_BYTES):
			for peer in _peers:
				_lossy_events.rpc_id(peer, game.epoch, batch)
		_lossy = []


func _queue_reliable(...args: Array) -> void:
	_queue(_reliable, args)


func _queue_lossy(...args: Array) -> void:
	_queue(_lossy, args)


## The bound event id arrives as the last argument.
func _queue(queue: Array, args: Array) -> void:
	if not _peers.is_empty() and not game.closing:
		queue.append([args.pop_back(), args])


func _send_snapshots() -> void:
	var entries: Array = []
	for id in game.robots:
		entries.append([id, game.robots[id].get_snapshot()])
	for batch in split_by_size(entries, PACKET_BYTES):
		for peer in _peers:
			_snapshot.rpc_id(peer, game.epoch, game.server_time, game.arena.clock,
				game.state, game.time_left, _tick + _leads[peer] if _leads.has(peer) else 0, batch)


## Groups entries so that each group stays within `limit` bytes. An entry that is too
## big by itself travels alone.
static func split_by_size(entries: Array, limit: int) -> Array[Array]:
	var out: Array[Array] = []
	var room := 0
	for entry: Variant in entries:
		var size := var_to_bytes(entry).size()
		if out.is_empty() or size > room:
			out.append([])
			room = limit
		out[-1].append(entry)
		room -= size
	return out


func _release_stale_inputs() -> void:
	for id: int in _input_times.keys():
		if game.server_time - _input_times[id] > INPUT_TIMEOUT:
			_input_times.erase(id)
			if game.robots.has(id):
				game.robots[id].input.release()


func _on_peer_disconnected(peer: int) -> void:
	_peers.erase(peer)
	_input_times.erase(peer)
	_leads.erase(peer)


@rpc("any_peer", "call_remote", "reliable")
func _loaded() -> void:
	if not is_inside_tree():
		return
	var peer := Net.requester()
	if not game.is_host or game.closing or not game.human_ids().has(peer):
		return
	_welcome.rpc_id(peer)
	if _peers.has(peer):
		return
	flush()
	_peers.append(peer)
	announce_loaded()
	if game.round_number > 0:
		_catch_up(peer)


## For someone whose machine finished loading after the match had started.
func _catch_up(peer: int) -> void:
	var lost := {}
	var dead: Array[int] = []
	for id in game.robots:
		var indices := PackedInt32Array()
		for part in game.robots[id].parts:
			if not part.alive:
				indices.append(part.index)
		if not indices.is_empty():
			lost[id] = indices
		if not game.robots[id].alive:
			dead.append(id)
	_begin_round.rpc_id(peer, game.epoch, game.round_number, game.server_time, _spawns, lost, dead)
	var info := game.info.duplicate()
	info.scores = game.scores
	_set_state.rpc_id(peer, game.epoch, game.state, game.time_left, info)


@rpc("any_peer", "call_remote", "unreliable_ordered", CHANNEL_INPUT)
func _player_input(epoch: int, tick: int, data: Array) -> void:
	# Late packets still find this node while the screen is being changed.
	if game.is_host and is_inside_tree():
		accept_input(multiplayer.get_remote_sender_id(), epoch, data, tick)


func accept_input(peer: int, epoch: int, data: Array, tick := 0) -> void:
	if epoch != game.epoch or not game.robots.has(peer):
		return
	# The robots use it in our next tick. After the fight only the count still matters.
	_leads[peer] = tick - (_tick + 1)
	if game.state > Match.State.FIGHT:
		return
	if game.robots[peer].input.from_array(data):
		_input_times[peer] = game.server_time


# --- Client ------------------------------------------------------------------

func _send_input() -> void:
	var robot := game.local_robot
	if robot != null and robot.alive and game.state != Match.State.LOADING:
		_player_input.rpc_id(1, game.epoch, robot.prediction.tick, game.player.input.to_array())


@rpc("authority", "call_remote", "reliable")
func _welcome() -> void:
	_acknowledged = true


@rpc("authority", "call_remote", "reliable")
func _sync_loaded(ids: Array) -> void:
	loaded.assign(ids)


@rpc("authority", "call_remote", "reliable")
func _begin_round(epoch: int, number: int, time: float, spawns: Array, lost: Dictionary, dead: Array) -> void:
	if game.closing:
		return
	game.client_begin_round(epoch, number, time, spawns)
	for id: int in lost:
		if game.robots.has(id):
			game.robots[id].destroy_parts(lost[id])
	for id: int in dead:
		game.client_robot_destroyed(id, 0)


@rpc("authority", "call_remote", "reliable")
func _set_state(epoch: int, state: int, seconds: float, info: Dictionary) -> void:
	if epoch == game.epoch and not game.closing:
		game.client_set_state(state as Match.State, seconds, info)
		if state == Match.State.FIGHT:
			Net.be_patient(1, false)


@rpc("authority", "call_remote", "reliable")
func _set_scores(epoch: int, scores: Dictionary) -> void:
	if epoch == game.epoch and not game.closing:
		game.client_set_scores(scores)


@rpc("authority", "call_remote", "reliable")
func _closing() -> void:
	game.closing = true
	if is_inside_tree():
		_confirm_closing.rpc_id(1)


@rpc("authority", "call_remote", "unreliable_ordered", CHANNEL_SNAPSHOT)
func _snapshot(epoch: int, time: float, clock: float, state: int, time_left: float,
		answered_tick: int, entries: Array) -> void:
	silence = 0.0
	if epoch != game.epoch or game.closing:
		return
	game.server_time = time
	# Hazards are shown as late as the puppets, or a crusher would seem to miss what it hits.
	# Small errors are eased out so that they do not twitch.
	var drift := maxf(clock - Robot.INTERPOLATION_DELAY, 0.0) - game.arena.clock
	game.arena.clock += drift if absf(drift) > 0.25 else drift * 0.1
	if state == game.state and absf(time_left - game.time_left) > 0.1:
		game.time_left = time_left
	for entry: Array in entries:
		if game.robots.has(entry[0]):
			game.robots[entry[0]].apply_snapshot(entry[1], time, answered_tick)


@rpc("authority", "call_remote", "reliable")
func _events(epoch: int, events: Array) -> void:
	if epoch != game.epoch or game.closing:
		return
	for event: Array in events:
		var args: Array = event[1]
		var event_name := RELIABLE_EVENTS[event[0]]
		if event_name == &"parts_destroyed" and game.robots.has(args[0]):
			game.robots[args[0]].destroy_parts(args[1])
		elif event_name == &"robot_destroyed":
			game.client_robot_destroyed(args[0], args[1])
		GameEvents.callv(&"emit_signal", [event_name] + args)


@rpc("authority", "call_remote", "unreliable", CHANNEL_LOSSY)
func _lossy_events(epoch: int, events: Array) -> void:
	if epoch != game.epoch or game.closing:
		return
	for event: Array in events:
		var args: Array = event[1]
		if LOSSY_EVENTS[event[0]] == &"hit":
			args[3] += _lag(args[0])
		else:
			args[3] += _lag(args[0])
		GameEvents.callv(&"emit_signal", [LOSSY_EVENTS[event[0]]] + args)


## From where a robot was when the host last spoke of it to where it is shown, which is a little
## behind or, for the player's own, ahead. Keeps sparks on its armour and shots at its barrels.
func _lag(id: int) -> Vector3:
	var robot: Robot = game.robots.get(id)
	if robot == null or robot._frames.is_empty():
		return Vector3.ZERO
	return robot.global_position - robot._frames[-1].position
