class_name BuilderUi
extends CanvasLayer
## The builder's panels. It shows what it is told and reports what the player asks for.

## "back", "new", "load", "save", "save_as", "undo", "redo", "test", "mirror", "shuffle",
## "view_front", "view_side", "view_top", "view_reset", "drop_color".
signal command(what: StringName)
signal part_chosen(id: StringName)
signal tool_chosen(tool: int)
signal slot_chosen(slot: int)
signal color_picked(slot: int, color: Color)
signal name_edited(text: String)

const WARN_COLOR := Color("f2b632")
const SIDE := 352.0
const RIGHT := 304.0
const TOP := 64.0
const GAP := 10.0
const CATEGORY_NAMES: Dictionary[PartDef.Category, String] = {
	PartDef.Category.STRUCTURE: "Structure",
	PartDef.Category.MOBILITY: "Mobility",
	PartDef.Category.WEAPON: "Weapons",
	PartDef.Category.UTILITY: "Utility",
}
const TOOL_NAMES: Array[String] = ["Build", "Move", "Paint", "Erase"]
const SLOT_NAMES: Array[String] = ["Primary", "Secondary", "Accent"]

var root: Control
var thumbs: Thumbnailer

var _tiles: Dictionary[StringName, Button] = {}
var _tile_costs: Dictionary[StringName, Label] = {}
var _palette: ScrollContainer
var _headings: Dictionary[PartDef.Category, Control] = {}
var _details_name: Label
var _details_cost: Label
var _details_text: Label
var _details_grid: GridContainer
var _shown_part: StringName
var _chosen_part: StringName
var _name_edit: LineEdit
var _state_label: Label
var _undo: Button
var _redo: Button
var _test: Button
var _back: Button
var _tools: Array[Button] = []
var _mirror: Button
var _hint: Label
var _reason: PanelContainer
var _reason_label: Label
var _budget_bar: ProgressBar
var _budget_label: Label
var _load_bar: ProgressBar
var _load_label: Label
var _values: Dictionary[String, Label] = {}
var _verdict: Label
var _notes: VBoxContainer
var _slots: Array[Button] = []
var _pickers: Array[ColorPickerButton] = []
var _toast: PanelContainer
var _toast_label: Label
var _toast_tween: Tween
var _modal: Control


func _ready() -> void:
	thumbs = Thumbnailer.new()
	add_child(thumbs)
	root = Control.new()
	root.theme = UiTheme.get_theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_build_top_bar()
	_build_palette()
	_build_right()
	_build_bottom()
	_build_floating()


# --- Building the screen ---------------------------------------------------------------------

static func _style(color: Color, border := Color.TRANSPARENT, radius := 6, margin := 8.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	if border.a > 0.0:
		style.border_color = border
		style.set_border_width_all(1)
	return style


func _panel(left: float, top: float, right: float, bottom: float, anchors: Vector4) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.anchor_left = anchors.x
	panel.anchor_top = anchors.y
	panel.anchor_right = anchors.z
	panel.anchor_bottom = anchors.w
	panel.offset_left = left
	panel.offset_top = top
	panel.offset_right = right
	panel.offset_bottom = bottom
	root.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 8)
	panel.add_child(box)
	return box


static func _label(text: String, size := 16, color := UiTheme.TEXT) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", color)
	return label


static func _heading(text: String) -> Label:
	var label := Label.new()
	label.text = text.to_upper()
	label.theme_type_variation = &"Kicker"
	return label


## Buttons never take the keyboard focus, so the shortcuts keep working after a click.
func _button(text: String, action: Callable, tooltip := "") -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.focus_mode = Control.FOCUS_NONE
	_compact(button, Vector2(13, 7), 16)
	button.pressed.connect(func() -> void: GameEvents.ui_sound.emit(&"click"))
	button.pressed.connect(action)
	return button


static func _variant(button: Button, type: StringName, size := 17) -> void:
	button.theme_type_variation = type
	_compact(button, Vector2(18, 7), size)


## Tighter boxes than the theme's, for tiles and rows with many buttons.
static func _compact(button: Button, pad: Vector2, size := 15) -> void:
	button.add_theme_font_size_override(&"font_size", size)
	var theme := UiTheme.get_theme()
	var type := button.theme_type_variation if button.theme_type_variation != &"" else &"Button"
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		if theme.has_stylebox(state, type):
			var style := theme.get_stylebox(state, type).duplicate() as StyleBox
			style.content_margin_left = pad.x
			style.content_margin_right = pad.x
			style.content_margin_top = pad.y
			style.content_margin_bottom = pad.y
			button.add_theme_stylebox_override(state, style)


