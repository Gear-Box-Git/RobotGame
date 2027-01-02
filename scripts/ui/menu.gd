extends Control
## The menu screen. `App.args.message` shows as a notice, for example after a lost connection.

var _stage: MenuStage
var _nav: VBoxContainer
var _first: Button
var _name_edit: LineEdit
## Open settings or licences.
var _panel: Control
var _panel_opener: Control
var _notice: Control


func _ready() -> void:
	theme = UiTheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	SettingsApply.install(get_tree())
	var bp := Garage.selected()
	_stage = MenuStage.new()
	add_child(_stage)
	_stage.show_robot(bp)
	_build_shade()
	_build_nav()
	_build_pilot()
	_build_robot_card(bp)
	UiTheme.wire_sounds(self)
	var message := str(App.args.get("message", ""))
	if message != "":
		_show_notice(message)
	else:
		_first.grab_focus()


func _gui_input(event: InputEvent) -> void:
	_stage.handle_input(event)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		if _panel != null:
			_close_panel()
		elif _notice != null:
			_dismiss_notice()
		else:
			return
		get_viewport().set_input_as_handled()


## Darkens the left side under the menu and the bottom under the robot card.
func _build_shade() -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(UiTheme.BG, 0.96))
	gradient.set_color(1, Color(UiTheme.BG, 0.0))
	gradient.add_point(0.55, Color(UiTheme.BG, 0.72))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 256
	texture.height = 4
	var shade := TextureRect.new()
	shade.texture = texture
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	shade.offset_right = 640


func _build_nav() -> void:
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 72 if side == "left" else 56)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.custom_minimum_size.x = 400
	margin.add_child(column)
	column.add_child(MenuLogo.new())
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(gap)
	_nav = VBoxContainer.new()
	_nav.add_theme_constant_override(&"separation", 12)
	column.add_child(_nav)
	_first = _entry("PLAY VS BOTS", func() -> void: App.goto(&"lobby", {mode = "solo"}))
	_entry("HOST ONLINE GAME", func() -> void: App.goto(&"lobby", {mode = "online"}))
	_entry("HOST LAN GAME", func() -> void: App.goto(&"lobby", {mode = "host"}))
	_entry("JOIN GAME", func() -> void: App.goto(&"lobby", {mode = "join"}))
	_entry("GARAGE", func() -> void: App.goto(&"builder"))
	_entry("SETTINGS", func() -> void: _open_panel(SettingsPanel.new()))
	_entry("QUIT", func() -> void: get_tree().quit())
	var buttons := _nav.get_children()
	(buttons[0] as Control).focus_neighbor_top = (buttons[-1] as Control).get_path()
	(buttons[-1] as Control).focus_neighbor_bottom = (buttons[0] as Control).get_path()
	var bottom := Control.new()
	bottom.custom_minimum_size.y = 90
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(bottom)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override(&"separation", 24)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(footer)
	var version := Label.new()
	version.text = "Version %s" % ProjectSettings.get_setting("application/config/version", "")
	version.theme_type_variation = &"Muted"
	footer.add_child(version)
	var licences := LinkButton.new()
	licences.name = "Licences"
	licences.text = "Licences"
	licences.focus_mode = Control.FOCUS_ALL
	licences.add_theme_font_size_override(&"font_size", UiTheme.SIZE_SMALL)
	licences.pressed.connect(func() -> void:
		_save_name()
		_open_panel(LicencesPanel.new()))
	footer.add_child(licences)


func _entry(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = text.capitalize().replace(" ", "")
	button.text = text
	button.theme_type_variation = &"NavButton"
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(func() -> void:
		_save_name()
		action.call())
	_nav.add_child(button)
	return button


func _build_pilot() -> void:
	var card := PanelContainer.new()
	card.theme_type_variation = &"Card"
	add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	card.offset_right = -48
	card.offset_top = 48
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 14)
	card.add_child(row)
	var label := Label.new()
	label.text = "PILOT"
	label.theme_type_variation = &"Kicker"
	row.add_child(label)
	_name_edit = LineEdit.new()
	_name_edit.name = "PlayerName"
	_name_edit.text = Settings.value("player_name")
	_name_edit.max_length = RobotBlueprint.NAME_LENGTH
	_name_edit.custom_minimum_size.x = 260
	_name_edit.placeholder_text = "Your name"
	_name_edit.tooltip_text = "The name other players see"
	_name_edit.text_submitted.connect(func(_text: String) -> void:
		_save_name()
		_first.grab_focus())
	_name_edit.focus_exited.connect(_save_name)
	row.add_child(_name_edit)


