class_name UiTheme
## The shared look. Every screen sets `theme = UiTheme.get_theme()` on its root Control.
##
## Variations (theme_type_variation):
##   Button          PrimaryButton, DangerButton, GhostButton (no box until hovered), NavButton (big menu entry)
##   Panel(Container) Card, CardRaised, Bar (flat strip), Scrim (dims the screen behind a dialog)
##   Label           Title, Heading, Kicker (small accent caps), Muted, Value (aligned digits), Warning

const BG := Color("12151b")
const PANEL := Color("1c212b")
const LINE := Color("343c4b")
const TEXT := Color("e8ecf3")
const MUTED := Color("94a0b5")
const ACCENT := Color("ff7a1a")
const GOOD := Color("4ed08a")
const BAD := Color("ff4d4d")
const ENERGY := Color("41b9ff")

const RAISED := Color("262d3a")
const RAISED_HOVER := Color("313a4b")
const SUNKEN := Color("0d1015")
const INK := Color("190d03")
const FAINT := Color("5d6880")

const SIZE_SMALL := 16
const SIZE_BODY := 18
const SIZE_HEADING := 26
const SIZE_TITLE := 50

static var _theme: Theme
static var _fonts: Dictionary[StringName, Font] = {}


static func get_theme() -> Theme:
	if _theme == null:
		_theme = Theme.new()
		_theme.default_font = font(&"body")
		_theme.default_font_size = SIZE_BODY
		_buttons(_theme)
		_labels(_theme)
		_panels(_theme)
		_inputs(_theme)
		_ranges(_theme)
		_lists(_theme)
		_windows(_theme)
	return _theme


## "body", "bold", "display" (condensed heavy), "title" (display, slanted), "digits" (display, fixed-width numbers).
static func font(style: StringName) -> Font:
	if _fonts.has(style):
		return _fonts[style]
	var out := FontVariation.new()
	out.base_font = ThemeDB.fallback_font
	match style:
		&"bold":
			out.variation_embolden = 0.45
		&"display", &"digits":
			out.variation_embolden = 0.9
			out.variation_transform = Transform2D(Vector2(0.9, 0), Vector2(0, 1), Vector2.ZERO)
			out.spacing_glyph = 0
		&"title":
			out.variation_embolden = 1.25
			out.variation_transform = Transform2D(Vector2(0.92, 0.2), Vector2(0, 1), Vector2.ZERO)
			out.spacing_glyph = -1
	if style == &"digits":
		out.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
	_fonts[style] = out
	return out


## Flat box with its top-left and bottom-right corners cut off.
static func box(bg: Color, border := Color.TRANSPARENT, width := 0, cut := 7,
		pad := Vector2(16, 9)) -> StyleBoxFlat:
	var out := StyleBoxFlat.new()
	out.bg_color = bg
	out.border_color = border
	out.set_border_width_all(width)
	out.corner_detail = 1
	out.corner_radius_top_left = cut
	out.corner_radius_bottom_right = cut
	out.content_margin_left = pad.x
	out.content_margin_right = pad.x
	out.content_margin_top = pad.y
	out.content_margin_bottom = pad.y
	return out


## Green through amber to red.
static func health_color(fraction: float) -> Color:
	const AMBER := Color("ffc531")
	if fraction > 0.6:
		return AMBER.lerp(GOOD, clampf((fraction - 0.6) / 0.25, 0.0, 1.0))
	return BAD.lerp(AMBER, clampf((fraction - 0.2) / 0.4, 0.0, 1.0))


## Makes every button, tab bar and list below `root` click and tick through GameEvents.ui_sound.
static func wire_sounds(root: Node) -> void:
	for node in root.find_children("*", "Control", true, false) + [root]:
		if node.has_meta(&"ui_sounds"):
			continue
		if node is BaseButton:
			var button := node as BaseButton
			button.pressed.connect(func() -> void: GameEvents.ui_sound.emit(&"click"))
			button.mouse_entered.connect(func() -> void:
				if not button.disabled:
					GameEvents.ui_sound.emit(&"hover"))
			button.set_meta(&"ui_sounds", true)
		elif node is TabBar:
			(node as TabBar).tab_clicked.connect(func(_tab: int) -> void: GameEvents.ui_sound.emit(&"click"))
			node.set_meta(&"ui_sounds", true)


