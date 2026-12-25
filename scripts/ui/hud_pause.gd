class_name HudPause
extends PanelContainer
## The pause menu: resume, settings, leave.

signal closed

var hud: Hud
var resume: Button
var leave: Button

var _menu: PanelContainer
var _note: Label
var _settings_button: Button
var _center: CenterContainer
var _settings: SettingsPanel
var _confirming := false


func _ready() -> void:
	visible = false
	theme_type_variation = &"Scrim"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_center = CenterContainer.new()
	add_child(_center)
	_menu = PanelContainer.new()
	_menu.theme_type_variation = &"Card"
	_menu.custom_minimum_size.x = 440
	_center.add_child(_menu)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 12)
	_menu.add_child(column)
	var title := Label.new()
	title.name = "Title"
	title.text = "PAUSED"
	title.theme_type_variation = &"Title"
	column.add_child(title)
	_note = Label.new()
	_note.theme_type_variation = &"Muted"
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_note)
	resume = _entry(column, "RESUME", func() -> void: closed.emit())
	_settings_button = _entry(column, "SETTINGS", _open_settings)
	leave = _entry(column, "LEAVE MATCH", _on_leave)
	UiTheme.wire_sounds(self)


func _entry(column: Container, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = text.capitalize().replace(" ", "")
	button.text = text
	button.theme_type_variation = &"NavButton"
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(action)
	column.add_child(button)
	return button


func open() -> void:
	_close_settings()
	_set_confirming(false)
	visible = true
	resume.grab_focus()


## Escape: closes the settings first, then the menu.
func back() -> void:
	if _settings != null:
		_settings.close()
	else:
		closed.emit()


func _set_confirming(on: bool) -> void:
	_confirming = on
	var alone := hud.is_offline() and hud.is_host()
	leave.text = "SURE? PRESS AGAIN" if on else ("BACK TO THE " + hud.way_out().to_upper()) if alone \
		else "END MATCH" if hud.is_host() else "LEAVE MATCH"
	leave.add_theme_color_override(&"font_color", UiTheme.BAD if on else UiTheme.TEXT)
	leave.add_theme_color_override(&"font_focus_color", UiTheme.BAD if on else UiTheme.TEXT)
	var others := 0
	for id: int in Net.players:
		others += int(id != hud.local_id() and not Net.players[id].get("bot", false))
	if on and hud.is_host() and others > 0:
		_note.text = "You are the host. This ends the match and takes everyone back to the lobby."
	elif on:
		_note.text = "This match will not count." if hud.is_host() else "The others play on without you."
	elif hud.state() == Match.State.MATCH_END:
		_note.text = "The match is over."
	elif hud.is_offline():
		_note.text = "The match waits for you."
	else:
		_note.text = "The match keeps running while this menu is open."
	(_menu.find_child("Title", true, false) as Label).text = "PAUSED" if hud.is_offline() else "MENU"


func _on_leave() -> void:
	if _confirming:
		hud.request_leave()
	else:
		_set_confirming(true)


func _open_settings() -> void:
	_set_confirming(false)
	_menu.visible = false
	_settings = SettingsPanel.new()
	_settings.closed.connect(func() -> void:
		_close_settings()
		_settings_button.grab_focus())
	_center.add_child(_settings)


func _close_settings() -> void:
	if _settings != null:
		_settings.queue_free()
		_settings = null
	_menu.visible = true
