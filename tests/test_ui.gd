extends TestCase

const MENU := "res://scenes/menu.tscn"

var _game: Match
var _hud: Hud
var _kept: Dictionary = {}


## A Match that never enters the tree: only its data is read.
func _start_hud() -> void:
	_kept = {players = Net.players.duplicate(true), config = Net.config.duplicate()}
	Net.players = {
		1: {name = "Ada", bot = false, team = 0, ready = true, ping = 0},
		-1: {name = "Bolt", bot = true, team = 1, ready = true, ping = 0},
		-2: {name = "Grinder", bot = true, team = 1, ready = true, ping = 0},
	}
	Net.config.mode = "ffa"
	_game = Match.new()
	_hud = Hud.new()
	_hud.game = _game
	add_child(_hud)


func _stop_hud() -> void:
	_hud.free()
	for robot: Variant in _game.robots.values():
		if is_instance_valid(robot):
			robot.free()
	_game.free()
	Net.players.assign(_kept.players)
	Net.config = _kept.config
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _robot(id: int) -> Robot:
	var robot := Robot.create(Presets.all()[0], id, "Robot", false)
	add_child(robot)
	robot.global_position = Vector3(id * 4, 0, 0)
	_game.robots[id] = robot
	return robot


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


func _state(state: int, info := {}) -> void:
	_game.state = state as Match.State
	GameEvents.match_state_changed.emit(state, info)
	await _frames()


func _widget(type: Variant) -> HudWidget:
	for child in _hud._root.get_children():
		if is_instance_of(child, type):
			return child
	return null


func test_theme_defines_the_promised_variations() -> void:
	var theme := UiTheme.get_theme()
	for type: StringName in [&"PrimaryButton", &"DangerButton", &"GhostButton", &"NavButton"]:
		check_eq(theme.get_type_variation_base(type), &"Button", type)
		for state: StringName in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
			check(theme.has_stylebox(state, type), "%s %s" % [type, state])
	check_eq(theme.get_type_variation_base(&"Card"), &"PanelContainer")
	for type: StringName in [&"Title", &"Heading", &"Muted"]:
		check_eq(theme.get_type_variation_base(type), &"Label", type)


func test_theme_replaces_every_default_box() -> void:
	var theme := UiTheme.get_theme()
	var defaults := ThemeDB.get_default_theme()
	for type: StringName in [&"Button", &"OptionButton", &"CheckButton", &"CheckBox", &"LineEdit", &"TextEdit", &"HSlider",
			&"VSlider", &"HScrollBar", &"VScrollBar", &"ItemList", &"Tree", &"TabBar", &"PopupMenu", &"PopupPanel",
			&"TooltipPanel", &"ProgressBar", &"PanelContainer", &"Panel", &"AcceptDialog"]:
		for box in defaults.get_stylebox_list(type):
			if box.ends_with("_mirrored") or box.begins_with("custom_button") or box.begins_with("button_") or box == "tab_disabled":
				continue
			check(theme.has_stylebox(box, type), "%s has no %s" % [type, box])


func test_controls_are_listed_from_the_bindings() -> void:
	check_eq(SettingsPanel.binding_text(&"fire_secondary"), "Right mouse / E")
	check_eq(SettingsPanel.binding_text(&"boost", true), "Shift")
	for action: StringName in Settings.BINDINGS:
		check(SettingsPanel.ACTION_NAMES.has(action), "%s has no name" % action)


func test_settings_panel_writes_settings() -> void:
	var before: float = Settings.value("volume_sfx")
	var shadows: bool = Settings.value("shadows")
	var light := OmniLight3D.new()
	light.shadow_enabled = true
	add_child(light)
	var panel := SettingsPanel.new()
	add_child(panel)
	(panel.find_child("volume_sfx", true, false) as HSlider).value = 0.25
	check_eq(Settings.value("volume_sfx"), 0.25)
	(panel.find_child("shadows", true, false) as CheckButton).button_pressed = false
	check_eq(light.shadow_enabled, false, "shadows off")
	var late := SpotLight3D.new()
	add_child(late)
	late.shadow_enabled = true
	await _frames()
	check_eq(late.shadow_enabled, false, "a light added later")
	(panel.find_child("shadows", true, false) as CheckButton).button_pressed = true
	check(light.shadow_enabled and late.shadow_enabled, "shadows come back")
	Settings.put("volume_sfx", before)
	Settings.put("shadows", shadows)


func test_menu_shows_robot_name_and_notice() -> void:
	App.args = {message = "Connection to the host was lost."}
	var menu: Control = (load(MENU) as PackedScene).instantiate()
	add_child(menu)
	await _frames()
	check_eq((menu.find_child("RobotName", true, false) as Label).text, Garage.selected().name)
	var notice := menu.find_child("Message", true, false) as Label
	check(notice != null and notice.text.contains("lost"), "notice is shown")
	(menu.find_child("Dismiss", true, false) as Button).pressed.emit()
	await _frames()
	check(menu.find_child("Message", true, false) == null, "notice is gone")
	check(not App.args.has("message"), "notice does not come back")
	check_eq(get_viewport().gui_get_focus_owner(), menu.find_child("PlayVsBots", true, false), "focus")
	var kept: String = Settings.value("player_name")
	var edit := menu.find_child("PlayerName", true, false) as LineEdit
	edit.text = "  Ada  "
	edit.text_submitted.emit(edit.text)
	check_eq(Settings.value("player_name"), "Ada")
	edit.text = "   "
	edit.text_submitted.emit(edit.text)
	check_eq(Settings.value("player_name"), "Ada", "an empty name is refused")
	Settings.put("player_name", kept)


