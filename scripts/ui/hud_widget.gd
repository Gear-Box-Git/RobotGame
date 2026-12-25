class_name HudWidget
extends Control
## Base for the drawn pieces of the HUD: fills the screen, ignores the mouse.
##
## Drawing costs far more than deciding what to draw, so a widget lists what its picture depends
## on in `look` every frame and draws again only when that list changes. Parts of a widget that
## change at different times each get a layer.

const EDGE := 28.0
const BACKING := Color(0.055, 0.067, 0.086, 0.78)

var hud: Hud
## What the current picture was drawn from. Empty means nothing is shown.
var look: Array = []

var _layers: Array[HudLayer] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# After the camera has moved.
	process_priority = 20


func _process(delta: float) -> void:
	_advance(delta)
	if is_visible_in_tree():
		_refresh()


## Moves timers and animations on, also while the widget is hidden.
func _advance(_delta: float) -> void:
	pass


## Passes what is on screen now to `redraw_for`, here and on the layers.
func _refresh() -> void:
	pass


func redraw_for(now: Array) -> void:
	if now != look:
		look = now
		queue_redraw()


## Shows nothing, here and on every layer.
func blank() -> void:
	redraw_for([])
	for layer in _layers:
		layer.redraw_for([])


## Adds a layer. `paint` takes the layer and draws on it from its `look`.
func add_layer(paint: Callable, below := false) -> HudLayer:
	var layer := HudLayer.new()
	layer.paint = paint
	layer.hud = hud
	layer.show_behind_parent = below
	add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layers.append(layer)
	return layer


## Draws text with its baseline at `at`. align -1 left, 0 centre, 1 right of `at`. Returns the width.
func label(at: Vector2, text: String, style: StringName, font_size: int, color: Color, align := -1,
		outline := 0, max_width := 0.0) -> float:
	var font := UiTheme.font(style)
	if max_width > 0.0:
		text = fit(text, style, font_size, max_width)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	at.x -= width * (align + 1) * 0.5
	if outline > 0:
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline,
			Color(0.03, 0.035, 0.05, 0.85 * color.a))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	return width


static func text_width(text: String, style: StringName, font_size: int) -> float:
	return UiTheme.font(style).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


static func fit(text: String, style: StringName, font_size: int, max_width: float) -> String:
	if text_width(text, style, font_size) <= max_width:
		return text
	while text.length() > 1 and text_width(text + "…", style, font_size) > max_width:
		text = text.left(-1)
	return text.strip_edges() + "…"


## Rectangle with the top-left and bottom-right corners cut, like the theme's boxes.
func plate(rect: Rect2, color: Color, cut := 10.0) -> void:
	cut = minf(cut, minf(rect.size.x, rect.size.y) * 0.5)
	draw_colored_polygon(PackedVector2Array([
		rect.position + Vector2(cut, 0), Vector2(rect.end.x, rect.position.y),
		rect.end - Vector2(0, cut), rect.end - Vector2(cut, 0),
		Vector2(rect.position.x, rect.end.y), rect.position + Vector2(0, cut)]), color)


## Slanted bar. `trail` shows recently lost value in white behind the fill.
func bar(rect: Rect2, fraction: float, color: Color, trail := 0.0) -> void:
	_slab(rect.grow(2.0), 1.0, Color(0.02, 0.025, 0.035, 0.85))
	_slab(rect, 1.0, Color(UiTheme.LINE, 0.7))
	if trail > fraction:
		_slab(rect, trail, Color(1, 1, 1, 0.75))
	if fraction > 0.0:
		_slab(rect, fraction, color)


func _slab(rect: Rect2, fraction: float, color: Color) -> void:
	var lean := rect.size.y * 0.35
	var width := maxf(rect.size.x * clampf(fraction, 0.0, 1.0), 1.0)
	draw_colored_polygon(PackedVector2Array([
		rect.position + Vector2(lean, 0), rect.position + Vector2(width + lean, 0),
		rect.position + Vector2(width, rect.size.y), rect.position + Vector2(0, rect.size.y)]), color)


## Draws a key cap centred on the baseline and returns its width.
func key_cap(at: Vector2, text: String, font_size := 16, color := UiTheme.TEXT) -> float:
	var width := text_width(text, &"display", font_size) + 18.0
	var rect := Rect2(at.x, at.y - font_size - 3.0, width, font_size + 11.0)
	plate(rect.grow(1.5), UiTheme.FAINT, 6.0)
	plate(rect, UiTheme.RAISED, 5.0)
	label(Vector2(at.x + width * 0.5, at.y), text, &"display", font_size, color, 0)
	return width


static func key_name(action: StringName) -> String:
	var text := SettingsPanel.binding_text(action, true)
	return {"Left mouse": "LMB", "Right mouse": "RMB", "Middle mouse": "MMB"}.get(text, text.to_upper())
