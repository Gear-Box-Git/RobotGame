class_name Hud
extends CanvasLayer
## In-match overlay. Match creates it and sets `game`; it reads Match, Robot and GameEvents.
## Nothing here changes the simulation; everything tolerates missing robots and scores.

signal menu_toggled(open: bool)
signal rematch_requested
signal leave_requested

var game: Match

var _root: Control
var _pause: HudPause
var _results: HudResults
var _scoreboard: HudScoreboard
var _banner: HudBanner
var _controls: HudControls
var _live: Array[HudWidget] = []
var _state := -1
var _info: Dictionary = {}
var _wins_before: Dictionary = {}
var _mouse_before := Input.MOUSE_MODE_VISIBLE
var _paused_tree := false


func _init() -> void:
	layer = 10
	# The pause menu must keep working when a solo match stops the tree.
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	SettingsApply.install(get_tree())
	_root = Control.new()
	_root.theme = UiTheme.get_theme()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_controls = HudControls.new()
	for widget: HudWidget in [HudTags.new(), HudReticle.new(), HudVitals.new(), HudWeapons.new(),
			HudTop.new(), HudFeed.new(), HudHints.new(), _controls]:
		_live.append(widget)
		_mount(widget)
	_banner = HudBanner.new()
	_mount(_banner)
	_scoreboard = HudScoreboard.new()
	_mount(_scoreboard)
	_mount(HudLoading.new())
	_results = HudResults.new()
	_results.hud = self
	_root.add_child(_results)
	_pause = HudPause.new()
	_pause.hud = self
	_root.add_child(_pause)
	_pause.closed.connect(close_menu)
	GameEvents.match_state_changed.connect(_on_match_state_changed)
	if has_game() and game.has_signal(&"paused_changed"):
		game.connect(&"paused_changed", _on_paused_changed)


func _exit_tree() -> void:
	_set_tree_paused(false)


func _mount(widget: HudWidget) -> void:
	widget.hud = self
	_root.add_child(widget)
	widget.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	if not has_game():
		return
	if game.state != _state:
		_enter_state(game.state, {})
	var held := Input.is_action_pressed(&"scoreboard") and not is_menu_open()
	_scoreboard.visible = held or _state == Match.State.MATCH_END \
		or (_state == Match.State.ROUND_END and _banner.age > 0.7)
	_results.visible = _state == Match.State.MATCH_END and not is_menu_open()
	for widget in _live:
		widget.visible = _state != Match.State.MATCH_END and _state != Match.State.LOADING


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		if is_menu_open():
			_pause.back()
		else:
			open_menu()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"help") and is_in_play() and not is_menu_open():
		_controls.toggle()
		get_viewport().set_input_as_handled()
	elif event.is_action(&"scoreboard") and not is_menu_open() and _state != Match.State.MATCH_END:
		# Tab would otherwise move keyboard focus.
		get_viewport().set_input_as_handled()


## True while the player is in the pause menu: driving input should be ignored.
func is_menu_open() -> bool:
	return _pause != null and _pause.visible


func open_menu() -> void:
	if is_menu_open():
		return
	_mouse_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_pause.open()
	_set_tree_paused(is_offline())
	menu_toggled.emit(true)


func close_menu() -> void:
	if not is_menu_open():
		return
	_pause.visible = false
	_set_tree_paused(false)
	if is_in_play():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif _state != Match.State.MATCH_END:
		Input.mouse_mode = _mouse_before
	else:
		_results.focus_first()
	menu_toggled.emit(false)


## The player control frees the pointer by itself when the window loses focus.
func _on_paused_changed(paused: bool) -> void:
	if paused and is_in_play():
		open_menu()


func _set_tree_paused(paused: bool) -> void:
	if paused != _paused_tree:
		_paused_tree = paused
		get_tree().paused = paused


func request_rematch() -> void:
	if not is_host():
		return
	rematch_requested.emit()
	if has_game() and game.has_method(&"request_rematch"):
		game.call(&"request_rematch")


func request_leave() -> void:
	_set_tree_paused(false)
	leave_requested.emit()
	if has_game():
		if game.has_method(&"request_leave"):
			game.call(&"request_leave")
		else:
			Net.leave()
			App.goto(&"menu")


## Where leaving takes this player: "garage" after a test drive, "lobby", or "" for a client,
## who leaves the session and has no place of their own to return to.
func way_out() -> String:
	if not is_host():
		return ""
	return "garage" if App.after_match == &"builder" and is_offline() else "lobby"


# What the widgets read.

func has_game() -> bool:
	return game != null and is_instance_valid(game)


func state() -> int:
	return _state


func is_in_play() -> bool:
	return _state == Match.State.COUNTDOWN or _state == Match.State.FIGHT or _state == Match.State.ROUND_END


func info() -> Dictionary:
	return _info


## The robot the camera follows, or null when unknown.
func viewed_robot() -> Robot:
	if not has_game() or not game.has_method(&"viewed_robot"):
		return null
	var found: Variant = game.call(&"viewed_robot")
	return found if is_instance_valid(found) else null


