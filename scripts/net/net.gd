extends Node
## Autoload `Net`: sessions, LAN discovery and the lobby roster. The host is peer 1 and
## is the only machine that changes `players` and `config`; clients send requests.
## Single player uses the same code with an OfflineMultiplayerPeer.
##
## Joining uses SceneMultiplayer's authentication step: hello and answer are plain JSON
## bytes, so copies of different versions can still tell each other why they do not match,
## and nobody gets RPC access before the host has accepted them.

signal hosts_changed
## host_online() ends in one of these two.
signal hosted
signal host_failed(reason: String)
## The room code or the state of the internet connection changed.
signal online_changed
signal joined
signal join_failed(reason: String)
## Fires when an established session ends for a reason other than leave().
signal session_ended(reason: String)
signal players_changed
signal config_changed
## About once a second while others are connected. Ping changes do not fire players_changed.
signal pings_changed

enum State { OFFLINE, SOLO, OPENING, HOSTING, CONNECTING, JOINED, CLOSING }

const PORT := 24680
const DISCOVERY_PORT := 24681
const MAX_PLAYERS := 8
const PROTOCOL := 6

const DEFAULT_CONFIG := {arena = &"foundry", mode = "ffa", rounds = 2, time = 180}
const MAX_ROUNDS := 9
const MIN_TIME := 30
const MAX_TIME := 900
const JOIN_TIMEOUT := 8.0
## More sockets than players, so that a refused player still hears the reason.
const SPARE_CONNECTIONS := 8
const TIMEOUT_MIN_MS := 5000
const TIMEOUT_MAX_MS := 12000
## While a machine opens the match screen it may not answer at all for a while.
const LOADING_TIMEOUT_MIN_MS := 20000
const LOADING_TIMEOUT_MAX_MS := 25000
const MAX_BLUEPRINT_BYTES := 32768
const MAX_ANNOUNCE_BYTES := 512
const MAX_LISTED_HOSTS := 32
const MAX_REQUESTS_PER_SECOND := 30
const ANNOUNCE_INTERVAL := 1.0
const HOST_EXPIRY_MS := 4500
## The game's first name, kept so that older versions are still recognised and told apart.
const MAGIC := "RobotGameLAN "

## id -> {name: String, blueprint: Dictionary, ready: bool, team: int, bot: bool, difficulty: int, ping: int}
## Humans use their peer id (host is 1). Bots use -1, -2, ...
var players: Dictionary[int, Dictionary] = {}
## arena: id, mode: "ffa" or "teams", rounds: rounds needed to win, time: seconds per round
var config: Dictionary = DEFAULT_CONFIG.duplicate()
## Found on the LAN: [{name: String, ip: String, port: int, players: int, max_players: int, in_match: bool, compatible: bool}]
var hosts: Array[Dictionary] = []
## Why the last host() or join() failed or the last session ended. Cleared by a new attempt.
var last_error := ""
## True between start_match() and return_to_lobby().
var in_match := false
## The port a hosted session listens on.
var session_port := PORT
## The port the lobby hosts on. Tests change it so that they can run beside a game.
var host_port := PORT

var _state := State.OFFLINE
var _protocol := PROTOCOL
## The second and third port let several copies on one PC listen at once.
var _discovery_ports: Array[int] = [DISCOVERY_PORT, DISCOVERY_PORT + 1, DISCOVERY_PORT + 2]
var _enet: ENetMultiplayerPeer
## Accepted peers that have not finished connecting: id -> {name, blueprint}
var _pending: Dictionary[int, Dictionary] = {}
## id -> [window start in ms, requests in it]
var _request_counts: Dictionary[int, Array] = {}
## Set while this machine hosts for, or joins through, the internet.
var _online_host: OnlineHost
var _online_guest: OnlineGuest
## Routers that are still being asked to close a port again.
var _closing_ports: Array[PortOpener] = []
var _join_timer := 0.0
var _join_target := ""
var _join_port := PORT
var _resolve_id := IP.RESOLVER_INVALID_ID
var _last_heard_ms := 0
var _ping_timer := 0.0

var _session_key := ""
var _senders: Array[PacketPeerUDP] = []
## Parallel to _senders: the broadcast addresses each one sends to.
var _sender_targets: Array[PackedStringArray] = []
var _announce_timer := 0.0
var _adapter_timer := 0.0
var _discovering := false
var _listener: PacketPeerUDP
var _listen_retry := 0.0
## session key -> {info: Dictionary, seen: Dictionary[ip -> ms], ip: String}
var _found: Dictionary[String, Dictionary] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	var api := multiplayer as SceneMultiplayer
	api.peer_authenticating.connect(_on_peer_authenticating)
	api.peer_authentication_failed.connect(_on_authentication_failed)