func test_licences_open_from_the_menu() -> void:
	App.args = {}
	var menu: Control = (load(MENU) as PackedScene).instantiate()
	add_child(menu)
	await _frames()
	var link := menu.find_child("Licences", true, false) as LinkButton
	link.grab_focus()
	link.pressed.emit()
	await _frames()
	var panel := menu.find_children("*", "LicencesPanel", true, false)[0] as LicencesPanel
	var text := (panel.find_child("Licences", true, false) as RichTextLabel).text
	for part: String in ["Juan Linietsky", "Permission is hereby granted", "The Open Sans Project Authors",
			"SIL Open Font License 1.1", "FreeType", "Apache License"]:
		check(text.contains(part), part)
	for component: Dictionary in Engine.get_copyright_info():
		check(text.contains(component.name), component.name)
	(panel.find_child("Done", true, false) as Button).pressed.emit()
	await _frames()
	check(menu.find_children("*", "LicencesPanel", true, false).is_empty(), "closed")
	check_eq(get_viewport().gui_get_focus_owner(), link, "focus")


func test_hud_survives_missing_data() -> void:
	_start_hud()
	for state: int in Match.State.values():
		await _state(state)
	await _state(Match.State.FIGHT)
	_game.local_robot = _robot(1)
	_robot(-1)
	await _frames()
	GameEvents.hit.emit(1, 0, 10.0, Vector3.ZERO, -1)
	GameEvents.hit.emit(99, 0, 10.0, Vector3.ZERO, 98)
	GameEvents.robot_destroyed.emit(77, 0, Vector3.ZERO)
	_game.local_robot.set_process(false)
	_game.local_robot.weapons.free()
	await _frames()
	_game.robots[-1].free()
	_game.local_robot.free()
	await _frames(3)
	_hud.game = null
	await _frames()
	_hud.game = _game
	_stop_hud()


func test_winner_from_info_scores_and_draw() -> void:
	_start_hud()
	_game.scores = {1: {wins = 0}, -1: {wins = 1}, -2: {wins = 0}}
	await _state(Match.State.FIGHT)
	_game.scores[1].wins = 1
	await _state(Match.State.ROUND_END)
	check_eq(_hud.winners().ids, [1] as Array[int], "whose wins went up")
	await _state(Match.State.MATCH_END, {winner_id = -2, winner_team = -1, winner_name = "Grinder"})
	check_eq(_hud.winners().ids, [-2] as Array[int], "named by Match")
	await _state(Match.State.ROUND_END, {winner_id = 0, winner_team = -1, winner_name = ""})
	check_eq(_hud.winners().ids, [] as Array[int], "draw")
	Net.config.mode = "teams"
	await _state(Match.State.MATCH_END, {winner_id = -2, winner_team = 1, winner_name = "Team 2"})
	check_eq(_hud.winners(), {ids = [-1, -2] as Array[int], team = 1}, "team")
	_stop_hud()


func test_pause_menu_stops_solo_and_releases_the_mouse() -> void:
	_start_hud()
	await _state(Match.State.FIGHT)
	_hud.open_menu()
	check(_hud.is_menu_open() and get_tree().paused, "a solo match stops")
	check_eq(get_viewport().gui_get_focus_owner(), _hud._pause.resume, "keyboard focus")
	_hud._pause._open_settings()
	_hud._pause.back()
	check(_hud.is_menu_open(), "Escape leaves the settings first")
	var left := [0]
	_hud.game = null
	_hud.leave_requested.connect(func() -> void: left[0] += 1)
	_hud._pause.leave.pressed.emit()
	check_eq(left[0], 0, "asks first")
	_hud._pause.leave.pressed.emit()
	check_eq(left[0], 1)
	check(not get_tree().paused, "leaving lets the tree run")
	_hud.game = _game
	_hud._pause.back()
	check(not _hud.is_menu_open(), "closed")
	_stop_hud()
	check(not get_tree().paused, "never left paused")


func test_leaving_names_the_place_it_goes_to() -> void:
	_start_hud()
	await _state(Match.State.MATCH_END)
	check_eq(_hud._results.leave.text, "Back to the lobby")
	App.after_match = &"builder"
	_hud._results.focus_first()
	check_eq(_hud._results.leave.text, "Back to the garage")
	_hud.open_menu()
	check_eq(_hud._pause.leave.text, "BACK TO THE GARAGE")
	_hud.close_menu()
	App.after_match = &""
	_stop_hud()


