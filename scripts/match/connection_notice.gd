class_name ConnectionNotice
extends CanvasLayer
## Tells a client that the host has gone quiet, so that a frozen fight is not taken for a broken
## game. Net ends the session by itself when the silence lasts.

## Seconds without a snapshot. Shorter gaps are common on Wi-Fi and pass unnoticed.
const PATIENCE := 1.2

var game: Match

var _panel: PanelContainer
var _detail: Label


func _init() -> void:
	# Below the HUD, whose menu must stay usable.
	layer = 9


func _ready() -> void:
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.theme = UiTheme.get_theme()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_panel.anchor_top = 0.27
	_panel.anchor_bottom = 0.27
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var lines := VBoxContainer.new()
	_panel.add_child(lines)
	_add_label(lines, "CONNECTION PROBLEM", &"title", 34, UiTheme.BAD)
	_detail = _add_label(lines, "", &"body", 20, UiTheme.TEXT)


func _add_label(parent: Control, text: String, style: StringName, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override(&"font", UiTheme.font(style))
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	parent.add_child(label)
	return label


func is_shown() -> bool:
	return _panel.visible


func _process(_delta: float) -> void:
	var silence := game.replicator.silence
	_panel.visible = silence > PATIENCE and not game.closing
	if _panel.visible:
		_detail.text = "Nothing from the host for %d s. Waiting for it to come back…" % floori(silence)