static func _ring(expand := 3.0, cut := 9) -> StyleBoxFlat:
	var ring := box(Color.TRANSPARENT, ACCENT.lightened(0.25), 2, cut)
	ring.draw_center = false
	ring.set_expand_margin_all(expand)
	return ring


static func _icon(size: Vector2i, body: String) -> Texture2D:
	return DPITexture.create_from_string(
		"<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d'>%s</svg>" % [size.x, size.y, body])


static func _hex(color: Color) -> String:
	return "#" + color.to_html(false)


static func _button_set(t: Theme, type: StringName, boxes: Dictionary, text_color: Color,
		hover_color: Color, pressed_color: Color, disabled_color: Color) -> void:
	for state: StringName in boxes:
		t.set_stylebox(state, type, boxes[state])
	t.set_stylebox(&"hover_pressed", type, boxes[&"pressed"])
	t.set_stylebox(&"focus", type, _ring())
	var colors := {
		&"color": text_color, &"focus_color": text_color, &"hover_color": hover_color,
		&"pressed_color": pressed_color, &"hover_pressed_color": pressed_color, &"disabled_color": disabled_color,
	}
	for key: StringName in colors:
		t.set_color("font_" + key, type, colors[key])
		var icon_key: String = "icon_normal_color" if key == &"color" else "icon_" + key
		t.set_color(icon_key, type, colors[key])


static func _with_edge(style: StyleBoxFlat, color: Color, width := 4) -> StyleBoxFlat:
	style.border_color = color
	style.border_width_left = width
	return style


