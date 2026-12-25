class_name HudResults
extends Control
## Buttons under the final scoreboard.

var hud: Hud
var rematch: Button
var leave: Button

var _column: VBoxContainer


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_column = VBoxContainer.new()
	add_child(_column)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", 18)
	_column.add_child(row)
	rematch = Button.new()
	rematch.name = "Rematch"
	rematch.text = "REMATCH"
	rematch.theme_type_variation = &"PrimaryButton"
	rematch.custom_minimum_size.x = 220
	rematch.pressed.connect(func() -> void: hud.request_rematch())
	row.add_child(rematch)
	leave = Button.new()
	leave.name = "Leave"
	leave.text = "Leave match"
	leave.custom_minimum_size.x = 220
	leave.size_flags_vertical = Control.SIZE_FILL
	leave.pressed.connect(func() -> void: hud.request_leave())
	row.add_child(leave)
	var note := Label.new()
	note.name = "Note"
	note.text = "Only the host can start a rematch. Stay here to join it."
	note.theme_type_variation = &"Muted"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_column.add_child(note)
	UiTheme.wire_sounds(self)
	visibility_changed.connect(_refresh)
	_refresh()


func focus_first() -> void:
	_refresh()
	if is_visible_in_tree():
		(leave if rematch.disabled else rematch).grab_focus()


func _refresh() -> void:
	var host := hud.is_host()
	rematch.disabled = not host
	leave.text = "Back to the " + hud.way_out() if host else "Leave match"
	rematch.focus_mode = Control.FOCUS_ALL if host else Control.FOCUS_NONE
	rematch.tooltip_text = "" if host else "Only the host can start a rematch"
	(_column.get_node("Note") as Label).visible = not host


func _process(_delta: float) -> void:
	if visible:
		var table := hud._scoreboard.table_rect()
		_column.size = _column.get_combined_minimum_size()
		_column.position = Vector2((size.x - _column.size.x) * 0.5, minf(table.end.y + 24.0, size.y - _column.size.y - 20.0))
