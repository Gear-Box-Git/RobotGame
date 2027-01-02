class_name LicencesText
extends RichTextLabel
## Copyright notices and licences of Godot, its font and the libraries inside it, which must come
## with the game. The texts are read from the engine, so they match the version it is built with.

const FONT := "Open Sans font"


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	selection_enabled = true
	# Plain text: the licences are full of square brackets.
	bbcode_enabled = false
	# Laying out this much text at once would freeze the screen for a moment.
	threaded = true
	# Deferred, because a new tab is visible until its TabContainer has hidden it.
	visibility_changed.connect(_fill, CONNECT_DEFERRED)


## Waits until someone looks, so that opening the settings stays quick.
func _fill() -> void:
	if text == "" and is_visible_in_tree():
		text = licences()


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