func _send(what: StringName) -> Callable:
	return func() -> void: command.emit(what)


func _build_top_bar() -> void:
	var panel := PanelContainer.new()
	var style := _style(Color(UiTheme.PANEL, 0.97), Color.TRANSPARENT, 0, 9.0)
	style.border_color = UiTheme.LINE
	style.border_width_bottom = 1
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	panel.add_theme_stylebox_override(&"panel", style)
	panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	panel.custom_minimum_size.y = TOP - 8.0
	root.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	panel.add_child(row)
	_back = _button("‹ Back", _send(&"back"))
	row.add_child(_back)
	row.add_child(_gap(10))
	_name_edit = LineEdit.new()
	_name_edit.max_length = RobotBlueprint.NAME_LENGTH
	_name_edit.custom_minimum_size.x = 270
	_name_edit.placeholder_text = "Robot name"
	_name_edit.add_theme_font_size_override(&"font_size", 19)
	_name_edit.text_changed.connect(func(text: String) -> void: name_edited.emit(text))
	_name_edit.text_submitted.connect(func(_text: String) -> void: _name_edit.release_focus())
	row.add_child(_name_edit)
	_state_label = _label("", 15, UiTheme.MUTED)
	_state_label.custom_minimum_size.x = 160
	row.add_child(_state_label)
	row.add_child(_button("New", _send(&"new"), "Start from just the core  (Ctrl+N)"))
	row.add_child(_button("Load…", _send(&"load"), "Your robots and the presets  (Ctrl+O)"))
	row.add_child(_button("Save", _send(&"save"), "Ctrl+S"))
	row.add_child(_button("Save as…", _send(&"save_as"), "Save a copy under another name"))
	row.add_child(_gap(10))
	_undo = _button("Undo", _send(&"undo"), "Ctrl+Z")
	row.add_child(_undo)
	_redo = _button("Redo", _send(&"redo"), "Ctrl+Y")
	row.add_child(_redo)
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(space)
	_test = _button("TEST DRIVE ›", _send(&"test"))
	_variant(_test, &"PrimaryButton", 19)
	row.add_child(_test)


static func _gap(width: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.x = width
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap


func _build_palette() -> void:
	var box := _panel(GAP, TOP + GAP, SIDE, -GAP, Vector4(0, 0, 0, 1))
	var jumps := HBoxContainer.new()
	jumps.add_theme_constant_override(&"separation", 5)
	box.add_child(jumps)
	_palette = ScrollContainer.new()
	_palette.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_palette.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_palette)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override(&"separation", 7)
	_palette.add_child(list)
	for category in CATEGORY_NAMES:
		var heading := _heading(CATEGORY_NAMES[category])
		_headings[category] = heading
		var jump := _button(CATEGORY_NAMES[category], func() -> void: _palette.scroll_vertical = int(heading.position.y))
		jump.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_compact(jump, Vector2(6, 5), 14)
		jumps.add_child(jump)
		list.add_child(heading)
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override(&"h_separation", 6)
		grid.add_theme_constant_override(&"v_separation", 6)
		list.add_child(grid)
		for def in PartCatalog.by_category(category):
			grid.add_child(_tile(def))

	box.add_child(HSeparator.new())
	var details := VBoxContainer.new()
	details.custom_minimum_size.y = 214
	details.add_theme_constant_override(&"separation", 5)
	box.add_child(details)
	var title := HBoxContainer.new()
	details.add_child(title)
	_details_name = _label("", 20)
	_details_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(_details_name)
	_details_cost = _label("", 18, UiTheme.ACCENT)
	title.add_child(_details_cost)
	_details_text = _label("", 15, UiTheme.MUTED)
	_details_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details_text.custom_minimum_size.y = 44
	details.add_child(_details_text)
	_details_grid = GridContainer.new()
	_details_grid.columns = 4
	_details_grid.add_theme_constant_override(&"h_separation", 8)
	_details_grid.add_theme_constant_override(&"v_separation", 4)
	details.add_child(_details_grid)