static func _buttons(t: Theme) -> void:
	for type: StringName in [&"Button", &"OptionButton", &"MenuButton", &"ColorPickerButton"]:
		_button_set(t, type, {
			&"normal": _with_edge(box(RAISED), LINE.lightened(0.12)),
			&"hover": _with_edge(box(RAISED_HOVER), ACCENT),
			&"pressed": _with_edge(box(Color("4a2c17")), ACCENT, 8),
			&"disabled": _with_edge(box(Color(PANEL, 0.75)), LINE),
		}, TEXT, Color.WHITE, Color("ffc79a"), FAINT)
		t.set_font(&"font", type, font(&"bold"))
		t.set_font_size(&"font_size", type, SIZE_BODY)
		t.set_constant(&"h_separation", type, 10)
	t.set_icon(&"arrow", &"OptionButton", _icon(Vector2i(14, 14),
		"<path d='M2 5h10l-5 6z' fill='%s'/>" % _hex(ACCENT)))
	t.set_constant(&"arrow_margin", &"OptionButton", 12)
	t.set_constant(&"modulate_arrow", &"OptionButton", 0)

	t.set_type_variation(&"PrimaryButton", &"Button")
	_button_set(t, &"PrimaryButton", {
		&"normal": box(ACCENT, Color("ffa35f"), 0, 9, Vector2(22, 11)),
		&"hover": box(ACCENT.lightened(0.22), Color.WHITE, 0, 9, Vector2(22, 11)),
		&"pressed": box(ACCENT.darkened(0.22), Color.WHITE, 0, 9, Vector2(22, 11)),
		&"disabled": box(Color("4a3527"), Color.TRANSPARENT, 0, 9, Vector2(22, 11)),
	}, INK, INK, INK, Color("a08672"))
	t.set_stylebox(&"focus", &"PrimaryButton", _focus_on_accent())
	t.set_font(&"font", &"PrimaryButton", font(&"display"))
	t.set_font_size(&"font_size", &"PrimaryButton", 21)

	t.set_type_variation(&"DangerButton", &"Button")
	_button_set(t, &"DangerButton", {
		&"normal": _with_edge(box(Color("3a1e24")), BAD),
		&"hover": _with_edge(box(BAD.darkened(0.25)), BAD.lightened(0.3)),
		&"pressed": _with_edge(box(BAD.darkened(0.5)), BAD, 8),
		&"disabled": _with_edge(box(Color("241a1f")), Color("55323a")),
	}, Color("ffb3b3"), Color.WHITE, Color.WHITE, Color("7d5a61"))

	t.set_type_variation(&"GhostButton", &"Button")
	_button_set(t, &"GhostButton", {
		&"normal": box(Color.TRANSPARENT),
		&"hover": box(Color(TEXT, 0.09)),
		&"pressed": box(Color(ACCENT, 0.25)),
		&"disabled": box(Color.TRANSPARENT),
	}, MUTED, TEXT, ACCENT, FAINT)

	t.set_type_variation(&"NavButton", &"Button")
	var nav := Vector2(24, 12)
	_button_set(t, &"NavButton", {
		&"normal": _with_edge(box(Color(PANEL, 0.82), Color.TRANSPARENT, 0, 10, nav), LINE.lightened(0.15), 4),
		&"hover": _with_edge(box(Color(RAISED_HOVER, 0.96), Color.TRANSPARENT, 0, 10, nav), ACCENT, 12),
		&"pressed": _with_edge(box(Color("4a2c17"), Color.TRANSPARENT, 0, 10, nav), ACCENT, 18),
		&"disabled": _with_edge(box(Color(PANEL, 0.5), Color.TRANSPARENT, 0, 10, nav), LINE, 4),
	}, TEXT, Color.WHITE, Color("ffc79a"), FAINT)
	t.set_font(&"font", &"NavButton", font(&"display"))
	t.set_font_size(&"font_size", &"NavButton", 24)

	var toggle := "<path d='M5 1h38v16l-4 6H1V7z' fill='%s' stroke='%s' stroke-width='2'/><path d='%s' fill='%s'/>"
	var on_knob := "M27 5h12v10l-3 4H24V9z"
	var off_knob := "M8 5h12v10l-3 4H5V9z"
	var toggle_size := Vector2i(44, 24)
	var switches := {
		&"checked": toggle % [_hex(ACCENT.darkened(0.55)), _hex(ACCENT), on_knob, _hex(ACCENT)],
		&"unchecked": toggle % [_hex(SUNKEN), _hex(FAINT), off_knob, _hex(FAINT)],
		&"checked_disabled": toggle % [_hex(SUNKEN), _hex(LINE), on_knob, _hex(FAINT)],
		&"unchecked_disabled": toggle % [_hex(SUNKEN), _hex(LINE), off_knob, _hex(LINE)],
	}
	for key: StringName in switches:
		var texture := _icon(toggle_size, switches[key])
		t.set_icon(key, &"CheckButton", texture)
		t.set_icon(String(key) + "_mirrored", &"CheckButton", texture)
	var square := "<path d='M5 1h16v16l-4 4H1V5z' fill='%s' stroke='%s' stroke-width='2'/>%s"
	var tick := "<path d='M5 11l4 4 8-9' fill='none' stroke='%s' stroke-width='3'/>"
	var round_box := "<circle cx='11' cy='11' r='9' fill='%s' stroke='%s' stroke-width='2'/>%s"
	var dot := "<circle cx='11' cy='11' r='4.5' fill='%s'/>"
	for type: StringName in [&"CheckBox", &"PopupMenu"]:
		for off: bool in [false, true]:
			var suffix := "_disabled" if off else ""
			var edge := _hex(LINE if off else ACCENT)
			var dim := _hex(LINE if off else FAINT)
			t.set_icon("checked" + suffix, type, _icon(Vector2i(22, 22), square % [_hex(SUNKEN), edge, tick % edge]))
			t.set_icon("unchecked" + suffix, type, _icon(Vector2i(22, 22), square % [_hex(SUNKEN), dim, ""]))
			t.set_icon("radio_checked" + suffix, type, _icon(Vector2i(22, 22), round_box % [_hex(SUNKEN), edge, dot % edge]))
			t.set_icon("radio_unchecked" + suffix, type, _icon(Vector2i(22, 22), round_box % [_hex(SUNKEN), dim, ""]))
	for type: StringName in [&"CheckButton", &"CheckBox"]:
		var clear := box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 5, Vector2(0, 6))
		var lit := box(Color(TEXT, 0.07), Color.TRANSPARENT, 0, 5, Vector2(0, 6))
		lit.expand_margin_left = 8
		lit.expand_margin_right = 8
		_button_set(t, type, {
			&"normal": clear, &"hover": lit, &"pressed": clear, &"disabled": clear,
		}, TEXT, Color.WHITE, TEXT, FAINT)
		t.set_stylebox(&"hover_pressed", type, lit)
		t.set_constant(&"h_separation", type, 10)

	t.set_stylebox(&"focus", &"LinkButton", _ring())
	t.set_color(&"font_color", &"LinkButton", ACCENT)
	t.set_color(&"font_hover_color", &"LinkButton", ACCENT.lightened(0.3))
	t.set_color(&"font_pressed_color", &"LinkButton", ACCENT.darkened(0.2))