func _build_robot_card(bp: RobotBlueprint) -> void:
	var card := PanelContainer.new()
	card.theme_type_variation = &"Card"
	add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	card.offset_right = -48
	card.offset_bottom = -48
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 28)
	card.add_child(row)
	var who := VBoxContainer.new()
	who.add_theme_constant_override(&"separation", 0)
	row.add_child(who)
	var kicker := Label.new()
	kicker.text = "YOUR ROBOT"
	kicker.theme_type_variation = &"Kicker"
	who.add_child(kicker)
	var title := Label.new()
	title.name = "RobotName"
	title.text = bp.name
	title.theme_type_variation = &"Heading"
	who.add_child(title)
	var health := 0.0
	var weapons := 0
	for part in bp.parts:
		health += part.def().hp
		weapons += int(part.def().category == PartDef.Category.WEAPON)
	for fact: Array in [["PARTS", str(bp.parts.size())], ["WEAPONS", str(weapons)],
			["ARMOR", str(roundi(health))], ["WEIGHT", "%d kg" % roundi(bp.total_mass())]]:
		var box := VBoxContainer.new()
		box.add_theme_constant_override(&"separation", 0)
		box.alignment = BoxContainer.ALIGNMENT_END
		row.add_child(box)
		var caption := Label.new()
		caption.text = fact[0]
		caption.theme_type_variation = &"Muted"
		box.add_child(caption)
		var figure := Label.new()
		figure.text = fact[1]
		figure.theme_type_variation = &"Value"
		figure.add_theme_font_size_override(&"font_size", 22)
		box.add_child(figure)
	var change := Button.new()
	change.name = "ChangeRobot"
	change.text = "Change"
	change.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	change.tooltip_text = "Pick or build a robot in the garage"
	change.pressed.connect(func() -> void: App.goto(&"builder"))
	row.add_child(change)


func _save_name() -> void:
	var text := _name_edit.text.strip_edges().strip_escapes().left(RobotBlueprint.NAME_LENGTH)
	if text == "":
		text = Settings.value("player_name")
	_name_edit.text = text
	if text != Settings.value("player_name"):
		Settings.put("player_name", text)


## `panel` has a `closed` signal.
func _open_panel(panel: Control) -> void:
	if _panel != null:
		panel.free()
		return
	_panel_opener = get_viewport().gui_get_focus_owner()
	panel.connect(&"closed", _close_panel)
	_panel = _dialog(panel)


func _close_panel() -> void:
	if _panel == null:
		return
	_name_edit.text = Settings.value("player_name")
	_panel.queue_free()
	_panel = null
	_block_background(false)
	if is_instance_valid(_panel_opener):
		_panel_opener.grab_focus()
	else:
		_first.grab_focus()


func _show_notice(message: String) -> void:
	var card := PanelContainer.new()
	card.theme_type_variation = &"Card"
	card.custom_minimum_size.x = 520
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 18)
	card.add_child(column)
	var title := Label.new()
	title.text = "NOTICE"
	title.theme_type_variation = &"Kicker"
	column.add_child(title)
	var text := Label.new()
	text.name = "Message"
	text.text = message
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(text)
	var ok := Button.new()
	ok.name = "Dismiss"
	ok.text = "OK"
	ok.theme_type_variation = &"PrimaryButton"
	ok.size_flags_horizontal = Control.SIZE_SHRINK_END
	ok.custom_minimum_size.x = 140
	ok.pressed.connect(_dismiss_notice)
	column.add_child(ok)
	UiTheme.wire_sounds(card)
	_notice = _dialog(card)
	ok.grab_focus()


func _dismiss_notice() -> void:
	App.args.erase("message")
	if _notice != null:
		_notice.queue_free()
		_notice = null
	_block_background(false)
	_first.grab_focus()


## Centres `content` over a dimmed screen and keeps keyboard focus inside it.
func _dialog(content: Control) -> Control:
	_block_background(true)
	var scrim := PanelContainer.new()
	scrim.theme_type_variation = &"Scrim"
	add_child(scrim)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	scrim.add_child(center)
	center.add_child(content)
	return scrim


func _block_background(blocked: bool) -> void:
	for child in get_children():
		if child is Control:
			(child as Control).focus_behavior_recursive = \
				Control.FOCUS_BEHAVIOR_DISABLED if blocked else Control.FOCUS_BEHAVIOR_INHERITED
