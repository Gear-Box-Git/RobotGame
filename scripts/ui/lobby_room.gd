class_name LobbyRoom
extends VBoxContainer
## The room before a match: who is here, what they drive, and the rules.

const COLUMNS := 4
const TIMES: PackedInt32Array = [60, 120, 180, 300, 600]
const ROUNDS: PackedInt32Array = [1, 2, 3, 5]
const MODES: PackedStringArray = ["ffa", "teams"]
const MODE_NAMES: PackedStringArray = ["Free for all", "Two teams"]

## The level for the next bot, kept between visits.
static var _bot_difficulty := 1

var _robots := LobbyKit.robots()
var _robot_names := LobbyKit.robot_names(_robots)
var _arenas := Arena.list()
var _cards: Array[LobbyCard] = []
var _arena: OptionButton
var _mode: OptionButton
var _rounds: OptionButton
var _time: OptionButton
var _arena_text: Label
var _robot: OptionButton
var _robot_text: Label
var _status: Label
var _action: Button
var _status_was := ""
## Only in a room that is open to the internet.
var _online_text: Label


func _init() -> void:
	add_theme_constant_override(&"separation", 18)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var split := LobbyKit.row(20)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override(&"h_separation", 14)
	grid.add_theme_constant_override(&"v_separation", 14)
	split.add_child(grid)
	for i in Net.MAX_PLAYERS:
		var card := LobbyCard.new(_robots)
		card.add_bot_pressed.connect(_add_bot)
		_cards.append(card)
		grid.add_child(card)

	var side := LobbyKit.column(14)
	side.custom_minimum_size.x = 400
	split.add_child(side)
	side.add_child(_build_robot_section())
	side.add_child(_build_rules_section())
	if not Net.is_solo() and Net.is_host():
		var invite := _build_invite_section()
		invite.size_flags_vertical = Control.SIZE_EXPAND_FILL
		side.add_child(invite)

	var footer := LobbyKit.row(20)
	add_child(LobbyKit.panel(LobbyKit.box(UiTheme.PANEL, UiTheme.LINE, 1, 14), footer))
	_status = LobbyKit.label("", &"Label", 20)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	footer.add_child(_status)
	_action = LobbyKit.button("", _on_action, &"PrimaryButton")
	_action.custom_minimum_size = Vector2(300, 56)
	footer.add_child(_action)


func _ready() -> void:
	Net.players_changed.connect(_refresh)
	Net.config_changed.connect(_refresh)
	Net.pings_changed.connect(_refresh_pings)
	Net.online_changed.connect(_refresh_online)
	_refresh_online()
	# The robot may have been edited or renamed in the builder meanwhile.
	var chosen := Garage.selected().to_dict()
	if Net.players.has(Net.local_id()) and Net.players[Net.local_id()].blueprint != chosen:
		Net.set_blueprint(Garage.selected())
	_refresh()


func focus_first() -> void:
	_action.grab_focus()


func _build_robot_section() -> Control:
	var content := LobbyKit.column()
	var line := LobbyKit.row(8)
	_robot = LobbyKit.options(_robot_names, _pick_robot)
	line.add_child(_robot)
	var edit := LobbyKit.button("Edit", _edit_robot)
	edit.tooltip_text = "Open the builder. The room stays open."
	line.add_child(edit)
	content.add_child(line)
	_robot_text = LobbyKit.label("", &"Muted", 16, UiTheme.MUTED)
	content.add_child(_robot_text)
	return LobbyKit.section("Your robot", content)


func _build_rules_section() -> Control:
	var content := LobbyKit.column()
	var arena_names := PackedStringArray()
	for arena in _arenas:
		arena_names.append(arena.name)
	_arena = _add_rule(content, "Arena", arena_names, func(i: int) -> void: Net.set_config("arena", _arenas[i].id))
	_arena_text = LobbyKit.paragraph("")
	content.add_child(_arena_text)
	_mode = _add_rule(content, "Mode", MODE_NAMES, func(i: int) -> void: Net.set_config("mode", MODES[i]))
	_rounds = _add_rule(content, "Rounds", _round_names(), func(i: int) -> void: Net.set_config("rounds", ROUNDS[i]))
	_rounds.tooltip_text = "Rounds needed to win the match"
	_time = LobbyKit.options(_time_names(), func(i: int) -> void: Net.set_config("time", TIMES[i]))
	_time.tooltip_text = "Time limit of a round"
	_lock_for_guests(_time)
	_rounds.get_parent().add_child(_time)
	return LobbyKit.section("Match" if Net.is_host() else "Match  ·  chosen by the host", content)


