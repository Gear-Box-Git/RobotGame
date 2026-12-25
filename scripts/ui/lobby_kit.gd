class_name LobbyKit
## Small building blocks shared by the lobby's views.

const TEAM_COLORS: Array[Color] = [UiTheme.ENERGY, UiTheme.ACCENT]
const DIFFICULTIES: PackedStringArray = ["Easy", "Normal", "Hard"]


static func label(text: String, type := &"Label", size := 0, color := Color.TRANSPARENT) -> Label:
	var out := Label.new()
	out.text = text
	if type != &"Label":
		out.theme_type_variation = type
	if size > 0:
		out.add_theme_font_size_override(&"font_size", size)
	if color.a > 0.0:
		out.add_theme_color_override(&"font_color", color)
	return out


## A paragraph that wraps instead of widening its container.
static func paragraph(text: String, color := UiTheme.MUTED, size := 16) -> Label:
	var out := label(text, &"Label", size, color)
	out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	out.custom_minimum_size.x = 120
	return out


static func button(text: String, action: Callable, type := &"Button") -> Button:
	var out := Button.new()
	out.text = text
	if type != &"Button":
		out.theme_type_variation = type
	out.pressed.connect(action)
	add_sounds(out)
	return out


static func options(items: PackedStringArray, action: Callable) -> OptionButton:
	var out := OptionButton.new()
	out.fit_to_longest_item = false
	out.clip_text = true
	out.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item in items:
		out.add_item(item)
	out.item_selected.connect(action)
	add_sounds(out)
	return out


static func add_sounds(control: BaseButton) -> void:
	control.pressed.connect(func() -> void: GameEvents.ui_sound.emit(&"click"))
	control.mouse_entered.connect(func() -> void:
		if not control.disabled:
			GameEvents.ui_sound.emit(&"hover"))
	# UiTheme.wire_sounds skips controls that carry this.
	control.set_meta(&"ui_sounds", true)


static func column(gap := 10) -> VBoxContainer:
	var out := VBoxContainer.new()
	out.add_theme_constant_override(&"separation", gap)
	return out


static func row(gap := 10) -> HBoxContainer:
	var out := HBoxContainer.new()
	out.add_theme_constant_override(&"separation", gap)
	return out


static func spacer() -> Control:
	var out := Control.new()
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


static func box(background: Color, border := Color.TRANSPARENT, width := 0, pad := 16) -> StyleBoxFlat:
	var out := StyleBoxFlat.new()
	out.bg_color = background
	out.border_color = border
	out.set_border_width_all(width)
	out.corner_detail = 1
	out.corner_radius_top_left = 10
	out.corner_radius_bottom_right = 10
	out.set_content_margin_all(pad)
	return out


static func panel(style: StyleBox, content: Control = null) -> PanelContainer:
	var out := PanelContainer.new()
	out.add_theme_stylebox_override(&"panel", style)
	if content != null:
		out.add_child(content)
	return out


## A panel with a small heading above its content.
static func section(title: String, content: Control) -> PanelContainer:
	var inner := column(12)
	inner.add_child(label(title.to_upper(), &"Kicker", 16, UiTheme.ACCENT))
	inner.add_child(content)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return panel(box(UiTheme.PANEL, UiTheme.LINE, 1), inner)


## Replaces a popup list only when it changed, so an open popup is not disturbed.
static func fill(target: OptionButton, items: PackedStringArray, chosen: int) -> void:
	var same := target.item_count == items.size()
	for i in items.size():
		same = same and target.get_item_text(i) == items[i]
	if not same:
		target.clear()
		for item in items:
			target.add_item(item)
	if target.selected != chosen:
		target.select(chosen)


## Every legal robot to choose from: the player's own first, then presets they have not replaced.
static func robots() -> Array[RobotBlueprint]:
	var out: Array[RobotBlueprint] = []
	var names := {}
	for bp in Garage.list() + Presets.all():
		if not names.has(bp.name) and bp.validate().is_empty():
			names[bp.name] = true
			out.append(bp)
	return out


static func robot_names(robots_list: Array[RobotBlueprint]) -> PackedStringArray:
	var out := PackedStringArray()
	for bp in robots_list:
		out.append(bp.name)
	return out


static func index_of(names: PackedStringArray, blueprint: Dictionary) -> int:
	return names.find(blueprint.get("name", ""))