## Accent on accent would not be visible, so the ring is white.
static func _focus_on_accent() -> StyleBoxFlat:
	var ring := _ring(4.0, 11)
	ring.border_color = TEXT
	return ring


static func _label(t: Theme, type: StringName, style: StringName, size: int, color: Color) -> void:
	t.set_type_variation(type, &"Label")
	t.set_font(&"font", type, font(style))
	t.set_font_size(&"font_size", type, size)
	t.set_color(&"font_color", type, color)


static func _labels(t: Theme) -> void:
	t.set_color(&"font_color", &"Label", TEXT)
	t.set_constant(&"line_spacing", &"Label", 2)
	_label(t, &"Title", &"title", SIZE_TITLE, TEXT)
	_label(t, &"Heading", &"display", SIZE_HEADING, TEXT)
	_label(t, &"Kicker", &"display", SIZE_SMALL, ACCENT)
	_label(t, &"Muted", &"body", SIZE_SMALL, MUTED)
	_label(t, &"Value", &"digits", SIZE_BODY, TEXT)
	_label(t, &"Warning", &"bold", SIZE_SMALL, Color("ffb648"))
	for key: StringName in [&"normal_font", &"italics_font", &"mono_font"]:
		t.set_font(key, &"RichTextLabel", font(&"body"))
	for key: StringName in [&"bold_font", &"bold_italics_font"]:
		t.set_font(key, &"RichTextLabel", font(&"bold"))
	for key: StringName in [&"normal_font_size", &"bold_font_size", &"italics_font_size",
			&"mono_font_size", &"bold_italics_font_size"]:
		t.set_font_size(key, &"RichTextLabel", SIZE_BODY)
	t.set_color(&"default_color", &"RichTextLabel", TEXT)
	t.set_color(&"selection_color", &"RichTextLabel", Color(ACCENT, 0.4))
	t.set_stylebox(&"focus", &"RichTextLabel", _ring(0.0, 5))