func _add_rule(parent: Control, title: String, items: PackedStringArray, action: Callable) -> OptionButton:
	var line := LobbyKit.row()
	var caption := LobbyKit.label(title, &"Label", 17, UiTheme.MUTED)
	caption.custom_minimum_size.x = 72
	line.add_child(caption)
	var picker := LobbyKit.options(items, action)
	_lock_for_guests(picker)
	line.add_child(picker)
	parent.add_child(line)
	return picker


## Guests see the rules as plain, readable values.
func _lock_for_guests(picker: OptionButton) -> void:
	if not Net.is_host():
		picker.disabled = true
		picker.focus_mode = Control.FOCUS_NONE
		picker.add_theme_color_override(&"font_disabled_color", UiTheme.TEXT)
		picker.add_theme_icon_override(&"arrow", ImageTexture.new())


func _round_names() -> PackedStringArray:
	var out := PackedStringArray()
	for count in ROUNDS:
		out.append("First to %d" % count if count > 1 else "One round")
	return out


func _time_names() -> PackedStringArray:
	var out := PackedStringArray()
	for seconds in TIMES:
		out.append("%d min" % (seconds / 60))
	return out


func _build_invite_section() -> Control:
	var content := LobbyKit.column(8)
	if Net.room_code() != "":
		_add_room_code(content)
	var addresses := Net.local_addresses()
	if addresses.is_empty():
		content.add_child(LobbyKit.paragraph("This PC is not on a network. Connect to Wi-Fi or a cable, then host again.", UiTheme.TEXT))
	else:
		content.add_child(LobbyKit.paragraph("On your network they see this game in their list, or type:"))
	for entry in addresses.slice(0, 3):
		var line := LobbyKit.row()
		var ip := LobbyKit.label(entry.ip, &"Value", 22, UiTheme.MUTED if entry.virtual else UiTheme.TEXT)
		line.add_child(ip)
		var adapter := LobbyKit.label("virtual" if entry.virtual else entry.adapter, &"Muted", 14, UiTheme.MUTED)
		adapter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		adapter.clip_text = true
		adapter.tooltip_text = entry.adapter
		adapter.mouse_filter = Control.MOUSE_FILTER_PASS
		line.add_child(adapter)
		line.add_child(_copy_button(entry.ip))
		content.add_child(line)
	content.add_child(LobbyKit.paragraph("If Windows asks, allow Last Bot Running through the firewall on private networks.", UiTheme.MUTED, 14))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	return LobbyKit.section("Invite friends", scroll)


func _copy_button(text: String) -> Button:
	var copy := LobbyKit.button("Copy", func() -> void: DisplayServer.clipboard_set(text), &"GhostButton")
	copy.pressed.connect(func() -> void: copy.text = "Copied")
	return copy


func _add_room_code(content: Control) -> void:
	content.add_child(LobbyKit.paragraph("Online, they pick Join game and type:"))
	var line := LobbyKit.row()
	var code := LobbyKit.label(Net.room_code(), &"Value", 34, UiTheme.ACCENT)
	code.name = "RoomCode"
	code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(code)
	line.add_child(_copy_button(Net.room_code()))
	content.add_child(line)
	_online_text = LobbyKit.paragraph("", UiTheme.MUTED, 14)
	content.add_child(_online_text)


func _refresh_online() -> void:
	if _online_text == null:
		return
	var text := ""
	var color := UiTheme.MUTED
	match Net.online_status():
		OnlineHost.Status.STARTING:
			text = "Announcing the room..."
		OnlineHost.Status.READY:
			text = "Open. The code works until you leave this room."
			color = UiTheme.GOOD
		OnlineHost.Status.STRICT:
			text = ("Open, but your router may keep some friends out. Turning on UPnP in the router, or forwarding "
				+ "UDP port %d to this PC, fixes that.") % Net.session_port
			color = UiTheme.ACCENT
		OnlineHost.Status.NO_SERVICE:
			text = "The code does not work right now: no connection to the internet service. Still trying."
			color = UiTheme.BAD
	_online_text.text = text
	_online_text.add_theme_color_override(&"font_color", color)