func _tile(def: PartDef) -> Button:
	var tile := _button("", func() -> void: part_chosen.emit(def.id))
	tile.toggle_mode = true
	tile.custom_minimum_size = Vector2(102, 112)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_top = 4
	box.offset_bottom = -4
	box.add_theme_constant_override(&"separation", 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(box)
	var picture := TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(picture)
	thumbs.part(def.id, picture)
	var title := _label(def.name, 13)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.clip_text = true
	box.add_child(title)
	var price := _label(str(def.cost), 14, UiTheme.ACCENT)
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(price)
	tile.mouse_entered.connect(func() -> void:
		GameEvents.ui_sound.emit(&"hover")
		show_details(def.id))
	tile.mouse_exited.connect(func() -> void: show_details(_chosen_part))
	_tiles[def.id] = tile
	_tile_costs[def.id] = price
	return tile


func _build_right() -> void:
	var box := _panel(-RIGHT, TOP + GAP, -GAP, -GAP, Vector4(1, 0, 1, 1))
	_budget_label = _label("", 16)
	_budget_bar = _bar(box, "Budget", _budget_label)
	_load_label = _label("", 16)
	_load_bar = _bar(box, "Weight on wheels", _load_label)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"v_separation", 3)
	box.add_child(grid)
	for key: String in ["Parts", "Hit points", "Energy", "Firing uses", "Firepower", "Top speed"]:
		var title := _label(key, 15, UiTheme.MUTED)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(title)
		var amount := _label("", 16)
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(amount)
		_values[key] = amount

	box.add_child(HSeparator.new())
	_verdict = _label("", 18)
	box.add_child(_verdict)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	_notes = VBoxContainer.new()
	_notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notes.add_theme_constant_override(&"separation", 6)
	scroll.add_child(_notes)

	box.add_child(HSeparator.new())
	var title_row := HBoxContainer.new()
	box.add_child(title_row)
	var title := _heading("Colours")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)
	var shuffle := _button("Shuffle", _send(&"shuffle"), "Try a random colour scheme")
	_compact(shuffle, Vector2(9, 4), 14)
	title_row.add_child(shuffle)
	var group := ButtonGroup.new()
	for slot in 3:
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 6)
		box.add_child(row)
		var choose := _button(SLOT_NAMES[slot], func() -> void: slot_chosen.emit(slot),
			"Paint and build with this colour")
		choose.toggle_mode = true
		choose.button_group = group
		choose.alignment = HORIZONTAL_ALIGNMENT_LEFT
		choose.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(choose)
		_slots.append(choose)
		var picker := ColorPickerButton.new()
		picker.custom_minimum_size = Vector2(92, 36)
		picker.edit_alpha = false
		# The theme's box, but outlined so that dark colours show too.
		for state: StringName in [&"normal", &"hover", &"pressed"]:
			picker.add_theme_stylebox_override(state, _style(UiTheme.BG, UiTheme.MUTED, 4, 4.0))
		picker.focus_mode = Control.FOCUS_NONE
		picker.tooltip_text = "Change the colour"
		picker.color_changed.connect(func(color: Color) -> void: color_picked.emit(slot, color))
		picker.popup_closed.connect(_send(&"drop_color"))
		picker.picker_created.connect(func() -> void: _simplify(picker.get_picker()))
		row.add_child(picker)
		_pickers.append(picker)


static func _simplify(picker: ColorPicker) -> void:
	picker.presets_visible = false
	picker.color_modes_visible = false
	picker.sampler_visible = false
	picker.sliders_visible = false


func _bar(parent: Control, text: String, amount: Label) -> ProgressBar:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var title := _label(text, 15, UiTheme.MUTED)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	row.add_child(amount)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.step = 0.0
	bar.custom_minimum_size.y = 10
	bar.add_theme_stylebox_override(&"background", _style(UiTheme.BG, UiTheme.LINE, 4, 0.0))
	bar.add_theme_stylebox_override(&"fill", _style(UiTheme.GOOD, Color.TRANSPARENT, 4, 0.0))
	parent.add_child(bar)
	return bar


