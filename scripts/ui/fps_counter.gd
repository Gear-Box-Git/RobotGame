class_name FpsCounter
extends CanvasLayer
## Frames per second in the bottom right corner of every screen, when the player wants it.

const INTERVAL := 0.5

var _label: Label
var _frames := 0
var _since := 0
var _slowest := 0
var _last := 0


func _init() -> void:
	name = "FpsCounter"
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_label = Label.new()
	_label.theme = UiTheme.get_theme()
	_label.add_theme_font_size_override(&"font_size", 13)
	_label.add_theme_stylebox_override(&"normal", UiTheme.box(Color(UiTheme.BG, 0.8), Color.TRANSPARENT, 0, 0, Vector2(8, 1)))
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_label)
	Settings.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	visible = Settings.value("show_fps")
	set_process(visible)
	_frames = 0
	_slowest = 0
	_last = Time.get_ticks_usec()
	_since = _last


func _process(_delta: float) -> void:
	# Real time: the frame delta is smoothed and capped.
	var now := Time.get_ticks_usec()
	_frames += 1
	_slowest = maxi(_slowest, now - _last)
	_last = now
	if now - _since >= INTERVAL * 1000000.0:
		_label.text = "%d FPS   slowest %.1f ms" % [roundi(_frames * 1000000.0 / (now - _since)), _slowest / 1000.0]
		_frames = 0
		_slowest = 0
		_since = now