## Any robot in the match, or null when it is gone.
func robot(id: int) -> Robot:
	if not has_game():
		return null
	var found: Variant = game.robots.get(id)
	return found if is_instance_valid(found) and not (found as Node).is_queued_for_deletion() else null


func local_robot() -> Robot:
	if not has_game():
		return null
	var found: Variant = game.local_robot
	return found if is_instance_valid(found) and (found as Node).is_inside_tree() else null


func local_id() -> int:
	return multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1


func is_host() -> bool:
	return not multiplayer.has_multiplayer_peer() or multiplayer.is_server()


func is_offline() -> bool:
	return not multiplayer.has_multiplayer_peer() or multiplayer.multiplayer_peer is OfflineMultiplayerPeer


func is_teams() -> bool:
	return Net.config.get("mode", "ffa") == "teams"


func team_of(id: int) -> int:
	if Net.players.has(id):
		return Net.players[id].get("team", 0)
	var found := robot(id)
	return found.team if found != null else 0


func is_ally(id: int) -> bool:
	return id == local_id() or (is_teams() and Net.players.has(local_id()) and team_of(id) == team_of(local_id()))


func name_of(id: int) -> String:
	if Net.players.has(id):
		return str(Net.players[id].get("name", "Player"))
	var found := robot(id)
	if found != null and found.display_name != "":
		return found.display_name
	# Match remembers people who have left.
	var remembered := str(game.call(&"player_name", id)) if has_game() and game.has_method(&"player_name") else ""
	return remembered if remembered != "" else "Robot %d" % absi(id)


## Orange for the player, blue for team mates, red for everyone else.
func color_of(id: int) -> Color:
	if id == local_id():
		return UiTheme.ACCENT
	return UiTheme.ENERGY if is_ally(id) else Color("ff6b63")


func score(id: int, key: String) -> float:
	if not has_game():
		return 0.0
	var entry: Variant = game.scores.get(id)
	return float((entry as Dictionary).get(key, 0)) if entry is Dictionary else 0.0


func fighter_ids() -> Array[int]:
	var out: Array[int] = []
	for id: int in Net.players:
		out.append(id)
	if has_game():
		for source: Dictionary in [game.robots, game.scores]:
			for id: int in source:
				if not out.has(id):
					out.append(id)
	return out


func is_fighter(id: int) -> bool:
	return Net.players.has(id) or (has_game() and (game.robots.has(id) or game.scores.has(id)))


## Best first.
func ranking() -> Array[int]:
	var ids := fighter_ids()
	ids.sort_custom(func(a: int, b: int) -> bool:
		for key: String in ["wins", "kills", "damage"]:
			if not is_equal_approx(score(a, key), score(b, key)):
				return score(a, key) > score(b, key)
		return a > b)
	return ids


func team_wins(team: int) -> int:
	var best := 0
	for id in fighter_ids():
		if team_of(id) == team:
			best = maxi(best, int(score(id, "wins")))
	return best


func _on_match_state_changed(new_state: int, new_info: Dictionary) -> void:
	if new_state == _state and _banner.age < 0.5:
		_info.merge(new_info, true)
		_banner.show_state(_state, false)
	else:
		_enter_state(new_state, new_info)


func _enter_state(new_state: int, new_info: Dictionary) -> void:
	_state = new_state
	_info = new_info.duplicate()
	if _state == Match.State.COUNTDOWN or _state == Match.State.FIGHT:
		_wins_before.clear()
		for id in fighter_ids():
			_wins_before[id] = score(id, "wins")
	_banner.show_state(_state, true)
	if _state == Match.State.COUNTDOWN:
		for widget in _live:
			if widget.has_method(&"reset"):
				widget.call(&"reset")
	if _state == Match.State.MATCH_END:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_results.visible = not is_menu_open()
		if not is_menu_open():
			_results.focus_first.call_deferred()


## Who won the round or match: {ids: Array[int], team: int}. Empty ids mean a draw.
## Match may name the winner in its info; otherwise it is read from the scores.
func winners() -> Dictionary:
	var team := -1
	var ids: Array[int] = []
	if _info.get("winner_team") is int and is_teams():
		team = _info["winner_team"]
	elif _info.get("winner") is int or _info.get("winner_id") is int:
		var id: int = _info.get("winner", _info.get("winner_id"))
		if fighter_ids().has(id):
			ids.append(id)
			team = team_of(id) if is_teams() else -1
	else:
		var best := 0.0
		for id in fighter_ids():
			var gained := score(id, "wins")
			if _state == Match.State.ROUND_END:
				gained -= float(_wins_before.get(id, 0.0))
			if gained > best + 0.001:
				best = gained
				ids = [id]
			elif gained > 0.0 and is_equal_approx(gained, best):
				ids.append(id)
		if is_teams() and not ids.is_empty():
			team = team_of(ids[0])
		elif ids.size() > 1:
			ids.clear()
	if team >= 0:
		ids.clear()
		for id in fighter_ids():
			if team_of(id) == team:
				ids.append(id)
	return {ids = ids, team = team}