func _build_bottom() -> void:
	var holder := VBoxContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.anchor_right = 1.0
	holder.anchor_top = 1.0
	holder.anchor_bottom = 1.0
	holder.offset_left = SIDE + GAP
	holder.offset_right = -RIGHT - GAP
	holder.offset_bottom = -GAP
	holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	holder.add_theme_constant_override(&"separation", 8)
	root.add_child(holder)
	_hint = _label("", 16)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_stylebox_override(&"normal", _style(Color(UiTheme.BG, 0.8), Color.TRANSPARENT, 6, 5.0))
	holder.add_child(_hint)
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 6)
	panel.add_child(row)
	var tips: Array[String] = ["Place parts  (1)", "Pick a part up and put it elsewhere  (2)",
		"Colour parts  (3)", "Remove parts  (4)"]
	var group := ButtonGroup.new()
	for i in TOOL_NAMES.size():
		var button := _button(TOOL_NAMES[i], func() -> void: tool_chosen.emit(i), tips[i])
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size.x = 78
		row.add_child(button)
		_tools.append(button)
	row.add_child(VSeparator.new())
	_mirror = _button("Mirror", _send(&"mirror"), "Do everything on both sides  (M)")
	_mirror.toggle_mode = true
	_mirror.custom_minimum_size.x = 110
	row.add_child(_mirror)
	row.add_child(VSeparator.new())
	row.add_child(_label("View", 15, UiTheme.MUTED))
	for view: Array in [["Front", &"view_front"], ["Side", &"view_side"], ["Top", &"view_top"], ["Reset", &"view_reset"]]:
		row.add_child(_button(view[0], _send(view[1]), "F" if view[1] == &"view_reset" else ""))


func _build_floating() -> void:
	_reason = PanelContainer.new()
	_reason.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reason.add_theme_stylebox_override(&"panel", _style(Color(UiTheme.BG, 0.92), UiTheme.BAD, 5, 6.0))
	_reason_label = _label("", 15)
	_reason.add_child(_reason_label)
	_reason.visible = false
	root.add_child(_reason)
	_toast = PanelContainer.new()
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_theme_stylebox_override(&"panel", _style(Color(UiTheme.BG, 0.95), UiTheme.ACCENT, 6, 11.0))
	_toast.anchor_left = 0.5
	_toast.anchor_right = 0.5
	_toast.offset_top = TOP + GAP
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_label = _label("", 17)
	_toast.add_child(_toast_label)
	_toast.visible = false
	root.add_child(_toast)


# --- Showing state ---------------------------------------------------------------------------

func show_details(id: StringName) -> void:
	if id == _shown_part and id != &"":
		return
	_shown_part = id
	for child in _details_grid.get_children():
		_details_grid.remove_child(child)
		child.queue_free()
	if id == &"":
		_details_name.text = "Parts"
		_details_cost.text = ""
		_details_text.text = "Pick a part, then click a face of the robot to mount it. Hover over a part to see its numbers."
		return
	var def := PartCatalog.get_def(id)
	_details_name.text = def.name
	_details_cost.text = str(def.cost) if def.cost > 0 else ""
	_details_text.text = "%s %s" % [def.description, BuilderStats.mounting_hint(def)]
	for pair in BuilderStats.describe(def):
		_details_grid.add_child(_label(pair[0], 14, UiTheme.MUTED))
		var amount := _label(pair[1], 14)
		amount.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_details_grid.add_child(amount)


func show_part(id: StringName) -> void:
	_chosen_part = id
	for key in _tiles:
		_tiles[key].set_pressed_no_signal(key == id)
	show_details(id)


func show_tool(tool: int, mirror: bool, slot: int) -> void:
	for i in _tools.size():
		_tools[i].set_pressed_no_signal(i == tool)
	_mirror.set_pressed_no_signal(mirror)
	_mirror.text = "Mirror on" if mirror else "Mirror off"
	for i in _slots.size():
		_slots[i].set_pressed_no_signal(i == slot)


func show_hint(text: String) -> void:
	_hint.text = text


## Tells the reason next to the cursor. "" hides it.
func show_reason(text: String, at := Vector2.ZERO, bad := true) -> void:
	_reason.visible = text != ""
	if text == "":
		return
	_reason_label.text = text
	(_reason.get_theme_stylebox(&"panel") as StyleBoxFlat).border_color = UiTheme.BAD if bad else UiTheme.ACCENT
	_reason.reset_size()
	var limit := root.size - _reason.size - Vector2(RIGHT + GAP, 0)
	_reason.position = (at + Vector2(20, 18)).min(limit)


func show_history(undo: bool, redo: bool) -> void:
	_undo.disabled = not undo
	_redo.disabled = not redo


