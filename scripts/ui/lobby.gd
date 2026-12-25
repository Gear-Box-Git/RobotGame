extends Control
## The lobby screen. `App.args.mode` is "join", "host", "online" or "solo" for a fresh start from the menu;
## without it the room of the running session is shown, or the list of games when there is none.

var _title: Label
var _subtitle: Label
var _back: Button
var _body: MarginContainer
var _browse: LobbyBrowse
var _room: LobbyRoom
var _connecting: Control
var _connecting_label: Label
var _confirm: ConfirmationDialog
var _cancel_button: Button
var _connecting_for := 0.0


func _ready() -> void:
	theme = UiTheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	Net.joined.connect(_show_room)
	Net.hosted.connect(_show_room)
	Net.host_failed.connect(_show_browse)
	Net.join_failed.connect(_show_browse)
	Net.session_ended.connect(_show_browse)
	# Consumed, so that coming back from the builder or a match continues the session.
	var mode := str(App.args.get("mode", ""))
	App.args = {}
	match mode:
		"host":
			_host()
		"online":
			_show_browse("")
			_host_online()
		"solo":
			Net.start_solo()
			Net.add_bot(LobbyRoom.random_bot(), 1)
			_show_room()
		"join":
			Net.leave()
			_show_browse("")
		_:
			if Net.is_active():
				_show_room()
			else:
				_show_browse(Net.last_error)


func _exit_tree() -> void:
	Net.stop_discovery()
	if Net.is_connecting() or Net.is_opening():
		Net.leave()


func _process(delta: float) -> void:
	if _connecting.visible:
		_connecting_for += delta
		_connecting_label.visible_characters = _connecting_label.text.length() - 3 + int(_connecting_for * 3.0) % 4


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		if _connecting.visible:
			_cancel()
		else:
			_go_back()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiTheme.BG)
	# Faint hazard stripes along the top right.
	for i in 14:
		var x := size.x - 60.0 * i
		draw_colored_polygon(PackedVector2Array([Vector2(x, 0), Vector2(x + 26, 0), Vector2(x - 74, 100), Vector2(x - 100, 100)]),
			Color(UiTheme.ACCENT, 0.07 * (1.0 - i / 14.0)))
	draw_rect(Rect2(0, 99, size.x, 2), UiTheme.LINE)


func _build() -> void:
	resized.connect(queue_redraw)
	var frame := MarginContainer.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: StringName in [&"margin_left", &"margin_right"]:
		frame.add_theme_constant_override(side, 32)
	frame.add_theme_constant_override(&"margin_bottom", 24)
	add_child(frame)
	var layout := LobbyKit.column(20)
	frame.add_child(layout)
	var header := LobbyKit.row(20)
	header.custom_minimum_size.y = 100
	layout.add_child(header)
	_back = LobbyKit.button("‹  Back", _go_back)
	_back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_back)
	_title = LobbyKit.label("", &"Title", 38)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(_title)
	_subtitle = LobbyKit.label("", &"Value", 22, UiTheme.MUTED)
	_subtitle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_subtitle)
	_body = MarginContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(_body)

	_connecting = ColorRect.new()
	(_connecting as ColorRect).color = Color(UiTheme.BG, 0.85)
	_connecting.set_anchors_preset(Control.PRESET_FULL_RECT)
	_connecting.hide()
	add_child(_connecting)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_connecting.add_child(center)
	var content := LobbyKit.column(20)
	content.custom_minimum_size.x = 420
	_connecting_label = LobbyKit.label("", &"Label", 22)
	_connecting_label.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_connecting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_connecting_label)
	_cancel_button = LobbyKit.button("Cancel", _cancel)
	content.add_child(_cancel_button)
	center.add_child(LobbyKit.panel(LobbyKit.box(UiTheme.PANEL, UiTheme.ACCENT, 1, 28), content))

	_confirm = ConfirmationDialog.new()
	_confirm.title = "Close the room?"
	_confirm.dialog_text = "You are hosting. Leaving sends everyone else out."
	_confirm.ok_button_text = "Close room"
	_confirm.confirmed.connect(_leave_room)
	add_child(_confirm)
	Net.players_changed.connect(_refresh_header)


func _clear_body() -> void:
	_connecting.hide()
	if _browse != null:
		_browse.queue_free()
		_browse = null
	if _room != null:
		_room.queue_free()
		_room = null


func _show_browse(error: String) -> void:
	_confirm.hide()
	if _browse == null:
		_clear_body()
		_browse = LobbyBrowse.new()
		_browse.join_requested.connect(_join)
		_browse.code_entered.connect(_join_code)
		_browse.host_requested.connect(_host)
		_browse.host_online_requested.connect(_host_online)
		_body.add_child(_browse)
		_browse.focus_first()
	_connecting.hide()
	_browse.show_error(error)
	if error != "":
		GameEvents.ui_sound.emit(&"error")
	Net.start_discovery()
	_title.text = "Join a game"
	_subtitle.text = ""
	_back.text = "‹  Menu"


func _show_room() -> void:
	Net.stop_discovery()
	_clear_body()
	_confirm.hide()
	_room = LobbyRoom.new()
	_body.add_child(_room)
	_room.focus_first()
	_back.text = "‹  Leave"
	_refresh_header()


func _refresh_header() -> void:
	if _room == null or not Net.players.has(1):
		return
	if Net.is_solo():
		_title.text = "Fight bots"
	else:
		_title.text = "Your game" if Net.is_host() else "%s's game" % Net.players[1].name
	_subtitle.text = "%d of %d places taken" % [Net.players.size(), Net.MAX_PLAYERS]


func _host() -> void:
	if Net.host(Net.host_port) == OK:
		_show_room()
	else:
		_show_browse(Net.last_error)


func _host_online() -> void:
	_show_progress("Opening a room on the internet...")
	Net.host_online(Net.host_port)


func _join(address: String, port: int) -> void:
	_show_progress("Connecting to %s..." % address)
	Net.join(address, port)


func _join_code(code: String) -> void:
	_show_progress("Looking for room %s..." % RoomCode.pretty(code))
	Net.join_code(code)


func _show_progress(text: String) -> void:
	_browse.show_error("")
	_connecting_label.text = text
	_connecting_for = 0.0
	_connecting.show()
	_cancel_button.grab_focus()


func _cancel() -> void:
	Net.leave()
	_connecting.hide()
	_browse.focus_first()


func _go_back() -> void:
	if _room != null and Net.is_host() and not multiplayer.get_peers().is_empty():
		_confirm.popup_centered()
	else:
		_leave_room()


func _leave_room() -> void:
	Net.leave()
	App.goto(&"menu")
