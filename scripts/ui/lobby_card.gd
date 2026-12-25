class_name LobbyCard
extends PanelContainer
## One of the eight places in the room: a player, a bot, or an open place.

signal add_bot_pressed

var _id := 0
var _robots: Array[RobotBlueprint] = []
var _robot_names: PackedStringArray = []
var _style := LobbyKit.box(UiTheme.PANEL, UiTheme.LINE, 1, 0)
var _filled: Control
var _open: Control
var _open_label: Label
var _add_button: Button
var _preview: LobbyPreview
var _name: Label
var _tag: Label
var _robot: Label
var _state: Label
var _ping: Label
var _team: Button
var _remove: Button
var _bot_controls: Control
var _bot_robot: OptionButton
var _bot_difficulty: OptionButton


func _init(robots: Array[RobotBlueprint]) -> void:
	_robots = robots
	_robot_names = LobbyKit.robot_names(robots)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_stylebox_override(&"panel", _style)
	_build_filled()
	_build_open()


func _build_filled() -> void:
	var layout := LobbyKit.column(0)
	_filled = layout
	add_child(layout)
	var stage := Control.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.custom_minimum_size.y = 110
	stage.clip_contents = true
	layout.add_child(stage)
	_preview = LobbyPreview.new()
	_preview.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage.add_child(_preview)
	_tag = LobbyKit.label("", &"Kicker", 14, UiTheme.MUTED)
	_tag.position = Vector2(14, 10)
	stage.add_child(_tag)
	_remove = LobbyKit.button("✕", func() -> void: Net.remove_player(_id), &"GhostButton")
	_remove.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 4)
	_remove.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	stage.add_child(_remove)
	_team = LobbyKit.button("", _on_team_pressed)
	_team.add_theme_font_size_override(&"font_size", 14)
	_team.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 10)
	_team.grow_vertical = Control.GROW_DIRECTION_BEGIN
	stage.add_child(_team)

	var info := LobbyKit.column(4)
	layout.add_child(LobbyKit.panel(LobbyKit.box(Color(UiTheme.BG, 0.55), Color.TRANSPARENT, 0, 12), info))
	var top := LobbyKit.row(8)
	info.add_child(top)
	_name = _clipped("", 20, UiTheme.TEXT)
	top.add_child(_name)
	_state = LobbyKit.label("", &"Kicker", 14)
	top.add_child(_state)
	var bottom := LobbyKit.row(8)
	info.add_child(bottom)
	_robot = _clipped("", 16, UiTheme.MUTED)
	bottom.add_child(_robot)
	_ping = LobbyKit.label("", &"Value", 14, UiTheme.MUTED)
	bottom.add_child(_ping)
	_bot_controls = LobbyKit.row(6)
	info.add_child(_bot_controls)
	_bot_robot = LobbyKit.options(_robot_names, func(_index: int) -> void: _apply_bot())
	_bot_robot.tooltip_text = "The robot this bot drives"
	_bot_difficulty = LobbyKit.options(LobbyKit.DIFFICULTIES, func(_index: int) -> void: _apply_bot())
	_bot_difficulty.tooltip_text = "How well this bot fights"
	for picker: OptionButton in [_bot_robot, _bot_difficulty]:
		picker.add_theme_font_size_override(&"font_size", 14)
	_bot_controls.add_child(_bot_robot)
	_bot_difficulty.size_flags_horizontal = Control.SIZE_SHRINK_END
	_bot_difficulty.custom_minimum_size.x = 116
	top.add_child(_bot_difficulty)


func _build_open() -> void:
	var center := CenterContainer.new()
	_open = center
	add_child(center)
	var layout := LobbyKit.column(12)
	center.add_child(layout)
	_open_label = LobbyKit.label("Open slot", &"Label", 16, Color(UiTheme.MUTED, 0.6))
	_open_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(_open_label)
	_add_button = LobbyKit.button("+  Add bot", func() -> void: add_bot_pressed.emit())
	layout.add_child(_add_button)