func show_name(robot_name: String) -> void:
	if _name_edit.text != robot_name:
		_name_edit.text = robot_name


func current_name() -> String:
	return _name_edit.text


func show_state(text: String, color: Color) -> void:
	_state_label.text = text
	_state_label.add_theme_color_override(&"font_color", color)


func show_session(can_test: bool, back_text: String) -> void:
	_test.visible = can_test
	_back.text = "‹ " + back_text


func show_colors(colors: Array[Color]) -> void:
	for i in 3:
		if _pickers[i].color != colors[i]:
			_pickers[i].color = colors[i]


func show_stats(stats: BuilderStats) -> void:
	_budget_label.text = "%d / %d" % [stats.cost, RobotBlueprint.BUDGET]
	_fill(_budget_bar, float(stats.cost) / RobotBlueprint.BUDGET, 0.9)
	_load_label.text = "%d / %d kg" % [roundi(stats.mass), roundi(stats.capacity)]
	_fill(_load_bar, stats.mass / stats.capacity if stats.capacity > 0.0 else 1.01, 0.85)
	_values["Parts"].text = "%d / %d" % [stats.part_count, RobotBlueprint.MAX_PARTS]
	_values["Hit points"].text = str(roundi(stats.hp))
	_values["Energy"].text = "%d  +%d / s" % [roundi(stats.energy_max), roundi(stats.energy_regen)]
	_values["Firing uses"].text = "%d / s" % roundi(stats.drain) if stats.drain > 0.0 else "–"
	_values["Firing uses"].add_theme_color_override(&"font_color",
		UiTheme.ACCENT if stats.drain > stats.energy_regen else UiTheme.TEXT)
	_values["Firepower"].text = "%d / s" % roundi(stats.firepower) if stats.firepower > 0.0 else "Melee" if stats.weapons > 0 else "–"
	_values["Top speed"].text = "%d km/h" % roundi(stats.top_speed * 3.6) if stats.capacity > 0.0 else "–"
	for key in _tile_costs:
		var affordable := stats.cost + PartCatalog.get_def(key).cost <= RobotBlueprint.BUDGET
		_tile_costs[key].add_theme_color_override(&"font_color", UiTheme.ACCENT if affordable else UiTheme.BAD)

	var usable := stats.is_usable()
	_test.disabled = not usable
	_test.tooltip_text = "Fight one bot with this robot" if usable else "Fix the problems in red first"
	var flawed := stats.notes.any(func(note: BuilderStats.Note) -> bool: return note.level == BuilderStats.Level.WARN)
	_verdict.text = "Not ready" if not usable else "Can fight, but needs work" if flawed else "Ready to fight"
	_verdict.add_theme_color_override(&"font_color", UiTheme.BAD if not usable else WARN_COLOR if flawed else UiTheme.GOOD)
	for child in _notes.get_children():
		child.queue_free()
	for note in stats.notes:
		var color: Color = [UiTheme.BAD, Color("f2b632"), UiTheme.MUTED][note.level]
		var card := PanelContainer.new()
		var style := _style(Color(color, 0.1), Color.TRANSPARENT, 3, 6.0)
		style.border_color = color
		style.border_width_left = 3
		style.content_margin_left = 10.0
		card.add_theme_stylebox_override(&"panel", style)
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		var text := _label(note.text, 15, UiTheme.TEXT)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.add_child(text)
		_notes.add_child(card)


static func _fill(bar: ProgressBar, share: float, warn_at: float) -> void:
	bar.value = clampf(share, 0.0, 1.0)
	(bar.get_theme_stylebox(&"fill") as StyleBoxFlat).bg_color = \
		UiTheme.BAD if share > 1.0 else Color("f2b632") if share > warn_at else UiTheme.GOOD


func toast(text: String, bad := false) -> void:
	_toast_label.text = text
	(_toast.get_theme_stylebox(&"panel") as StyleBoxFlat).border_color = UiTheme.BAD if bad else UiTheme.GOOD
	_toast.visible = true
	_toast.modulate.a = 1.0
	_toast.reset_size()
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.6)
	_toast_tween.tween_property(_toast, ^"modulate:a", 0.0, 0.4)
	_toast_tween.tween_callback(_toast.hide)


# --- Dialogs ---------------------------------------------------------------------------------

func has_modal() -> bool:
	return _modal != null


