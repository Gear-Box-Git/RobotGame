class_name LobbyBrowse
extends VBoxContainer
## Choosing a game: a room code from a friend, one found on the LAN, an address typed by hand, or hosting one.

signal join_requested(address: String, port: int)
## A code that RoomCode.clean() accepted.
signal code_entered(code: String)
signal host_requested
signal host_online_requested

var _rows: VBoxContainer
var _searching: Control
var _searching_label: Label
var _code: LineEdit
var _address: LineEdit
var _error_panel: PanelContainer
var _error: Label
var _age := 0.0


func _init() -> void:
	add_theme_constant_override(&"separation", 18)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_error = LobbyKit.paragraph("", UiTheme.TEXT, 18)
	_error_panel = LobbyKit.panel(LobbyKit.box(Color(UiTheme.BAD, 0.16), UiTheme.BAD, 1), _error)
	_error_panel.hide()
	add_child(_error_panel)
	var split := LobbyKit.row(20)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)

	var list := LobbyKit.column()
	_searching = CenterContainer.new()
	_searching.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var searching_text := LobbyKit.column(8)
	_searching_label = LobbyKit.label("", &"Label", 22)
	_searching_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	searching_text.add_child(_searching_label)
	var help := LobbyKit.paragraph("Games on the same network show up here by themselves. "
		+ "If a friend is hosting at your place and you see nothing, type the address shown on their screen.")
	help.custom_minimum_size.x = 520
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	searching_text.add_child(help)
	_searching.add_child(searching_text)
	list.add_child(_searching)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rows = LobbyKit.column(8)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	list.add_child(scroll)
	list.add_child(LobbyKit.paragraph("Nothing works? The first time, Windows asks whether Last Bot Running may use the network. "
		+ "Allow it on every PC. If you missed the question: Windows Security › Firewall › Allow an app."))
	var games := LobbyKit.section("Games on your network", list)
	games.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(games)

	var side := LobbyKit.column(20)
	side.custom_minimum_size.x = 420
	split.add_child(side)
	var online := LobbyKit.column(12)
	online.add_child(LobbyKit.paragraph("Type the room code your friend sees after choosing Host online game."))
	_code = LineEdit.new()
	_code.placeholder_text = "K7QM-4XBD"
	_code.max_length = 20
	_code.add_theme_font_size_override(&"font_size", 26)
	_code.text_submitted.connect(func(_text: String) -> void: _join_with_code())
	_code.text_changed.connect(func(_text: String) -> void: show_error(""))
	online.add_child(_code)
	online.add_child(LobbyKit.button("Join with code", _join_with_code, &"PrimaryButton"))
	side.add_child(LobbyKit.section("Join over the internet", online))
	var manual := LobbyKit.column(12)
	_address = LineEdit.new()
	_address.placeholder_text = "192.168.1.20"
	_address.max_length = 80
	_address.text_submitted.connect(func(_text: String) -> void: _join_typed())
	_address.text_changed.connect(func(_text: String) -> void: show_error(""))
	manual.add_child(_address)
	manual.add_child(LobbyKit.button("Join this address", _join_typed))
	side.add_child(LobbyKit.section("Join by address", manual))
	var hosting := LobbyKit.column(12)
	hosting.add_child(LobbyKit.paragraph("Open a room on this PC. Up to %d players and bots." % Net.MAX_PLAYERS))
	var choices := LobbyKit.row(12)
	for choice: Array in [["Host online", host_online_requested], ["Host on LAN", host_requested]]:
		var button := LobbyKit.button(choice[0], (choice[1] as Signal).emit)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choices.add_child(button)
	hosting.add_child(choices)
	side.add_child(LobbyKit.section("Or start your own", hosting))


func _ready() -> void:
	_address.text = Settings.value("last_ip")
	Net.hosts_changed.connect(_refresh)
	visibility_changed.connect(_refresh)
	_refresh()


func _process(delta: float) -> void:
	if _searching.is_visible_in_tree():
		_age += delta
		_searching_label.text = ("Looking for games" + ".".repeat(int(_age * 2.0) % 4)).rpad(20) if Net.can_discover() \
			else "Cannot search from this copy"


func focus_first() -> void:
	_code.grab_focus()


func show_error(message: String) -> void:
	_error.text = message
	_error_panel.visible = message != ""


func _join_with_code() -> void:
	var code := RoomCode.clean(_code.text)
	if code == "":
		GameEvents.ui_sound.emit(&"error")
		show_error("A room code has %d letters and digits, for example K7QM-4XBD. It never holds I, O, 0 or 1." % RoomCode.LENGTH)
		return
	_code.text = RoomCode.pretty(code)
	code_entered.emit(code)


func _join_typed() -> void:
	var text := _address.text.strip_edges()
	if text == "":
		GameEvents.ui_sound.emit(&"error")
		show_error("Type the address of the PC that is hosting, for example 192.168.1.20.")
		return
	Settings.put("last_ip", text)
	join_requested.emit(text, Net.PORT)


func _refresh() -> void:
	_searching.visible = Net.hosts.is_empty()
	(_rows.get_parent() as Control).visible = not Net.hosts.is_empty()
	while _rows.get_child_count() < Net.hosts.size():
		_rows.add_child(_make_row(_rows.get_child_count()))
	for i in _rows.get_child_count():
		var entry := _rows.get_child(i) as Control
		entry.visible = i < Net.hosts.size()
		if entry.visible:
			_update_row(entry, Net.hosts[i])


func _make_row(index: int) -> Control:
	var line := LobbyKit.row(18)
	var text := LobbyKit.column(2)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title := LobbyKit.label("", &"Label", 22)
	title.name = "Title"
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.add_child(title)
	var detail := LobbyKit.label("", &"Muted", 16, UiTheme.MUTED)
	detail.name = "Detail"
	text.add_child(detail)
	line.add_child(text)
	var state := LobbyKit.label("", &"Kicker", 16)
	state.name = "State"
	state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(state)
	var join := LobbyKit.button("Join", func() -> void:
		if index < Net.hosts.size():
			join_requested.emit(Net.hosts[index].ip, Net.hosts[index].port), &"PrimaryButton")
	join.name = "Join"
	join.custom_minimum_size.x = 120
	join.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(join)
	var out := LobbyKit.panel(LobbyKit.box(UiTheme.PANEL.lightened(0.06), UiTheme.LINE, 1, 14), line)
	for named: Control in [title, detail, state, join]:
		named.owner = out
		named.unique_name_in_owner = true
	return out


func _update_row(row: Control, host: Dictionary) -> void:
	(row.get_node("%Title") as Label).text = "%s's game" % host.name
	(row.get_node("%Detail") as Label).text = "%d of %d players   ·   %s" % [host.players, host.max_players, host.ip]
	var blocker := ""
	if not host.compatible:
		blocker = "Other version"
	elif host.in_match:
		blocker = "In a match"
	elif host.players >= host.max_players:
		blocker = "Full"
	var state := row.get_node("%State") as Label
	state.text = "Open" if blocker == "" else blocker
	state.add_theme_color_override(&"font_color", UiTheme.GOOD if blocker == "" else UiTheme.MUTED)
	(row.get_node("%Join") as Button).disabled = blocker != ""