func _exit_tree() -> void:
	leave()
	stop_discovery()
	for opener in _closing_ports:
		opener.finish()
	_closing_ports.clear()


func _process(delta: float) -> void:
	if _online_host != null:
		_online_host.poll(delta, in_match)
	for opener: PortOpener in _closing_ports.duplicate():
		if opener.is_finished():
			opener.finish()
			_closing_ports.erase(opener)
	if _state == State.OPENING:
		if _online_host.is_port_known():
			_open_online_room()
	elif _state == State.CONNECTING:
		_poll_join(delta)
	elif _state == State.HOSTING:
		_poll_host(delta)
	if _discovering:
		_poll_discovery(delta)


func is_active() -> bool:
	return not players.is_empty()


func is_solo() -> bool:
	return _state == State.SOLO


## True for the machine that owns the roster: a LAN host or a solo session.
func is_host() -> bool:
	return _state == State.HOSTING or _state == State.SOLO


func is_connecting() -> bool:
	return _state == State.CONNECTING


## True between host_online() and its result.
func is_opening() -> bool:
	return _state == State.OPENING


## The code friends type to join over the internet, or "" in any other session.
func room_code() -> String:
	return RoomCode.pretty(_online_host.code.text) if _online_host != null and _online_host.code != null else ""


## Only means something while room_code() is not "".
func online_status() -> OnlineHost.Status:
	return _online_host.status if _online_host != null else OnlineHost.Status.STARTING


func local_id() -> int:
	return multiplayer.get_unique_id()


## On failure `last_error` holds a message for the player.
func host(port := PORT) -> Error:
	leave()
	last_error = ""
	return _open_room(port)


## Hosts on the LAN and for everyone who knows room_code(). Ends in `hosted` or `host_failed`.
func host_online(port := PORT) -> void:
	leave()
	last_error = ""
	_state = State.OPENING
	session_port = port
	_online_host = OnlineHost.new(port, _plain_addresses())
	_online_host.changed.connect(online_changed.emit)
	if _online_host.start() != OK:
		_fail_hosting.call_deferred(_port_taken(port))


func _open_online_room() -> void:
	if _open_room(session_port) != OK:
		_fail_hosting(last_error)
		return
	_online_host.serve(_enet.host)
	hosted.emit()
	online_changed.emit()


func _fail_hosting(reason: String) -> void:
	if _state == State.OPENING:
		leave()
		last_error = reason
		host_failed.emit(reason)


func _port_taken(port: int) -> String:
	return ("Could not open port %d. Another program is using it, most likely "
		+ "a second copy of the game that is already hosting.") % port


func _open_room(port: int) -> Error:
	var enet := ENetMultiplayerPeer.new()
	enet.set_bind_ip("0.0.0.0")
	var error := enet.create_server(port, MAX_PLAYERS - 1 + SPARE_CONNECTIONS)
	if error != OK:
		last_error = _port_taken(port)
		return error
	_enet = enet
	_open_multiplayer()
	_state = State.HOSTING
	session_port = port
	players[1] = _make_entry(_local_name(), _local_blueprint(), 0)
	players[1].ready = true
	_session_key = Crypto.new().generate_random_bytes(8).hex_encode()
	_announce_timer = 0.0
	_adapter_timer = 0.0
	_ping_timer = 0.0
	players_changed.emit()
	config_changed.emit()
	return OK


## Ends in `joined` or `join_failed`. Accepts an address, a computer name, or either with ":port".
func join(ip: String, port := PORT) -> Error:
	leave()
	last_error = ""
	var target := ip.strip_edges()
	if target.count(":") == 1:
		var port_text := target.get_slice(":", 1)
		target = target.get_slice(":", 0)
		port = port_text.to_int() if port_text.is_valid_int() else 0
	_state = State.CONNECTING
	if target == "" or target.length() > 253 or port < 1 or port > 65535:
		_fail_join("\"%s\" is not a valid address. It should look like 192.168.1.20." % ip.strip_edges().left(60))
		return ERR_INVALID_PARAMETER
	_join_target = target
	_join_port = port
	_join_timer = JOIN_TIMEOUT
	if target.is_valid_ip_address():
		return _connect_to(target)
	_resolve_id = IP.resolve_hostname_queue_item(target, IP.TYPE_IPV4)
	if _resolve_id == IP.RESOLVER_INVALID_ID:
		_fail_join("Could not look up \"%s\"." % target)
		return ERR_CANT_RESOLVE
	return OK


