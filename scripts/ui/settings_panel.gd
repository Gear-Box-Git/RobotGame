class_name SettingsPanel
extends PanelContainer
## Every preference plus the list of controls. Used by the menu and the pause menu.
## Changes take effect at once; `closed` fires when the player is done.

signal closed

const ACTION_NAMES := {
	&"forward": "Drive forward",
	&"back": "Reverse",
	&"left": "Turn left",
	&"right": "Turn right",
	&"fire_primary": "Fire primary weapons",
	&"fire_secondary": "Secondary weapons, or zoom",
	&"boost": "Boost thrusters",
	&"self_right": "Flip back upright",
	&"scoreboard": "Show scoreboard (hold)",
	&"help": "Show or hide the controls",
	&"pause": "Pause menu",
}
const LABEL_WIDTH := 230.0
const QUALITY_HINTS: Array[String] = [
	"Fastest. For laptops without a graphics card. Still slow? Turn shadows off too.",
	"For most PCs. Choose Low if the game does not run smoothly.",
	"Smoothest edges, softest shadows. For PCs with a graphics card.",
]

var _tabs: TabContainer
var _name_edit: LineEdit


func _init() -> void:
	theme_type_variation = &"Card"
	custom_minimum_size = Vector2(780, 640)


func _ready() -> void:
	SettingsApply.install(get_tree())
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 16)
	add_child(column)
	var title := Label.new()
	title.text = "SETTINGS"
	title.theme_type_variation = &"Heading"
	column.add_child(title)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_tabs)

	var general := _page("Game")
	_name_edit = LineEdit.new()
	_name_edit.max_length = RobotBlueprint.NAME_LENGTH
	_name_edit.text = Settings.value("player_name")
	_name_edit.text_submitted.connect(func(_text: String) -> void: _save_name())
	_name_edit.focus_exited.connect(_save_name)
	_row(general, "Player name", _name_edit)
	_slider(general, "Mouse sensitivity", "mouse_sensitivity", 0.1, 3.0, 0.05,
		func(v: float) -> String: return "%.2f" % v)
	_toggle(general, "Invert vertical look", "invert_y")

	var percent := func(v: float) -> String: return "%d%%" % roundi(v * 100.0)
	var audio := _page("Audio")
	_slider(audio, "Master volume", "volume_master", 0.0, 1.0, 0.05, percent)
	_slider(audio, "Effects", "volume_sfx", 0.0, 1.0, 0.05, percent)
	_slider(audio, "Music", "volume_music", 0.0, 1.0, 0.05, percent)

	var video := _page("Video")
	_toggle(video, "Fullscreen", "fullscreen")
	_quality(video)
	_toggle(video, "Shadows", "shadows")
	_toggle(video, "Show frames per second", "show_fps")

	_build_controls(_page("Controls"))

	var licences := LicencesText.new()
	licences.name = "Licences"
	_tabs.add_child(licences)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(footer)
	var done := Button.new()
	done.name = "Done"
	done.text = "DONE"
	done.theme_type_variation = &"PrimaryButton"
	done.custom_minimum_size.x = 160
	done.pressed.connect(close)
	footer.add_child(done)
	UiTheme.wire_sounds(self)
	focus_first()


func focus_first() -> void:
	_tabs.get_tab_bar().grab_focus()


func show_tab(index: int) -> void:
	_tabs.current_tab = index


func close() -> void:
	_save_name()
	closed.emit()


## "Shift" or "Left mouse / E" for an action, read from the bindings in Settings.
static func binding_text(action: StringName, first_only := false) -> String:
	var names := PackedStringArray()
	for binding: Variant in Settings.BINDINGS.get(action, []):
		if binding is String:
			var button := int((binding as String).get_slice(":", 1))
			names.append({1: "Left mouse", 2: "Right mouse", 3: "Middle mouse"}.get(button, "Mouse %d" % button))
		else:
			names.append(OS.get_keycode_string(binding))
		if first_only:
			break
	return " / ".join(names)


func _save_name() -> void:
	var text := _name_edit.text.strip_edges().strip_escapes().left(RobotBlueprint.NAME_LENGTH)
	if text == "":
		text = Settings.value("player_name")
	_name_edit.text = text
	if text != Settings.value("player_name"):
		Settings.put("player_name", text)


func _page(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_tabs.add_child(scroll)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override(&"separation", 14)
	scroll.add_child(page)
	return page


func _row(page: Container, text: String, control: Control, value_label: Label = null) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 42
	row.add_theme_constant_override(&"separation", 16)
	page.add_child(row)
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = LABEL_WIDTH
	row.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(control)
	if value_label != null:
		value_label.theme_type_variation = &"Value"
		value_label.custom_minimum_size.x = 70
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value_label)


func _slider(page: Container, text: String, key: String, low: float, high: float, step: float,
		format: Callable) -> void:
	var slider := HSlider.new()
	slider.name = key
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = Settings.value(key)
	var value_label := Label.new()
	value_label.text = format.call(slider.value)
	slider.value_changed.connect(func(v: float) -> void:
		value_label.text = format.call(v)
		Settings.put(key, v))
	_row(page, text, slider, value_label)


func _quality(page: Container) -> void:
	var choice := HBoxContainer.new()
	choice.name = "graphics"
	choice.add_theme_constant_override(&"separation", 8)
	_row(page, "Graphics quality", choice)
	var hint := Label.new()
	hint.theme_type_variation = &"Muted"
	page.add_child(hint)
	var group := ButtonGroup.new()
	for i in Quality.NAMES.size():
		var button := Button.new()
		button.name = Quality.NAMES[i]
		button.text = Quality.NAMES[i]
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.button_pressed = i == Quality.level()
		button.pressed.connect(func() -> void:
			Settings.put("graphics", i)
			hint.text = QUALITY_HINTS[i])
		choice.add_child(button)
	hint.text = QUALITY_HINTS[Quality.level()]


func _toggle(page: Container, text: String, key: String) -> void:
	var toggle := CheckButton.new()
	toggle.name = key
	toggle.text = text
	toggle.custom_minimum_size.y = 42
	toggle.button_pressed = Settings.value(key)
	toggle.toggled.connect(func(on: bool) -> void: Settings.put(key, on))
	page.add_child(toggle)


func _build_controls(page: Container) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 30)
	grid.add_theme_constant_override(&"v_separation", 8)
	page.add_child(grid)
	for action: StringName in Settings.BINDINGS:
		var label := Label.new()
		label.text = ACTION_NAMES.get(action, String(action).capitalize())
		label.custom_minimum_size.x = LABEL_WIDTH + 20
		grid.add_child(label)
		var keys := HBoxContainer.new()
		grid.add_child(keys)
		for text in binding_text(action).split(" / "):
			var cap := PanelContainer.new()
			cap.add_theme_stylebox_override(&"panel", UiTheme.box(UiTheme.RAISED, UiTheme.FAINT, 1, 5, Vector2(12, 2)))
			var key_label := Label.new()
			key_label.text = text
			key_label.theme_type_variation = &"Value"
			key_label.add_theme_font_size_override(&"font_size", UiTheme.SIZE_SMALL)
			cap.add_child(key_label)
			keys.add_child(cap)
	var aim := Label.new()
	aim.text = "Aim with the mouse. Turrets follow the crosshair."
	aim.theme_type_variation = &"Muted"
	page.add_child(aim)