static func _panels(t: Theme) -> void:
	for type: StringName in [&"Panel", &"PanelContainer"]:
		t.set_stylebox(&"panel", type, box(PANEL, LINE, 1, 10, Vector2(14, 14)))
	t.set_type_variation(&"Card", &"PanelContainer")
	var card := box(Color(PANEL, 0.96), LINE, 1, 16, Vector2(22, 20))
	card.shadow_color = Color(0, 0, 0, 0.35)
	card.shadow_size = 10
	t.set_stylebox(&"panel", &"Card", card)
	t.set_type_variation(&"CardRaised", &"PanelContainer")
	t.set_stylebox(&"panel", &"CardRaised", box(RAISED, LINE.lightened(0.1), 1, 10, Vector2(14, 12)))
	t.set_type_variation(&"Bar", &"PanelContainer")
	t.set_stylebox(&"panel", &"Bar", box(Color(BG, 0.88), Color.TRANSPARENT, 0, 0, Vector2(20, 10)))
	t.set_type_variation(&"Scrim", &"PanelContainer")
	t.set_stylebox(&"panel", &"Scrim", box(Color(0.02, 0.025, 0.035, 0.72), Color.TRANSPARENT, 0, 0, Vector2.ZERO))
	for type: StringName in [&"HSeparator", &"VSeparator"]:
		var line := StyleBoxLine.new()
		line.color = LINE
		line.thickness = 2
		line.vertical = type == &"VSeparator"
		t.set_stylebox(&"separator", type, line)
		t.set_constant(&"separation", type, 14)
	for type: StringName in [&"HBoxContainer", &"VBoxContainer"]:
		t.set_constant(&"separation", type, 10)
	for key: StringName in [&"h_separation", &"v_separation"]:
		t.set_constant(key, &"GridContainer", 10)
		t.set_constant(key, &"HFlowContainer", 10)
	var grip_h := _icon(Vector2i(8, 40), "<path d='M3 4v32M5 4v32' stroke='%s'/>" % _hex(FAINT))
	var grip_v := _icon(Vector2i(40, 8), "<path d='M4 3h32M4 5h32' stroke='%s'/>" % _hex(FAINT))
	t.set_icon(&"grabber", &"HSplitContainer", grip_h)
	t.set_icon(&"grabber", &"VSplitContainer", grip_v)


static func _inputs(t: Theme) -> void:
	for type: StringName in [&"LineEdit", &"TextEdit", &"CodeEdit"]:
		var pad := Vector2(12, 9)
		t.set_stylebox(&"normal", type, box(SUNKEN, LINE.lightened(0.1), 1, 6, pad))
		var focus := box(SUNKEN, ACCENT, 2, 6, pad)
		t.set_stylebox(&"focus", type, focus)
		t.set_stylebox(&"read_only", type, box(Color(PANEL, 0.7), LINE, 1, 6, pad))
		t.set_color(&"font_color", type, TEXT)
		t.set_color(&"font_uneditable_color", type, MUTED)
		t.set_color(&"font_readonly_color", type, MUTED)
		t.set_color(&"font_placeholder_color", type, FAINT.lightened(0.15))
		t.set_color(&"font_selected_color", type, Color.WHITE)
		t.set_color(&"selection_color", type, Color(ACCENT, 0.45))
		t.set_color(&"caret_color", type, ACCENT)
		t.set_color(&"background_color", type, Color.TRANSPARENT)
		t.set_constant(&"caret_width", type, 2)
	t.set_icon(&"clear", &"LineEdit", _icon(Vector2i(16, 16),
		"<path d='M4 4l8 8M12 4l-8 8' stroke='%s' stroke-width='2.5'/>" % _hex(MUTED)))
	t.set_color(&"clear_button_color", &"LineEdit", Color.WHITE)
	t.set_color(&"clear_button_color_pressed", &"LineEdit", ACCENT)
	for state: String in ["", "_hover", "_pressed", "_disabled"]:
		var color := _hex({"": MUTED, "_hover": TEXT, "_pressed": ACCENT, "_disabled": LINE}[state])
		t.set_icon("up" + state, &"SpinBox", _icon(Vector2i(16, 12), "<path d='M3 9h10L8 3z' fill='%s'/>" % color))
		t.set_icon("down" + state, &"SpinBox", _icon(Vector2i(16, 12), "<path d='M3 3h10L8 9z' fill='%s'/>" % color))
	for key: StringName in [&"up_background", &"down_background", &"up_background_disabled", &"down_background_disabled"]:
		t.set_stylebox(key, &"SpinBox", box(RAISED, Color.TRANSPARENT, 0, 0, Vector2.ZERO))
	for key: StringName in [&"up_background_hovered", &"down_background_hovered"]:
		t.set_stylebox(key, &"SpinBox", box(RAISED_HOVER, Color.TRANSPARENT, 0, 0, Vector2.ZERO))
	for key: StringName in [&"up_background_pressed", &"down_background_pressed"]:
		t.set_stylebox(key, &"SpinBox", box(Color("4a2c17"), Color.TRANSPARENT, 0, 0, Vector2.ZERO))
	t.set_stylebox(&"field_and_buttons_separator", &"SpinBox", StyleBoxEmpty.new())
	t.set_stylebox(&"up_down_buttons_separator", &"SpinBox", StyleBoxEmpty.new())
	t.set_constant(&"buttons_width", &"SpinBox", 30)