## Joins a game on the internet. Ends in `joined` or `join_failed`.
func join_code(typed: String) -> void:
	leave()
	last_error = ""
	_state = State.CONNECTING
	var code := RoomCode.clean(typed)
	if code == "":
		_fail_join("\"%s\" is not a room code. It has %d letters and digits, like %s."
			% [typed.strip_edges().left(20), RoomCode.LENGTH, "K7QM-4XBD"])
		return
	_online_guest = OnlineGuest.new(code, _plain_addresses())
	_online_guest.try_address.connect(_try_online_address)
	_online_guest.failed.connect(_fail_join)
	if _online_guest.start() != OK:
		_fail_join("Could not open a connection to the internet.")


## Also cancels a join or host_online() that has not finished.
func leave() -> void:
	_state = State.OFFLINE
	if _online_host != null:
		var opener := _online_host.close()
		if opener != null:
			_closing_ports.append(opener)
		_online_host = null
	_end_online_search()
	_stop_announcing()
	if _resolve_id != IP.RESOLVER_INVALID_ID:
		IP.erase_resolve_item(_resolve_id)
		_resolve_id = IP.RESOLVER_INVALID_ID
	_drop_connection()
	(multiplayer as SceneMultiplayer).auth_callback = Callable()
	players.clear()
	_pending.clear()
	_request_counts.clear()
	config = DEFAULT_CONFIG.duplicate()
	in_match = false


## Starts an offline session with the local player in it. Add bots, then start_match().
func start_solo() -> void:
	leave()
	last_error = ""
	_state = State.SOLO
	players[1] = _make_entry(_local_name(), _local_blueprint(), 0)
	players[1].ready = true
	players_changed.emit()
	config_changed.emit()


## Requests from any machine, for its own player.
func set_ready(ready_now: bool) -> void:
	if _is_client():
		_request_ready.rpc_id(1, ready_now)
	else:
		_apply_ready(1, ready_now)


func set_blueprint(bp: RobotBlueprint) -> void:
	if _is_client():
		_request_blueprint.rpc_id(1, _pack(bp.to_dict()))
	else:
		_apply_blueprint(1, bp)


func set_team(team: int) -> void:
	if _is_client():
		_request_team.rpc_id(1, team)
	else:
		set_player_team(1, team)


## Host only. Unknown keys and values that make no sense are ignored, numbers are clamped.
func set_config(key: String, new_value: Variant) -> void:
	if _is_client():
		return
	var changed := config.duplicate()
	changed[key] = new_value
	changed = _clean_config(changed)
	if changed == config:
		return
	config = changed
	config_changed.emit()
	if _state == State.HOSTING:
		_sync_config.rpc(config)


## Host only. Returns the bot's id, or 0 when there is no room or the robot is not legal.
func add_bot(bp: RobotBlueprint, difficulty: int) -> int:
	if _is_client() or players.size() + _pending.size() >= MAX_PLAYERS or not bp.validate().is_empty():
		return 0
	var id := -1
	while players.has(id):
		id -= 1
	var entry := _make_entry(bp.name, bp, _smaller_team())
	entry.ready = true
	entry.bot = true
	entry.difficulty = clampi(difficulty, 0, 2)
	players[id] = entry
	_publish(id)
	return id


## Host only: change a bot that is already in the room.
func set_bot(id: int, bp: RobotBlueprint, difficulty: int) -> void:
	if _is_client() or not players.has(id) or not players[id].bot or not bp.validate().is_empty():
		return
	var entry := players[id]
	entry.name = _unique_name(bp.name, id)
	entry.blueprint = bp.to_dict()
	entry.difficulty = clampi(difficulty, 0, 2)
	_publish(id)


## Host only: put anyone on team 0 or 1.
func set_player_team(id: int, team: int) -> void:
	if _is_client() or not players.has(id) or in_match:
		return
	players[id].team = clampi(team, 0, 1)
	_publish(id)


## Host only: removes a bot or kicks a player.
func remove_player(id: int) -> void:
	if _is_client() or id == 1 or not players.has(id):
		return
	if players[id].bot:
		_erase_player(id)
	else:
		_kick(id, "The host removed you from the game.")


