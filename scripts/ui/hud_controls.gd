class_name HudControls
extends HudWidget
## Left edge: what the keys do, for this robot. Shown in a player's first match until they
## hide it or have fought for a while; the help key brings it back any time.

const READ_TIME := 35.0
const ROW := 31.0
const TOP := 0.33

## Null while the player has not pressed the help key: then the first match decides.
var _choice: Variant = null
var _fought := 0.0
var _shown := 0.0


func is_open() -> bool:
	var robot := hud.local_robot()
	if robot == null or not robot.alive or hud.is_menu_open() \
			or hud.state() != Match.State.COUNTDOWN and hud.state() != Match.State.FIGHT:
		return false
	return _choice if _choice is bool else not Settings.value("controls_seen")


func toggle() -> void:
	_choice = not is_open()
	_finish()


func _finish() -> void:
	if not Settings.value("controls_seen"):
		Settings.put("controls_seen", true)


func _advance(delta: float) -> void:
	if not hud.has_game() or get_tree().paused:
		return
	var open := is_open()
	_shown = move_toward(_shown, 1.0 if open else 0.0, delta * 5.0)
	if open and _choice == null and hud.state() == Match.State.FIGHT:
		_fought += delta
		if _fought > READ_TIME:
			_finish()


## [[keys], text] for everything this robot can do.
static func rows(robot: Robot) -> Array[Array]:
	var names: Dictionary[StringName, PackedStringArray] = {}
	var boost := false
	for part in robot.parts:
		var trigger: StringName = part.def.stats.get("trigger", &"")
		boost = boost or part.def.kind() == &"thruster"
		if part.def.category == PartDef.Category.WEAPON and (trigger == &"primary" or trigger == &"secondary"):
			var list: PackedStringArray = names.get(trigger, PackedStringArray())
			if not list.has(part.def.name):
				list.append(part.def.name)
			names[trigger] = list
	var out: Array[Array] = [
		[[key_name(&"forward"), key_name(&"left"), key_name(&"back"), key_name(&"right")], "Drive"],
		[["MOUSE"], "Aim"],
	]
	var zoom := WeaponSystem.can_zoom(robot)
	for trigger: StringName in names:
		if zoom and trigger == &"secondary":
			continue # Those are gone, and their button zooms now.
		out.append([[key_name(&"fire_primary" if trigger == &"primary" else &"fire_secondary")],
			names[trigger][0] if names[trigger].size() == 1 else "%s +%d" % [names[trigger][0], names[trigger].size() - 1]])
	if zoom:
		out.append([[key_name(&"fire_secondary")], "Zoom"])
	if boost:
		out.append([[key_name(&"boost")], "Boost"])
	out.append([[key_name(&"self_right")], "Flip back upright"])
	return out


func _refresh() -> void:
	var robot := hud.local_robot() if _shown > 0.0 else null
	redraw_for([_shown, robot.get_instance_id(), WeaponSystem.can_zoom(robot)] if robot != null else [])


func _draw() -> void:
	var robot := hud.local_robot()
	if look.is_empty() or robot == null:
		return
	var list := rows(robot)
	var ease := 1.0 - (1.0 - _shown) * (1.0 - _shown)
	draw_set_transform(Vector2((ease - 1.0) * 380.0, 0.0))
	var place := Rect2(EDGE, size.y * TOP, 316.0, list.size() * ROW + 106.0)
	plate(place, BACKING, 14.0)
	draw_rect(Rect2(place.position + Vector2(0, 14), Vector2(3, place.size.y - 14)), UiTheme.ACCENT)
	var x := place.position.x + 20.0
	var y := place.position.y + 31.0
	label(Vector2(x, y), "CONTROLS", &"display", 17, UiTheme.ACCENT)
	for row in list:
		y += ROW
		var at := x
		for text: String in row[0]:
			at += key_cap(Vector2(at, y), text, 14) + 5.0
		label(Vector2(x + 142.0, y), row[1], &"bold", 17, UiTheme.TEXT, -1, 0, place.end.x - x - 154.0)
	y += 32.0
	label(Vector2(x, y), "Destroy their core to win the round.", &"bold", 15, UiTheme.TEXT)
	y += 25.0
	var after := x + key_cap(Vector2(x, y), key_name(&"help"), 13) + 8.0
	label(Vector2(after, y), "hides this", &"bold", 15, UiTheme.MUTED)