func _refresh() -> void:
	if not Net.players.has(Net.local_id()):
		return
	var ids := Net.players.keys()
	if Net.config.mode == "teams":
		var by_team: Array = ids.filter(func(id: int) -> bool: return Net.players[id].team == 0)
		ids = by_team + ids.filter(func(id: int) -> bool: return Net.players[id].team == 1)
	for i in _cards.size():
		if i < ids.size():
			_cards[i].show_player(ids[i])
		else:
			_cards[i].show_open(Net.is_host() and i == ids.size())

	var arena_index := 0
	for i in _arenas.size():
		if _arenas[i].id == Net.config.arena:
			arena_index = i
	_arena.select(arena_index)
	_arena_text.text = _arenas[arena_index].description
	_mode.select(MODES.find(Net.config.mode))
	_show_number(_rounds, _round_names(), ROUNDS.find(Net.config.rounds), "First to %d" % Net.config.rounds)
	_show_number(_time, _time_names(), TIMES.find(Net.config.time), "%d s" % Net.config.time)

	var me := Net.players[Net.local_id()]
	LobbyKit.fill(_robot, _robot_names, LobbyKit.index_of(_robot_names, me.blueprint))
	var bp := RobotBlueprint.from_dict(me.blueprint)
	_robot_text.text = "%d parts   ·   %d kg   ·   %d of %d credits" % [bp.parts.size(), roundi(bp.total_mass()), bp.total_cost(), RobotBlueprint.BUDGET]
	_refresh_footer(me)


## For values that are not in the list, which only another version of this screen could set.
func _show_number(picker: OptionButton, items: PackedStringArray, index: int, text: String) -> void:
	picker.select(index)
	if index < 0:
		picker.text = text
	elif picker.text != items[index]:
		picker.text = items[index]


func _refresh_footer(me: Dictionary) -> void:
	var status := ""
	if Net.is_host():
		var blocker := Net.start_blocker()
		status = blocker if blocker != "" else ("Ready to fight" if Net.is_solo() else "Everyone is ready")
		_action.text = "START"
		_action.disabled = blocker != ""
		_action.tooltip_text = blocker
		_status.add_theme_color_override(&"font_color", UiTheme.GOOD if blocker == "" else UiTheme.MUTED)
	else:
		status = "Ready. Waiting for the host to start." if me.ready else "Pick your robot, then get ready"
		_action.text = "CHANGE MY MIND" if me.ready else "I'M READY"
		_status.add_theme_color_override(&"font_color", UiTheme.GOOD if me.ready else UiTheme.MUTED)
	_status.text = status
	if Net.is_host() and not _action.disabled and _status_was != "" and _status_was != status:
		GameEvents.ui_sound.emit(&"ready")
	_status_was = status


func _refresh_pings() -> void:
	for card in _cards:
		card.show_ping()


func _on_action() -> void:
	if Net.is_host():
		if Net.start_blocker() == "":
			Net.start_match()
		return
	var ready_now: bool = not Net.players[Net.local_id()].ready
	if ready_now:
		GameEvents.ui_sound.emit(&"ready")
	Net.set_ready(ready_now)


func _pick_robot(index: int) -> void:
	Settings.put("robot", _robots[index].name)
	Net.set_blueprint(_robots[index])


func _edit_robot() -> void:
	# Otherwise the host could start while the player is still building.
	Net.set_ready(Net.is_host())
	App.goto(&"builder", {back = &"lobby"})


func _add_bot() -> void:
	for id in Net.players:
		if Net.players[id].bot:
			_bot_difficulty = Net.players[id].difficulty
	Net.add_bot(random_bot(), _bot_difficulty)


## Prefers a preset that is not in the room yet.
static func random_bot() -> RobotBlueprint:
	var used := PackedStringArray()
	for id in Net.players:
		used.append(str(Net.players[id].blueprint.get("name", "")))
	var presets := Presets.all()
	var fresh := presets.filter(func(bp: RobotBlueprint) -> bool: return not used.has(bp.name))
	return (presets if fresh.is_empty() else fresh).pick_random()