func _clipped(text: String, font_size: int, color: Color) -> Label:
	var out := LobbyKit.label(text, &"Label", font_size, color)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.clip_text = true
	out.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	out.mouse_filter = Control.MOUSE_FILTER_PASS
	return out


func show_open(can_add: bool) -> void:
	_id = 0
	_filled.hide()
	_open.show()
	_add_button.visible = can_add
	_open_label.visible = not can_add
	_style.bg_color = Color(UiTheme.PANEL, 0.35)
	_style.border_color = Color(UiTheme.LINE, 0.6)
	_style.set_border_width_all(1)


func show_player(id: int) -> void:
	_id = id
	_open.hide()
	_filled.show()
	var player := Net.players[id]
	var mine := id == Net.local_id()
	var teams: bool = Net.config.mode == "teams"
	var owner := Net.is_host()
	_preview.show_robot(player.blueprint)
	_name.text = player.name
	_name.tooltip_text = player.name
	var robot_name := str(player.blueprint.get("name", ""))
	_robot.text = robot_name
	_tag.text = "BOT" if player.bot else ("YOU" if mine else ("HOST" if id == 1 else ""))
	_tag.add_theme_color_override(&"font_color", UiTheme.ACCENT if mine else UiTheme.MUTED)
	_remove.visible = owner and not mine
	_remove.tooltip_text = "Remove this bot" if player.bot else "Remove %s from the game" % player.name

	_state.visible = not player.bot and not Net.is_solo()
	_state.text = "HOST" if id == 1 else ("READY" if player.ready else "NOT READY")
	_state.add_theme_color_override(&"font_color", UiTheme.GOOD if player.ready else UiTheme.MUTED)
	show_ping()

	_team.visible = teams
	_team.disabled = not (owner or mine)
	_team.text = "TEAM %d" % (player.team + 1)
	_team.tooltip_text = "" if _team.disabled else "Switch team"
	var team_color := LobbyKit.TEAM_COLORS[player.team]
	for key: StringName in [&"font_color", &"font_disabled_color", &"font_hover_color"]:
		_team.add_theme_color_override(key, team_color)

	var editable: bool = player.bot and owner
	_bot_controls.visible = editable
	_bot_difficulty.visible = editable
	_robot.get_parent().visible = not editable
	if player.bot and not editable:
		_robot.text = "%s · %s" % [robot_name, LobbyKit.DIFFICULTIES[player.difficulty]]
	if editable:
		LobbyKit.fill(_bot_robot, _robot_names, LobbyKit.index_of(_robot_names, player.blueprint))
		LobbyKit.fill(_bot_difficulty, LobbyKit.DIFFICULTIES, player.difficulty)

	_style.bg_color = UiTheme.PANEL.lightened(0.04)
	_style.border_color = UiTheme.LINE
	_style.set_border_width_all(1)
	if teams:
		_style.border_color = team_color
		_style.border_width_top = 4
	elif player.ready and not player.bot:
		_style.border_color = UiTheme.GOOD
	if mine:
		_style.border_width_left = 4
		if not teams:
			_style.border_color = UiTheme.ACCENT


func show_ping() -> void:
	if not Net.players.has(_id):
		return
	var ping: int = Net.players[_id].ping
	_ping.visible = _id > 1
	_ping.text = "%d ms" % ping
	_ping.add_theme_color_override(&"font_color", UiTheme.MUTED if ping < 80 else (UiTheme.ACCENT if ping < 180 else UiTheme.BAD))


func _on_team_pressed() -> void:
	if not Net.players.has(_id):
		return
	var other := 1 - int(Net.players[_id].team)
	if _id == Net.local_id():
		Net.set_team(other)
	else:
		Net.set_player_team(_id, other)


func _apply_bot() -> void:
	if _bot_robot.selected >= 0:
		Net.set_bot(_id, _robots[_bot_robot.selected], _bot_difficulty.selected)
	elif Net.players.has(_id):
		Net.set_bot(_id, RobotBlueprint.from_dict(Net.players[_id].blueprint), _bot_difficulty.selected)