static func _ranges(t: Theme) -> void:
	var knob := "<path d='M7 1h12v18l-6 6H1V7z' fill='%s' stroke='%s' stroke-width='2'/>"
	for type: StringName in [&"HSlider", &"VSlider"]:
		var thin := Vector2(3, 3)
		t.set_stylebox(&"slider", type, box(SUNKEN, LINE.lightened(0.1), 1, 0, thin))
		t.set_stylebox(&"grabber_area", type, box(ACCENT.darkened(0.2), Color.TRANSPARENT, 0, 0, thin))
		t.set_stylebox(&"grabber_area_highlight", type, box(ACCENT, Color.TRANSPARENT, 0, 0, thin))
		t.set_icon(&"grabber", type, _icon(Vector2i(20, 26), knob % [_hex(MUTED), _hex(BG)]))
		t.set_icon(&"grabber_highlight", type, _icon(Vector2i(20, 26), knob % [_hex(TEXT), _hex(ACCENT)]))
		t.set_icon(&"grabber_disabled", type, _icon(Vector2i(20, 26), knob % [_hex(LINE), _hex(BG)]))
		t.set_icon(&"tick", type, _icon(Vector2i(2, 8), "<path d='M1 0v8' stroke='%s' stroke-width='2'/>" % _hex(LINE)))
	for type: StringName in [&"HScrollBar", &"VScrollBar"]:
		var slim := Vector2(5, 5)
		t.set_stylebox(&"scroll", type, box(Color(SUNKEN, 0.8), Color.TRANSPARENT, 0, 0, slim))
		t.set_stylebox(&"scroll_focus", type, box(SUNKEN, ACCENT, 1, 0, slim))
		t.set_stylebox(&"grabber", type, box(FAINT, Color.TRANSPARENT, 0, 3, slim))
		t.set_stylebox(&"grabber_highlight", type, box(MUTED, Color.TRANSPARENT, 0, 3, slim))
		t.set_stylebox(&"grabber_pressed", type, box(ACCENT, Color.TRANSPARENT, 0, 3, slim))
		var none := _icon(Vector2i(1, 1), "")
		for key: StringName in [&"increment", &"increment_highlight", &"increment_pressed",
				&"decrement", &"decrement_highlight", &"decrement_pressed"]:
			t.set_icon(key, type, none)
	t.set_stylebox(&"panel", &"ScrollContainer", StyleBoxEmpty.new())
	t.set_stylebox(&"focus", &"ScrollContainer", _ring(0.0, 5))
	t.set_stylebox(&"background", &"ProgressBar", box(SUNKEN, LINE, 1, 5, Vector2(6, 3)))
	t.set_stylebox(&"fill", &"ProgressBar", box(ACCENT, Color.TRANSPARENT, 0, 5, Vector2(6, 3)))
	t.set_font(&"font", &"ProgressBar", font(&"digits"))
	t.set_font_size(&"font_size", &"ProgressBar", SIZE_SMALL)
	t.set_color(&"font_color", &"ProgressBar", TEXT)
	t.set_color(&"font_outline_color", &"ProgressBar", SUNKEN)
	t.set_constant(&"outline_size", &"ProgressBar", 5)