## "" when the match may start, otherwise the reason it cannot.
func start_blocker() -> String:
	if _is_client() or _state == State.CLOSING:
		return "Only the host can start the match"
	if in_match:
		return "A match is already running"
	if players.size() < 2:
		return "Add a bot to fight" if _state == State.SOLO else "Add a bot or wait for a friend to join"
	if config.mode == "teams":
		var sizes := [0, 0]
		for id in players:
			sizes[players[id].team] += 1
		if sizes.has(0):
			return "Both teams need at least one robot"
	var waiting := PackedStringArray()
	for id in players:
		if not players[id].ready:
			waiting.append(players[id].name)
	if waiting.size() > 2:
		return "Waiting for %d players to be ready" % waiting.size()
	return "" if waiting.is_empty() else "Waiting for %s to be ready" % " and ".join(waiting)


## Sends every machine to the match screen.
func start_match() -> void:
	if _is_client():
		return
	in_match = true
	if _state == State.HOSTING:
		for id in multiplayer.get_peers():
			be_patient(id, true)
		_enter_match.rpc()
	_change_screen(&"match")


## How long a silent peer is kept: longer while it may be loading the match.
func be_patient(id: int, loading: bool) -> void:
	var peer := _enet.get_peer(id) if _enet != null and multiplayer.get_peers().has(id) else null
	if peer != null:
		peer.set_timeout(0, LOADING_TIMEOUT_MIN_MS if loading else TIMEOUT_MIN_MS,
			LOADING_TIMEOUT_MAX_MS if loading else TIMEOUT_MAX_MS)


## Sends every machine back to the lobby after a match. Players must get ready again.
func return_to_lobby() -> void:
	if _is_client():
		return
	in_match = false
	for id in players:
		if id > 1 and players[id].ready:
			players[id].ready = false
			_publish(id)
	if _state == State.HOSTING:
		_enter_lobby.rpc()
	_change_screen(&"lobby")


# Overridden by tests, which run several of these nodes in one process.

func _change_screen(screen: StringName) -> void:
	App.goto(screen)


func _local_name() -> String:
	return RobotBlueprint.clean_name(Settings.value("player_name"))


func _local_blueprint() -> RobotBlueprint:
	return Garage.selected()


# --- Shared helpers ---

func _is_client() -> bool:
	return _state == State.JOINED or _state == State.CONNECTING


func _open_multiplayer() -> void:
	var api := multiplayer as SceneMultiplayer
	api.auth_callback = _on_auth_data
	api.auth_timeout = JOIN_TIMEOUT
	# Clients only ever talk to the host.
	api.server_relay = false
	api.multiplayer_peer = _enet


static func _pack(data: Dictionary) -> PackedByteArray:
	return JSON.stringify(data).to_utf8_buffer()


## Null for anything that is not a JSON object within the limit.
static func _unpack(bytes: PackedByteArray, limit: int) -> Variant:
	if bytes.is_empty() or bytes.size() > limit or bytes[0] != 0x7b:
		return null
	var json := JSON.new()
	return json.data if json.parse(bytes.get_string_from_utf8()) == OK and json.data is Dictionary else null


static func _get_string(data: Dictionary, key: String, limit: int) -> String:
	var raw: Variant = data.get(key)
	return (raw as String).left(limit).strip_escapes() if raw is String else ""


static func _get_int(data: Dictionary, key: String, fallback: int) -> int:
	var raw: Variant = data.get(key)
	if raw is int:
		return raw
	return int(raw) if raw is float and absf(raw) < 1e9 else fallback


static func _legal_blueprint(data: Variant) -> RobotBlueprint:
	var bp := RobotBlueprint.from_dict(data)
	return bp if bp != null and bp.validate().is_empty() else null


func _make_entry(player_name: String, bp: RobotBlueprint, team: int) -> Dictionary:
	return {name = _unique_name(player_name, 0), blueprint = bp.to_dict(), ready = false, team = team,
		bot = false, difficulty = 0, ping = 0}


## `own_id` may keep the name it already has.
func _unique_name(raw: String, own_id: int) -> String:
	var base := RobotBlueprint.clean_name(raw)
	var taken := PackedStringArray()
	for id in players:
		if id != own_id:
			taken.append((players[id].name as String).to_lower())
	var candidate := base
	var number := 2
	while taken.has(candidate.to_lower()):
		var suffix := " %d" % number
		candidate = base.left(RobotBlueprint.NAME_LENGTH - suffix.length()) + suffix
		number += 1
	return candidate


func _smaller_team() -> int:
	var balance := 0
	for id in players:
		balance += 1 if players[id].team == 0 else -1
	return 1 if balance > 0 else 0


