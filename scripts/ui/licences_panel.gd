class_name LicencesPanel
extends PanelContainer
## Copyright notices and licences of Godot, its font and the libraries inside it, which must come
## with the game. The texts are read from the engine, so they match the version it is built with.

signal closed

const FONT := "Open Sans font"

var _done: Button


func _init() -> void:
	theme_type_variation = &"Card"
	custom_minimum_size = Vector2(900, 640)


func _ready() -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 16)
	add_child(column)
	var title := Label.new()
	title.text = "LICENCES"
	title.theme_type_variation = &"Heading"
	column.add_child(title)

	var text := RichTextLabel.new()
	text.name = "Licences"
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text.focus_mode = Control.FOCUS_ALL
	text.selection_enabled = true
	# Plain text: the licences are full of square brackets.
	text.bbcode_enabled = false
	# Laying out this much text at once would freeze the menu for a moment.
	text.threaded = true
	text.text = licences()
	column.add_child(text)

	_done = Button.new()
	_done.name = "Done"
	_done.text = "DONE"
	_done.theme_type_variation = &"PrimaryButton"
	_done.custom_minimum_size.x = 160
	_done.size_flags_horizontal = Control.SIZE_SHRINK_END
	_done.pressed.connect(close)
	column.add_child(_done)
	UiTheme.wire_sounds(self)
	focus_first()


func focus_first() -> void:
	_done.grab_focus()


func close() -> void:
	closed.emit()


static func licences() -> String:
	var texts := Engine.get_license_info()
	var font := ""
	var others := PackedStringArray()
	for component: Dictionary in Engine.get_copyright_info():
		if component.name == FONT:
			font = _notice(component)
		elif component.name != "Godot Engine":
			others.append(_notice(component))
	var out := PackedStringArray([
		"This game is made with Godot Engine and uses the Open Sans font. Both are free software, "
			+ "and so are the other libraries listed below.",
		"GODOT ENGINE\ngodotengine.org/license\n\n" + Engine.get_license_text().strip_edges(),
		"OPEN SANS\n\n" + font + "\n\nSIL Open Font License 1.1\n\n" + str(texts.get("OFL-1.1", "")).strip_edges(),
		"OTHER SOFTWARE IN GODOT ENGINE\nThe full text of each licence follows this list.\n\n" + "\n\n".join(others),
	])
	for id: String in texts:
		if id != "OFL-1.1":
			out.append("LICENCE: %s\n\n%s" % [id, str(texts[id]).strip_edges()])
	# The font's licence is shown with the font, but others in the list use it too.
	out.append("LICENCE: OFL-1.1\n\nSee Open Sans above.")
	return "\n\n\n".join(out)


static func _notice(component: Dictionary) -> String:
	var lines := PackedStringArray([component.name])
	for part: Dictionary in component.parts:
		for owner: String in part.copyright:
			lines.append("Copyright (c) " + owner)
		lines.append("Licence: " + str(part.license))
	return "\n".join(lines)