static func _lists(t: Theme) -> void:
	for type: StringName in [&"ItemList", &"Tree"]:
		t.set_stylebox(&"panel", type, box(Color(SUNKEN, 0.9), LINE, 1, 8, Vector2(8, 8)))
		t.set_stylebox(&"focus", type, _ring(0.0, 8))
		var selected := _with_edge(box(Color("4a2c17"), Color.TRANSPARENT, 0, 0, Vector2(8, 6)), ACCENT)
		for key: StringName in [&"selected", &"selected_focus", &"hovered_selected", &"hovered_selected_focus"]:
			t.set_stylebox(key, type, selected)
		t.set_stylebox(&"hovered", type, box(Color(TEXT, 0.07), Color.TRANSPARENT, 0, 0, Vector2(8, 6)))
		t.set_stylebox(&"hovered_dimmed", type, box(Color(TEXT, 0.04), Color.TRANSPARENT, 0, 0, Vector2(8, 6)))
		t.set_stylebox(&"cursor", type, _ring(0.0, 0))
		t.set_stylebox(&"cursor_unfocused", type, StyleBoxEmpty.new())
		t.set_color(&"font_color", type, TEXT)
		t.set_color(&"font_hovered_color", type, Color.WHITE)
		t.set_color(&"font_selected_color", type, Color("ffd9bb"))
		t.set_color(&"font_hovered_selected_color", type, Color("ffd9bb"))
		t.set_color(&"font_disabled_color", type, FAINT)
		t.set_color(&"guide_color", type, Color(LINE, 0.5))
	t.set_constant(&"v_separation", &"ItemList", 8)
	t.set_constant(&"h_separation", &"ItemList", 8)
	t.set_constant(&"v_separation", &"Tree", 6)
	for key: StringName in [&"title_button_normal", &"title_button_hover", &"title_button_pressed"]:
		t.set_stylebox(key, &"Tree", box(RAISED, Color.TRANSPARENT, 0, 0, Vector2(8, 6)))
	t.set_color(&"title_button_color", &"Tree", MUTED)
	t.set_icon(&"arrow", &"Tree", _icon(Vector2i(14, 14), "<path d='M2 5h10l-5 6z' fill='%s'/>" % _hex(MUTED)))
	t.set_icon(&"arrow_collapsed", &"Tree", _icon(Vector2i(14, 14), "<path d='M5 2v10l6-5z' fill='%s'/>" % _hex(MUTED)))

	for type: StringName in [&"TabBar", &"TabContainer"]:
		var pad := Vector2(20, 9)
		var selected := box(RAISED_HOVER, ACCENT, 0, 0, pad)
		selected.border_width_bottom = 3
		var idle := box(Color(PANEL, 0.6), LINE, 0, 0, pad)
		idle.border_width_bottom = 3
		var hovered := box(RAISED, MUTED, 0, 0, pad)
		hovered.border_width_bottom = 3
		t.set_stylebox(&"tab_selected", type, selected)
		t.set_stylebox(&"tab_unselected", type, idle)
		t.set_stylebox(&"tab_hovered", type, hovered)
		t.set_stylebox(&"tab_disabled", type, idle)
		t.set_stylebox(&"tab_focus", type, _ring(0.0, 0))
		t.set_stylebox(&"button_highlight", type, box(Color(TEXT, 0.1), Color.TRANSPARENT, 0, 0, Vector2(4, 4)))
		t.set_stylebox(&"button_pressed", type, box(Color(ACCENT, 0.3), Color.TRANSPARENT, 0, 0, Vector2(4, 4)))
		t.set_color(&"font_selected_color", type, Color.WHITE)
		t.set_color(&"font_unselected_color", type, MUTED)
		t.set_color(&"font_hovered_color", type, TEXT)
		t.set_color(&"font_disabled_color", type, FAINT)
		t.set_font(&"font", type, font(&"display"))
		t.set_font_size(&"font_size", type, SIZE_BODY)
		t.set_constant(&"tab_separation", type, 4)
		t.set_icon(&"increment", type, _icon(Vector2i(14, 14), "<path d='M4 2v10l6-5z' fill='%s'/>" % _hex(MUTED)))
		t.set_icon(&"decrement", type, _icon(Vector2i(14, 14), "<path d='M10 2v10L4 7z' fill='%s'/>" % _hex(MUTED)))
		t.set_icon(&"increment_highlight", type, _icon(Vector2i(14, 14), "<path d='M4 2v10l6-5z' fill='%s'/>" % _hex(ACCENT)))
		t.set_icon(&"decrement_highlight", type, _icon(Vector2i(14, 14), "<path d='M10 2v10L4 7z' fill='%s'/>" % _hex(ACCENT)))
	t.set_stylebox(&"panel", &"TabContainer", box(Color(SUNKEN, 0.55), LINE, 1, 0, Vector2(20, 18)))
	t.set_stylebox(&"tabbar_background", &"TabContainer", StyleBoxEmpty.new())
	t.set_constant(&"side_margin", &"TabContainer", 0)