## Keeps the current value for every entry that is missing or makes no sense.
func _clean_config(data: Dictionary) -> Dictionary:
	var out := config.duplicate()
	var wanted: Variant = data.get("arena")
	if wanted is String or wanted is StringName:
		for arena in Arena.list():
			if String(arena.id) == String(wanted):
				out.arena = arena.id
	if data.get("mode") is String and data.mode in ["ffa", "teams"]:
		out.mode = data.mode
	out.rounds = clampi(_get_int(data, "rounds", out.rounds), 1, MAX_ROUNDS)
	out.time = clampi(_get_int(data, "time", out.time), MIN_TIME, MAX_TIME)
	return out


# --- Host ---

func _poll_host(delta: float) -> void:
	_announce_timer -= delta
	_adapter_timer -= delta
	if _adapter_timer <= 0.0:
		_adapter_timer = 10.0
		_open_senders()
	if _announce_timer <= 0.0:
		_announce_timer = ANNOUNCE_INTERVAL
		_announce()
	_ping_timer -= delta
	if _ping_timer <= 0.0:
		_ping_timer = 1.0
		var pings: Dictionary = {}
		for id in players:
			var peer := _enet.get_peer(id) if id > 1 and multiplayer.get_peers().has(id) else null
			if peer != null:
				players[id].ping = roundi(peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))
				pings[id] = players[id].ping
		if not pings.is_empty():
			_sync_pings.rpc(pings)
			pings_changed.emit()


## Tells every client about one player.
func _publish(id: int) -> void:
	if _state == State.HOSTING:
		_sync_player.rpc(id, players[id])
	players_changed.emit()


func _erase_player(id: int) -> void:
	_request_counts.erase(id)
	if players.erase(id):
		if _state == State.HOSTING:
			_sync_removed.rpc(id)
		players_changed.emit()


func _kick(id: int, reason: String) -> void:
	_goodbye.rpc_id(id, reason)
	_disconnect_after_sending(id)
	_erase_player(id)


## A plain disconnect would drop the reason that is still queued.
func _disconnect_after_sending(id: int) -> void:
	var peer := _enet.get_peer(id)
	if peer != null:
		peer.peer_disconnect_later()


func _refusal(hello: Variant) -> String:
	if not hello is Dictionary:
		return "The host could not read the request to join."
	var version := _get_int(hello, "protocol", -1)
	if version != _protocol:
		return ("The host runs %s version of the game (theirs %d, yours %d). "
			+ "Everyone needs the same build.") % ["a newer" if version < _protocol else "an older", _protocol, version]
	if in_match:
		return "A match is running. Try again when it is over."
	if players.size() + _pending.size() >= MAX_PLAYERS:
		return "The game is full."
	if _legal_blueprint((hello as Dictionary).get("blueprint")) == null:
		return "The host did not accept your robot. Pick another one and try again."
	return ""


func _on_auth_data(id: int, bytes: PackedByteArray) -> void:
	if _state == State.HOSTING:
		if _pending.has(id):
			return
		var hello: Variant = _unpack(bytes, MAX_BLUEPRINT_BYTES)
		var reason := _refusal(hello)
		var api := multiplayer as SceneMultiplayer
		api.send_auth(id, _pack({ok = reason == "", reason = reason}))
		if reason == "":
			_pending[id] = {name = _get_string(hello, "name", 64), blueprint = _legal_blueprint(hello.blueprint)}
			api.complete_auth(id)
		else:
			_disconnect_after_sending(id)
	elif _state == State.CONNECTING:
		var answer: Variant = _unpack(bytes, 2048)
		if answer is Dictionary and typeof(answer.get("ok")) == TYPE_BOOL and answer.ok:
			(multiplayer as SceneMultiplayer).complete_auth(id)
		else:
			var reason := _get_string(answer, "reason", 200) if answer is Dictionary else ""
			_fail_join(reason if reason != "" else "The host refused the connection.")


func _on_peer_connected(id: int) -> void:
	be_patient(id, false)
	if _enet != null and _enet.get_peer(id) != null:
		# ENet throws unreliable packets away when the ping wavers, as it does on Wi-Fi. A match needs
		# far too little bandwidth for that to help.
		_enet.get_peer(id).throttle_configure(5000, ENetPacketPeer.PACKET_THROTTLE_SCALE, 0)
	if _state != State.HOSTING:
		return
	var accepted: Dictionary = _pending.get(id, {})
	_pending.erase(id)
	if accepted.is_empty() or in_match:
		_goodbye.rpc_id(id, "A match is running. Try again when it is over.")
		_disconnect_after_sending(id)
		return
	var entry := _make_entry(accepted.name, accepted.blueprint, _smaller_team())
	_sync_config.rpc_id(id, config)
	for other in players:
		_sync_player.rpc_id(id, other, players[other])
	players[id] = entry
	_publish(id)
	_welcome.rpc_id(id)


