class_name MenuLogo
extends Control
## The game's name with the emblem from icon.svg.

const TEXT_SIZE := 62


func _init() -> void:
	custom_minimum_size = Vector2(430, 150)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	draw_emblem(self, Rect2(0, 8, 96, 96))
	var font := UiTheme.font(&"title")
	draw_string(font, Vector2(112, 56), "LAST BOT", HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, UiTheme.TEXT)
	draw_string(font, Vector2(112, 110), "RUNNING", HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, UiTheme.ACCENT)
	draw_string(UiTheme.font(&"display"), Vector2(2, 142), "BUILD IT.  DRIVE IT.  WRECK THEM.",
		HORIZONTAL_ALIGNMENT_LEFT, -1, UiTheme.SIZE_SMALL, UiTheme.MUTED)


## The robot head, drawn in a 0..64 square scaled into `rect`. Keep in step with icon.svg.
static func draw_emblem(canvas: CanvasItem, rect: Rect2) -> void:
	canvas.draw_set_transform(rect.position, 0.0, rect.size / 64.0)
	_shape(canvas, UiTheme.PANEL, [10, 2, 62, 2, 62, 54, 54, 62, 2, 62, 2, 10])
	_shape(canvas, UiTheme.MUTED, [30, 7, 34, 7, 34, 16, 30, 16])
	_shape(canvas, UiTheme.ACCENT, [28, 5, 36, 5, 36, 10, 28, 10])
	_shape(canvas, UiTheme.MUTED, [6, 28, 13, 25, 13, 43, 6, 40])
	_shape(canvas, UiTheme.MUTED, [58, 28, 51, 25, 51, 43, 58, 40])
	_shape(canvas, UiTheme.ACCENT, [19, 15, 45, 15, 52, 22, 52, 44, 43, 55, 21, 55, 12, 44, 12, 22])
	_shape(canvas, Color("c9560a"), [12, 38, 52, 38, 52, 44, 43, 55, 21, 55, 12, 44])
	_shape(canvas, UiTheme.BG, [16, 24, 48, 24, 48, 31, 43, 36, 21, 36, 16, 31])
	_shape(canvas, UiTheme.TEXT, [20, 27, 29, 29, 29, 33, 22, 33])
	_shape(canvas, UiTheme.TEXT, [44, 27, 35, 29, 35, 33, 42, 33])
	for x: int in [22, 28, 34, 40]:
		_shape(canvas, UiTheme.BG, [x, 43, x + 3, 43, x + 3, 50, x, 50])
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _shape(canvas: CanvasItem, color: Color, points: Array) -> void:
	var polygon := PackedVector2Array()
	for i in range(0, points.size(), 2):
		polygon.append(Vector2(points[i], points[i + 1]))
	canvas.draw_colored_polygon(polygon, color)