static func _windows(t: Theme) -> void:
	var popup := box(PANEL, FAINT, 1, 0, Vector2(8, 8))
	popup.shadow_color = Color(0, 0, 0, 0.4)
	popup.shadow_size = 8
	t.set_stylebox(&"panel", &"PopupMenu", popup)
	t.set_stylebox(&"panel", &"PopupPanel", popup)
	t.set_stylebox(&"hover", &"PopupMenu", _with_edge(box(RAISED_HOVER, Color.TRANSPARENT, 0, 0, Vector2(8, 4)), ACCENT))
	for key: StringName in [&"separator", &"labeled_separator_left", &"labeled_separator_right"]:
		var line := StyleBoxLine.new()
		line.color = LINE
		line.thickness = 2
		t.set_stylebox(key, &"PopupMenu", line)
	t.set_color(&"font_color", &"PopupMenu", TEXT)
	t.set_color(&"font_hover_color", &"PopupMenu", Color.WHITE)
	t.set_color(&"font_disabled_color", &"PopupMenu", FAINT)
	t.set_color(&"font_separator_color", &"PopupMenu", MUTED)
	t.set_color(&"font_accelerator_color", &"PopupMenu", MUTED)
	t.set_font_size(&"font_size", &"PopupMenu", SIZE_BODY)
	t.set_constant(&"v_separation", &"PopupMenu", 12)
	t.set_constant(&"h_separation", &"PopupMenu", 10)
	t.set_constant(&"item_start_padding", &"PopupMenu", 8)
	t.set_constant(&"item_end_padding", &"PopupMenu", 12)
	t.set_icon(&"submenu", &"PopupMenu", _icon(Vector2i(14, 14), "<path d='M5 2v10l6-5z' fill='%s'/>" % _hex(MUTED)))

	t.set_stylebox(&"panel", &"TooltipPanel", box(SUNKEN, ACCENT.darkened(0.25), 1, 6, Vector2(12, 8)))
	t.set_color(&"font_color", &"TooltipLabel", TEXT)
	t.set_font_size(&"font_size", &"TooltipLabel", SIZE_SMALL)

	t.set_stylebox(&"panel", &"AcceptDialog", box(PANEL, Color.TRANSPARENT, 0, 0, Vector2(20, 18)))
	for key: StringName in [&"embedded_border", &"embedded_unfocused_border"]:
		var frame := box(RAISED, LINE.lightened(0.15), 1, 0, Vector2(10, 10))
		frame.expand_margin_top = 38
		frame.set_expand_margin(SIDE_LEFT, 1)
		frame.set_expand_margin(SIDE_RIGHT, 1)
		frame.set_expand_margin(SIDE_BOTTOM, 1)
		frame.shadow_color = Color(0, 0, 0, 0.45)
		frame.shadow_size = 12
		t.set_stylebox(key, &"Window", frame)
	t.set_font(&"title_font", &"Window", font(&"display"))
	t.set_font_size(&"title_font_size", &"Window", SIZE_BODY)
	t.set_color(&"title_color", &"Window", TEXT)
	t.set_constant(&"title_height", &"Window", 38)
	t.set_constant(&"close_h_offset", &"Window", 28)
	t.set_constant(&"close_v_offset", &"Window", 27)
	var cross := "<path d='M4 4l10 10M14 4L4 14' stroke='%s' stroke-width='2.5'/>"
	t.set_icon(&"close", &"Window", _icon(Vector2i(18, 18), cross % _hex(MUTED)))
	t.set_icon(&"close_pressed", &"Window", _icon(Vector2i(18, 18), cross % _hex(ACCENT)))