func _on_peer_disconnected(id: int) -> void:
	if _state == State.HOSTING:
		_pending.erase(id)
		_erase_player(id)


func _on_authentication_failed(id: int) -> void:
	if _state == State.HOSTING:
		_pending.erase(id)
	elif _state == State.CONNECTING:
		_fail_join("The host closed the connection.")


## The id of the player who sent the request (RPC) being handled, or 0 when it must be ignored.
## Counts them, and throws out whoever sends far too many.
func requester() -> int:
	var id := multiplayer.get_remote_sender_id()
	if _state != State.HOSTING or not players.has(id):
		return 0
	var now := Time.get_ticks_msec()
	var count: Array = _request_counts.get_or_add(id, [now, 0])
	if now - int(count[0]) > 1000:
		count[0] = now
		count[1] = 0
	count[1] = int(count[1]) + 1
	if count[1] > MAX_REQUESTS_PER_SECOND:
		_kick(id, "Too many requests.")
		return 0
	return id


func _apply_ready(id: int, ready_now: bool) -> void:
	if in_match or not players.has(id) or players[id].ready == ready_now:
		return
	players[id].ready = ready_now
	_publish(id)


func _apply_blueprint(id: int, bp: RobotBlueprint) -> void:
	if in_match or not players.has(id) or not bp.validate().is_empty():
		return
	players[id].blueprint = bp.to_dict()
	_publish(id)


@rpc("any_peer", "call_remote", "reliable")
func _request_ready(ready_now: Variant) -> void:
	var id := requester()
	if id != 0 and ready_now is bool:
		_apply_ready(id, ready_now)


@rpc("any_peer", "call_remote", "reliable")
func _request_blueprint(bytes: Variant) -> void:
	var id := requester()
	if id == 0 or not bytes is PackedByteArray:
		return
	var bp := _legal_blueprint(_unpack(bytes, MAX_BLUEPRINT_BYTES))
	if bp != null:
		_apply_blueprint(id, bp)


@rpc("any_peer", "call_remote", "reliable")
func _request_team(team: Variant) -> void:
	var id := requester()
	if id != 0 and team is int:
		set_player_team(id, team)


# --- Client ---

func _connect_to(ip: String) -> Error:
	var enet := ENetMultiplayerPeer.new()
	var error := enet.create_client(ip, _join_port)
	if error != OK:
		_fail_join("Could not open a connection to %s." % _join_target)
		return error
	_enet = enet
	_open_multiplayer()
	return OK


func _try_online_address(address: Array, local_port: int) -> void:
	_drop_connection()
	var enet := ENetMultiplayerPeer.new()
	# On failure the search goes on to the next address by itself.
	if enet.create_client(address[0], address[1], 0, 0, 0, local_port) == OK:
		_enet = enet
		_open_multiplayer()


func _drop_connection() -> void:
	if _enet != null:
		_enet.close()
		_enet = null
	if not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


## The search keeps running until the host has let this player in, or not.
func _end_online_search() -> void:
	if _online_guest != null:
		_online_guest.close()
		_online_guest = null


func _plain_addresses() -> PackedStringArray:
	var out := PackedStringArray()
	for entry in local_addresses():
		out.append(entry.ip)
	return out


func _poll_join(delta: float) -> void:
	if _online_guest != null:
		_online_guest.poll(delta)
		return
	_join_timer -= delta
	if _resolve_id != IP.RESOLVER_INVALID_ID:
		var status := IP.get_resolve_item_status(_resolve_id)
		if status == IP.RESOLVER_STATUS_DONE or status == IP.RESOLVER_STATUS_ERROR:
			var ip := IP.get_resolve_item_address(_resolve_id) if status == IP.RESOLVER_STATUS_DONE else ""
			IP.erase_resolve_item(_resolve_id)
			_resolve_id = IP.RESOLVER_INVALID_ID
			if ip == "":
				_fail_join("No computer called \"%s\" was found. Try its IP address." % _join_target)
			else:
				_connect_to(ip)
			return
	if _join_timer <= 0.0:
		_on_connection_failed()


func _on_peer_authenticating(id: int) -> void:
	if _state == State.CONNECTING and id == 1:
		if _online_guest != null:
			# This address works. From here on JOIN_TIMEOUT applies.
			_end_online_search()
			_join_target = "the host"
			_join_timer = JOIN_TIMEOUT
		(multiplayer as SceneMultiplayer).send_auth(1, _pack({protocol = _protocol, name = _local_name(),
			blueprint = _local_blueprint().to_dict()}))


