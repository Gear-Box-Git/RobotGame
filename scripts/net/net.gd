extends Node
## Autoload `Net`: sessions, LAN discovery and the lobby roster. The host is peer 1 and
## is the only machine that changes `players` and `config`; clients send requests.
## Single player uses the same code with an OfflineMultiplayerPeer.

signal hosts_changed
signal joined
signal join_failed(reason: String)
## Fires when an established session ends for a reason other than leave().
signal session_ended(reason: String)
signal players_changed
signal config_changed

const PORT := 24680
const DISCOVERY_PORT := 24681
const MAX_PLAYERS := 8
const PROTOCOL := 1

## id -> {name: String, blueprint: Dictionary, ready: bool, team: int, bot: bool, difficulty: int, ping: int}
## Humans use their peer id (host is 1). Bots use -1, -2, ...
var players: Dictionary[int, Dictionary] = {}
## arena: id, mode: "ffa" or "teams", rounds: rounds needed to win, time: seconds per round
var config: Dictionary = {arena = &"foundry", mode = "ffa", rounds = 2, time = 180}
## Found on the LAN: [{name: String, ip: String, port: int, players: int, max_players: int, in_match: bool, compatible: bool}]
var hosts: Array[Dictionary] = []


func is_active() -> bool:
	return not players.is_empty()


func local_id() -> int:
	return multiplayer.get_unique_id()


func host(_port := PORT) -> Error:
	return ERR_UNAVAILABLE


## Ends in `joined` or `join_failed`.
func join(_ip: String, _port := PORT) -> Error:
	return ERR_UNAVAILABLE


func leave() -> void:
	players.clear()


## Starts an offline session with the local player in it. Add bots, then start_match().
func start_solo() -> void:
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players = {1: {name = Settings.value("player_name"), blueprint = Garage.selected().to_dict(),
		ready = true, team = 0, bot = false, difficulty = 0, ping = 0}}


func start_discovery() -> void:
	pass


func stop_discovery() -> void:
	pass


## Requests from any machine, for its own player.
func set_ready(_ready: bool) -> void:
	pass


func set_blueprint(_bp: RobotBlueprint) -> void:
	pass


func set_team(_team: int) -> void:
	pass


## Host only.
func set_config(key: String, new_value: Variant) -> void:
	config[key] = new_value
	config_changed.emit()


func add_bot(bp: RobotBlueprint, difficulty: int) -> int:
	var id := -1
	while players.has(id):
		id -= 1
	players[id] = {name = bp.name, blueprint = bp.to_dict(), ready = true, team = 1, bot = true,
		difficulty = difficulty, ping = 0}
	players_changed.emit()
	return id


func remove_player(_id: int) -> void:
	pass


## "" when the match may start, otherwise the reason it cannot.
func start_blocker() -> String:
	return ""


## Sends every machine to the match screen.
func start_match() -> void:
	App.goto(&"match")


## Sends every machine back to the lobby after a match.
func return_to_lobby() -> void:
	App.goto(&"lobby")
