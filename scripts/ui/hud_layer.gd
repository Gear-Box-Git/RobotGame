class_name HudLayer
extends HudWidget
## One separately redrawn piece of a widget. The widget calls `redraw_for`, `paint` draws from `look`.

var paint: Callable


func _ready() -> void:
	set_process(false)


func _draw() -> void:
	if not look.is_empty():
		paint.call(self)