func _on_connection_failed() -> void:
	if _online_guest != null:
		return
	_fail_join(("No answer from %s. Check the address, that the game is being hosted, and that "
		+ "Windows Firewall allows Last Bot Running on the host's PC.") % _join_target)


func _on_server_disconnected() -> void:
	if _state == State.CONNECTING:
		_fail_join("The host closed the connection.")
	elif _state == State.JOINED:
		# The host is heard at least once a second, so a long silence means a lost connection.
		var silent := Time.get_ticks_msec() - _last_heard_ms > 4000
		_end_session("Lost the connection to the host." if silent else "The host closed the game.")


## Closing is deferred because these are mostly reached while the peer is being polled.
func _fail_join(reason: String) -> void:
	if _state == State.CONNECTING:
		_state = State.CLOSING
		_close.call_deferred(reason, join_failed)


func _end_session(reason: String) -> void:
	if _state == State.JOINED:
		_state = State.CLOSING
		_close.call_deferred(reason, session_ended)


func _close(reason: String, notify: Signal) -> void:
	if _state != State.CLOSING:
		return
	leave()
	last_error = reason
	notify.emit(reason)


func _from_host() -> bool:
	_last_heard_ms = Time.get_ticks_msec()
	return _is_client()


@rpc("authority", "call_remote", "reliable")
func _sync_config(new_config: Dictionary) -> void:
	if _from_host():
		config = _clean_config(new_config)
		if _state == State.JOINED:
			config_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _sync_player(id: int, data: Dictionary) -> void:
	if not _from_host():
		return
	var bp := _legal_blueprint(data.get("blueprint"))
	if bp == null or (players.size() >= MAX_PLAYERS and not players.has(id)):
		var reason := "The host sent a robot this copy does not understand. Everyone needs the same build."
		_fail_join(reason)
		_end_session(reason)
		return
	players[id] = {name = RobotBlueprint.clean_name(_get_string(data, "name", 64)), blueprint = bp.to_dict(),
		ready = data.get("ready") == true, team = clampi(_get_int(data, "team", 0), 0, 1), bot = data.get("bot") == true,
		difficulty = clampi(_get_int(data, "difficulty", 0), 0, 2), ping = _get_int(data, "ping", 0)}
	if _state == State.JOINED:
		players_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _sync_removed(id: int) -> void:
	if _from_host() and players.erase(id) and _state == State.JOINED:
		players_changed.emit()


@rpc("authority", "call_remote", "unreliable")
func _sync_pings(pings: Dictionary) -> void:
	if _from_host():
		for id in players:
			if pings.get(id) is int:
				players[id].ping = pings[id]
		pings_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _welcome() -> void:
	if _from_host() and _state == State.CONNECTING and players.has(local_id()):
		_state = State.JOINED
		joined.emit()
		players_changed.emit()
		config_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _goodbye(reason: String) -> void:
	if _from_host():
		var text := reason.left(200).strip_escapes()
		_fail_join(text)
		_end_session(text)


@rpc("authority", "call_remote", "reliable")
func _enter_match() -> void:
	if _from_host() and _state == State.JOINED:
		in_match = true
		be_patient(1, true)
		_change_screen(&"match")


@rpc("authority", "call_remote", "reliable")
func _enter_lobby() -> void:
	if _from_host() and _state == State.JOINED:
		in_match = false
		_change_screen(&"lobby")


# --- LAN discovery ---

## Finds games until stop_discovery(). Results are in `hosts`.
func start_discovery() -> void:
	stop_discovery()
	_discovering = true
	_listen_retry = 0.0
	_poll_discovery(0.0)


func stop_discovery() -> void:
	_discovering = false
	if _listener != null:
		_listener.close()
		_listener = null
	_found.clear()
	hosts.clear()


## False when no discovery port was free, so only typing an address works.
func can_discover() -> bool:
	return _listener != null


## This PC's IPv4 addresses, likeliest first: [{ip: String, adapter: String, virtual: bool}]
func local_addresses() -> Array[Dictionary]:
	const VIRTUAL_NAMES := ["virtual", "vethernet", "hyper-v", "vmware", "vbox", "docker", "wsl", "tap", "tun",
		"vpn", "wireguard", "tailscale", "zerotier", "hamachi", "radmin", "loopback"]
	var out: Array[Dictionary] = []
	for adapter in IP.get_local_interfaces():
		var label := String(adapter.friendly if adapter.friendly != "" else adapter.name)
		var virtual := VIRTUAL_NAMES.any(func(word: String) -> bool: return label.to_lower().contains(word))
		for ip: String in adapter.addresses:
			if ip.contains(".") and not ip.contains(":") and not ip.begins_with("127.") and not ip.begins_with("169.254."):
				out.append({ip = ip, adapter = label, virtual = virtual})
	var real := out.filter(func(entry: Dictionary) -> bool: return not entry.virtual)
	return real + out.filter(func(entry: Dictionary) -> bool: return entry.virtual)