func close_modal() -> void:
	if _modal != null:
		_modal.queue_free()
		_modal = null


func _open_modal(title: String, width: float) -> VBoxContainer:
	close_modal()
	_name_edit.release_focus()
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.05, 0.7)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	_modal = shade
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(centre)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = width
	panel.theme_type_variation = &"Card"
	centre.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 14)
	panel.add_child(box)
	var heading := Label.new()
	heading.text = title
	heading.theme_type_variation = &"Heading"
	box.add_child(heading)
	return box


## `choices` are [text, action] or [text, action, theme variation]. Cancel is added.
func ask(title: String, text: String, choices: Array[Array], cancel_text := "Cancel") -> void:
	var box := _open_modal(title, 480)
	var body := _label(text, 17, UiTheme.MUTED)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(body)
	_modal_buttons(box, choices, cancel_text)


func ask_name(title: String, suggestion: String, action: Callable) -> void:
	var box := _open_modal(title, 480)
	var edit := LineEdit.new()
	edit.text = suggestion
	edit.max_length = RobotBlueprint.NAME_LENGTH
	edit.add_theme_font_size_override(&"font_size", 20)
	box.add_child(edit)
	var accept := func() -> void:
		if edit.text.strip_edges() != "":
			var text := edit.text
			close_modal()
			action.call(text)
	edit.text_submitted.connect(func(_text: String) -> void: accept.call())
	var row := _modal_buttons(box, [], "Cancel")
	var save := _button("Save", accept)
	_variant(save, &"PrimaryButton")
	row.add_child(save)
	edit.grab_focus()
	edit.select_all()


func _modal_buttons(box: VBoxContainer, choices: Array[Array], cancel_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override(&"separation", 10)
	box.add_child(row)
	row.add_child(_button(cancel_text, close_modal))
	for choice in choices:
		var action: Callable = choice[1]
		var button := _button(choice[0], func() -> void:
			close_modal()
			action.call())
		if choice.size() > 2:
			_variant(button, choice[2])
		row.add_child(button)
	return row


func open_list(saved: Array[RobotBlueprint], presets: Array[RobotBlueprint], current: String,
		load_robot: Callable, delete_robot: Callable) -> void:
	var box := _open_modal("Load a robot", 0)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(880, 610)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override(&"separation", 10)
	scroll.add_child(list)
	for section: Array in [["Your robots", saved, true], ["Presets", presets, false]]:
		list.add_child(_heading(section[0]))
		if (section[1] as Array).is_empty():
			list.add_child(_label("Nothing saved yet. Start from a preset below, or from the core with New.", 16, UiTheme.MUTED))
			continue
		var grid := GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override(&"h_separation", 10)
		grid.add_theme_constant_override(&"v_separation", 10)
		list.add_child(grid)
		for bp: RobotBlueprint in section[1]:
			grid.add_child(_robot_card(bp, bp.name == current, load_robot, delete_robot if section[2] else Callable()))
	_modal_buttons(box, [], "Close")


func _robot_card(bp: RobotBlueprint, current: bool, load_robot: Callable, delete_robot: Callable) -> Control:
	var card := _button("", func() -> void:
		close_modal()
		load_robot.call(bp))
	card.custom_minimum_size = Vector2(208, 214)
	card.toggle_mode = true
	card.set_pressed_no_signal(current)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT, true)
	box.offset_left = 8
	box.offset_right = -8
	box.offset_top = 6
	box.offset_bottom = -8
	box.add_theme_constant_override(&"separation", 1)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)
	var picture := TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(picture)
	thumbs.robot(bp, picture)
	var title := _label(bp.name, 16)
	title.clip_text = true
	box.add_child(title)
	var problems := bp.validate()
	var info := _label("%d parts · cost %d" % [bp.parts.size(), bp.total_cost()], 14, UiTheme.MUTED)
	if not problems.is_empty():
		info.text = problems[0]
		info.add_theme_color_override(&"font_color", UiTheme.BAD)
	info.clip_text = true
	box.add_child(info)
	if delete_robot.is_valid():
		var remove := _button("Delete", func() -> void: delete_robot.call(bp))
		remove.theme_type_variation = &"DangerButton"
		_compact(remove, Vector2(8, 4), 14)
		remove.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		remove.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		remove.offset_left = -6
		remove.offset_right = -6
		remove.offset_top = 6
		card.add_child(remove)
	return card
