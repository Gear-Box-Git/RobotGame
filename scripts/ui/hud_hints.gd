class_name HudHints
extends HudWidget
## Status line under the crosshair area: overturned, crippled or spectating.

const STATUS_INTERVAL := 0.1

var _overturned := 0.0
var _status: Array = []
var _status_wait := 0.0


func reset() -> void:
	_overturned = 0.0
	_status_wait = 0.0


func _advance(delta: float) -> void:
	_status_wait -= delta
	var robot := hud.local_robot()
	var tipped := robot != null and robot.alive and hud.state() == Match.State.FIGHT and robot.global_basis.y.y < 0.35
	_overturned = _overturned + delta if tipped else 0.0


## [text, colour] of the current status, or empty. Overturned and spectating are drawn apart.
func status(robot: Robot) -> Array:
	var drives := 0
	var drives_left := 0
	var weapons := 0
	var weapons_left := 0
	for part in robot.parts:
		var works := part.alive and part.hp > 0.0
		if part.def.category == PartDef.Category.MOBILITY:
			drives += 1
			drives_left += int(works)
		elif part.def.category == PartDef.Category.WEAPON:
			weapons += 1
			weapons_left += int(works)
	if HudVitals._core(robot) < 0.3:
		return ["CORE CRITICAL", UiTheme.BAD]
	if drives > 0 and drives_left == 0:
		return ["DRIVE LOST", UiTheme.BAD]
	if weapons > 0 and weapons_left == 0:
		return ["WEAPONS LOST. RAM THEM!", UiTheme.ACCENT]
	return []


func _refresh() -> void:
	if not hud.has_game() or hud.state() != Match.State.FIGHT:
		redraw_for([])
		return
	var robot := hud.local_robot()
	if robot == null or not robot.alive:
		var viewed := hud.viewed_robot()
		var own_wreck := viewed != null and viewed == robot
		redraw_for([&"spectating", hud.name_of(viewed.robot_id) if viewed != null and not own_wreck else "",
			own_wreck, hud.is_fighter(hud.local_id())])
		return
	if _overturned > 0.5:
		# The title blinks all the time.
		redraw_for([&"overturned", Time.get_ticks_msec()])
		return
	if _status_wait <= 0.0:
		_status_wait = STATUS_INTERVAL
		_status = status(robot)
	redraw_for([&"status", _status] if not _status.is_empty() else [])


func _draw() -> void:
	if look.is_empty():
		return
	match look[0]:
		&"spectating":
			_draw_spectating(look[1], look[2], look[3])
		&"overturned":
			var robot := hud.local_robot()
			if robot != null:
				_draw_overturned(robot, size.y * 0.74)
		&"status":
			label(Vector2(size.x * 0.5, size.y * 0.74), look[1][0], &"display", 22, look[1][1], 0, 8)


func _draw_overturned(robot: Robot, y: float) -> void:
	var can_boost := false
	for part in robot.parts:
		can_boost = can_boost or (part.def.kind() == &"thruster" and part.alive)
	var flip := key_name(&"self_right")
	var boost := key_name(&"boost")
	var width := 150.0 + text_width(flip, &"display", 16) + 18.0 + 12.0 + text_width("flip upright", &"bold", 18)
	if can_boost:
		width += 30.0 + text_width(boost, &"display", 16) + 18.0 + 12.0 + text_width("boost", &"bold", 18)
	var left := size.x * 0.5 - width * 0.5
	plate(Rect2(left - 24, y - 32, width + 48, 50), BACKING, 12.0)
	draw_rect(Rect2(left - 24, y + 15, width + 36, 3), UiTheme.ACCENT)
	var blink := 0.8 + 0.2 * sin(Time.get_ticks_msec() * 0.008)
	label(Vector2(left, y), "OVERTURNED", &"display", 20, Color(UiTheme.ACCENT, blink))
	var x := left + 150.0
	x += key_cap(Vector2(x, y), flip) + 12.0
	x += label(Vector2(x, y), "flip upright", &"bold", 18, UiTheme.TEXT)
	if can_boost:
		x += 30.0
		x += key_cap(Vector2(x, y), boost) + 12.0
		label(Vector2(x, y), "boost", &"bold", 18, UiTheme.TEXT)


## `watched` is the name of the robot on screen, or "" when it is the player's wreck or unknown.
func _draw_spectating(watched: String, own_wreck: bool, fighter: bool) -> void:
	var middle := size.x * 0.5
	var y := size.y - 74.0
	var title := "DESTROYED" if own_wreck else "SPECTATING"
	if watched != "":
		title += " " + fit(watched, &"title", 30, 420.0).to_upper()
	var sub := "You are back next round" if fighter else "You join the next match"
	if watched != "":
		sub += ".  %s: next robot" % SettingsPanel.binding_text(&"fire_primary", true)
	var width := maxf(text_width(title, &"title", 30), text_width(sub, &"bold", 17)) + 70.0
	plate(Rect2(middle - width * 0.5, y - 38, width, 78), BACKING, 14.0)
	draw_rect(Rect2(middle - width * 0.5, y - 24, 3, 64), UiTheme.ACCENT)
	label(Vector2(middle, y - 4), title, &"title", 30, UiTheme.TEXT, 0)
	label(Vector2(middle, y + 24), sub, &"bold", 17, UiTheme.MUTED, 0)