## One socket per adapter. Windows sends 255.255.255.255 only through the adapter with the
## best metric, often a VPN or Hyper-V one, unless the socket is bound to an adapter's address.
## Godot does not report netmasks, so the subnet broadcast assumes /24; the bound socket
## covers other sizes.
func _open_senders() -> void:
	_stop_announcing()
	_add_sender("0.0.0.0", ["127.0.0.1", "255.255.255.255"])
	for entry in local_addresses():
		var ip: String = entry.ip
		_add_sender(ip, [ip.get_basename() + ".255", "255.255.255.255"])


func _add_sender(bind_ip: String, targets: PackedStringArray) -> void:
	var socket := PacketPeerUDP.new()
	socket.set_broadcast_enabled(true)
	if socket.bind(0, bind_ip) == OK:
		_senders.append(socket)
		_sender_targets.append(targets)


func _stop_announcing() -> void:
	for socket in _senders:
		socket.close()
	_senders.clear()
	_sender_targets.clear()


func _announce() -> void:
	var packet := MAGIC.to_ascii_buffer() + _pack({key = _session_key, protocol = _protocol, name = players[1].name,
		port = session_port, players = players.size(), max = MAX_PLAYERS, in_match = in_match})
	for i in _senders.size():
		for target in _sender_targets[i]:
			for port in _discovery_ports:
				if _senders[i].set_dest_address(target, port) == OK:
					_senders[i].put_packet(packet)


func _poll_discovery(delta: float) -> void:
	if _listener == null:
		_listen_retry -= delta
		if _listen_retry > 0.0:
			return
		_listen_retry = 2.0
		for port in _discovery_ports:
			var socket := PacketPeerUDP.new()
			if socket.bind(port, "0.0.0.0") == OK:
				_listener = socket
				break
		if _listener == null:
			return
	for i in mini(_listener.get_available_packet_count(), 64):
		var packet := _listener.get_packet()
		_on_announcement(packet, _listener.get_packet_ip())
	var now := Time.get_ticks_msec()
	for key: String in _found.keys():
		var seen: Dictionary = _found[key].seen
		for ip: String in seen.keys():
			if now - int(seen[ip]) > HOST_EXPIRY_MS:
				seen.erase(ip)
		if seen.is_empty():
			_found.erase(key)
	_refresh_hosts()


## Anyone on the network can send these.
func _on_announcement(packet: PackedByteArray, ip: String) -> void:
	var magic := MAGIC.to_ascii_buffer()
	if packet.size() > MAX_ANNOUNCE_BYTES or packet.slice(0, magic.size()) != magic or not ip.is_valid_ip_address():
		return
	var data: Variant = _unpack(packet.slice(magic.size()), MAX_ANNOUNCE_BYTES)
	if not data is Dictionary:
		return
	var key := _get_string(data, "key", 32)
	var port := _get_int(data, "port", 0)
	if key == "" or port < 1 or port > 65535 or (not _found.has(key) and _found.size() >= MAX_LISTED_HOSTS):
		return
	var found: Dictionary = _found.get_or_add(key, {info = {}, seen = {}})
	if found.seen.size() < 8 or found.seen.has(ip):
		found.seen[ip] = Time.get_ticks_msec()
	found.info = {name = RobotBlueprint.clean_name(_get_string(data, "name", 64)), port = port,
		players = clampi(_get_int(data, "players", 1), 0, 99), max_players = clampi(_get_int(data, "max", MAX_PLAYERS), 1, 99),
		in_match = data.get("in_match") == true, compatible = _get_int(data, "protocol", -1) == _protocol}


func _refresh_hosts() -> void:
	var now_listed: Array[Dictionary] = []
	for key in _found:
		var seen: Dictionary = _found[key].seen
		# Loopback always works; otherwise keep the address first seen while it is still heard.
		var ip: String = "127.0.0.1" if seen.has("127.0.0.1") else seen.keys()[0]
		var entry: Dictionary = (_found[key].info as Dictionary).duplicate()
		entry.ip = ip
		now_listed.append(entry)
	if now_listed != hosts:
		hosts = now_listed
		hosts_changed.emit()
