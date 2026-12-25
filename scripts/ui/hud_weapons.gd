class_name HudWeapons
extends HudWidget
## Bottom right: one row per kind of weapon with a readiness pip for each one mounted.

const ROW := Vector2(330, 44)
const MAX_ROWS := 7


func _draw() -> void:
	var robot := hud.local_robot()
	if robot == null or not robot.alive:
		return
	var ready: Dictionary[int, float] = {}
	if is_instance_valid(robot.weapons):
		ready = robot.weapons.readiness()
	var rows := weapon_rows(robot, ready)
	var y := size.y - EDGE - ROW.y
	for i in range(mini(rows.size(), MAX_ROWS) - 1, -1, -1):
		_draw_row(Vector2(size.x - EDGE - ROW.x, y), rows[i], robot)
		y -= ROW.y + 6.0


## [{name, action, pips: Array[float] (-1 lost), passive, order}], primaries first.
static func weapon_rows(robot: Robot, ready: Dictionary[int, float]) -> Array[Dictionary]:
	var by_id: Dictionary[StringName, Dictionary] = {}
	for part in robot.parts:
		var is_boost := part.def.kind() == &"thruster"
		if part.def.category != PartDef.Category.WEAPON and not is_boost:
			continue
		if not by_id.has(part.def.id):
			var trigger: StringName = &"boost" if is_boost else part.def.stats.get("trigger", &"primary")
			by_id[part.def.id] = {
				name = part.def.name, passive = trigger == &"passive", pips = [] as Array[float],
				action = {&"primary": &"fire_primary", &"secondary": &"fire_secondary", &"boost": &"boost"}.get(trigger, &""),
				order = [&"primary", &"secondary", &"passive", &"boost"].find(trigger),
				energy = float(part.def.stats.get("energy", 0.0)),
			}
		var lost := not part.alive or part.hp <= 0.0
		(by_id[part.def.id].pips as Array[float]).append(-1.0 if lost else clampf(ready.get(part.index, 1.0), 0.0, 1.0))
	var rows: Array[Dictionary] = []
	rows.assign(by_id.values())
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.order < b.order if a.order != b.order else a.name < b.name)
	return rows


func _draw_row(at: Vector2, row: Dictionary, robot: Robot) -> void:
	var pips: Array[float] = row.pips
	var working := 0
	var best := 0.0
	for pip in pips:
		working += int(pip >= 0.0)
		best = maxf(best, pip)
	var starved: bool = working > 0 and not row.passive and robot.energy_max > 0.0 and robot.energy < row.energy
	plate(Rect2(at, ROW), BACKING, 10.0)
	var held: bool = row.action != &"" and working > 0 and robot.controls_enabled and Input.is_action_pressed(row.action)
	draw_rect(Rect2(at + Vector2(ROW.x - 3.0, 0), Vector2(3, ROW.y - 10.0)), UiTheme.ACCENT if held else UiTheme.LINE)
	var x := at.x + 12.0
	if row.action != &"":
		key_cap(Vector2(x, at.y + 28.0), key_name(row.action), 14, UiTheme.TEXT if working > 0 else UiTheme.FAINT)
	else:
		label(Vector2(x, at.y + 28.0), "AUTO", &"display", 15, UiTheme.MUTED if working > 0 else UiTheme.FAINT)
	var color := UiTheme.TEXT if working > 0 else UiTheme.FAINT
	x += 66.0
	label(Vector2(x, at.y + 23.0), row.name, &"bold", 17, color, -1, 0, 138.0)
	if working == 0:
		draw_line(Vector2(x, at.y + 17.0), Vector2(x + minf(text_width(row.name, &"bold", 17), 138.0), at.y + 17.0), UiTheme.BAD, 2.0)
	var status := ""
	if working == 0:
		status = "LOST"
	elif starved:
		status = "NO ENERGY"
	if status != "":
		label(Vector2(at.x + ROW.x - 14.0, at.y + 28.0), status, &"display", 15, UiTheme.BAD, 1)
	elif pips.size() > 1:
		label(Vector2(at.x + ROW.x - 14.0, at.y + 28.0), "%d/%d" % [working, pips.size()], &"digits", 16,
			UiTheme.MUTED if working == pips.size() else UiTheme.BAD, 1)
	var width := 132.0
	var gap := 3.0
	var each := (width - gap * (pips.size() - 1)) / pips.size()
	for i in pips.size():
		var slot := Rect2(x + i * (each + gap), at.y + 30.0, each, 5.0)
		if pips[i] < 0.0:
			draw_rect(slot, Color(UiTheme.BAD, 0.35))
			continue
		draw_rect(slot, Color(UiTheme.LINE, 0.9))
		var tint := UiTheme.GOOD if pips[i] >= 0.999 else UiTheme.ACCENT
		draw_rect(Rect2(slot.position, Vector2(each * pips[i], slot.size.y)), UiTheme.FAINT if starved else tint)