func test_controls_card_shows_once_and_help_toggles_it() -> void:
	var kept: bool = Settings.value("controls_seen")
	Settings.put("controls_seen", false)
	_start_hud()
	_game.local_robot = _robot(1)
	await _state(Match.State.FIGHT)
	check(_hud._controls.is_open(), "first match")
	_hud._controls.toggle()
	check(not _hud._controls.is_open() and Settings.value("controls_seen"), "hidden for good")
	_hud._controls.toggle()
	check(_hud._controls.is_open(), "the key brings it back")
	Settings.put("controls_seen", false)
	_hud._controls._choice = null
	_hud._controls._process(HudControls.READ_TIME + 1.0)
	check(not _hud._controls.is_open(), "goes by itself")
	Settings.put("controls_seen", kept)
	_stop_hud()


func test_only_the_host_may_ask_for_a_rematch() -> void:
	_start_hud()
	await _state(Match.State.MATCH_END)
	check(_hud._results.visible and not _hud._results.rematch.disabled, "host")
	var asked := [0]
	_hud.rematch_requested.connect(func() -> void: asked[0] += 1)
	_hud.game = null
	_hud._results.rematch.pressed.emit()
	check_eq(asked[0], 1)
	_hud.game = _game
	_stop_hud()


func test_clients_see_why_they_cannot_rematch() -> void:
	_start_hud()
	var kept := multiplayer.multiplayer_peer
	var peer := ENetMultiplayerPeer.new()
	peer.create_client("127.0.0.1", 45991)
	multiplayer.multiplayer_peer = peer
	await _state(Match.State.MATCH_END)
	check(_hud._results.rematch.disabled, "disabled")
	check((_hud._results.find_child("Note", true, false) as Label).visible, "with the reason")
	check_eq(get_viewport().gui_get_focus_owner(), _hud._results.leave, "focus goes to a button that works")
	_hud.open_menu()
	check(not get_tree().paused, "a network match keeps running")
	_hud.close_menu()
	multiplayer.multiplayer_peer = kept
	peer.close()
	_stop_hud()


func test_weapon_rows_group_and_count() -> void:
	_start_hud()
	var bp := RobotBlueprint.create_default()
	for x in [-1, 1]:
		bp.parts.append(RobotBlueprint.Placement.new(&"machine_gun", Vector3i(x, 3, 0), 0))
	bp.parts.append(RobotBlueprint.Placement.new(&"rocket_pod", Vector3i(0, 3, 0), 0))
	bp.parts.append(RobotBlueprint.Placement.new(&"thruster", Vector3i(0, 2, 1), 0))
	var robot := Robot.create(bp, 5, "Test", false)
	add_child(robot)
	robot.parts[1].alive = false
	var rows := HudWeapons.weapon_rows(robot, {2: 0.5} as Dictionary[int, float])
	check_eq(rows.map(func(r: Dictionary) -> String: return r.name), ["Machine Gun", "Rocket Pod", "Thruster"])
	check_eq(rows[0].pips, [-1.0, 0.5] as Array[float])
	check_eq(rows[2].action, &"boost")
	robot.free()
	_stop_hud()


func test_kill_feed_keeps_names_and_expires() -> void:
	_start_hud()
	await _state(Match.State.FIGHT)
	var feed := _widget(HudFeed) as HudFeed
	GameEvents.robot_destroyed.emit(-1, 1, Vector3.ZERO)
	GameEvents.robot_destroyed.emit(-2, 0, Vector3.ZERO)
	check_eq(feed.lines.map(func(l: Dictionary) -> String: return l.killer + ">" + l.victim), ["Ada>Bolt", ">Grinder"])
	feed._process(HudFeed.LIFE + 0.1)
	check_eq(feed.lines.size(), 0)
	_stop_hud()


func test_hud_draws_only_what_changed() -> void:
	_start_hud()
	var robot := _robot(1)
	_game.local_robot = robot
	await _state(Match.State.FIGHT)
	var vitals := _widget(HudVitals) as HudVitals
	await _frames(4)
	var drawn: Dictionary[HudLayer, int] = {}
	for layer in vitals._layers:
		drawn[layer] = 0
		layer.draw.connect(func() -> void: drawn[layer] += 1)
	await _frames(5)
	check_eq(drawn[vitals._blocks], 0, "nothing happened")
	robot.parts[1].hp *= 0.5
	await _frames()
	check_eq(drawn[vitals._blocks], 1, "a damaged part")
	check(drawn[vitals._gauges[&"HULL"]] > 0, "the hull bar")
	check_eq(drawn[vitals._gauges[&"SHIELD"]] + drawn[vitals._dial], 0, "the rest stays")
	robot.alive = false
	await _frames()
	check(vitals._blocks.look.is_empty() and vitals.look.is_empty(), "gone with the robot")
	_stop_hud()


## Godot skips a Control whose own box is off the screen.
func test_name_tags_fit_their_box() -> void:
	var longest := HudWidget.fit("W".repeat(60), &"bold", 17, 200.0)
	check(HudWidget.text_width(longest, &"bold", 17) * 0.5 + 6.0 <= HudTags.REACH.x, "name")
	check(HudTags.BAR.x * 0.5 + 2.0 <= HudTags.REACH.x, "bar")
