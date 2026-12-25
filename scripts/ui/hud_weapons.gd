class_name HudWeapons
extends HudWidget
## Bottom right: one row per kind of weapon with a readiness pip for each one mounted.

const ROW := Vector2(330, 44)
const MAX_ROWS := 7
## Where the name and the pips begin, after the key.
const NAME_X := 66.0


var _robot_id := 0
## The rows of that robot, without their pips.
var _kinds: Array[Dictionary] = []
## Two layers a row: the box with its texts, and the pips, which move while a weapon reloads.
var _boxes: Array[HudLayer] = []
var _pips: Array[HudLayer] = []


func _refresh() -> void:
	var robot := hud.local_robot()
	if robot == null or not robot.alive:
		blank()
		return
	if _robot_id != robot.get_instance_id():
		_robot_id = robot.get_instance_id()
		_kinds = _group(robot)
		blank()
		while _boxes.size() < mini(_kinds.size(), MAX_ROWS):
			_boxes.append(add_layer(_paint_box))
			_pips.append(add_layer(_paint_pips))
	var ready: Dictionary[int, float] = {}
	if is_instance_valid(robot.weapons):
		ready = robot.weapons.readiness()
	for i in mini(_kinds.size(), MAX_ROWS):
		var row := _kinds[i]
		var pips := _pips_of(row, robot, ready)
		var working := pips.size() - pips.count(-1.0)
		var starved: bool = working > 0 and not row.passive and robot.energy_max > 0.0 and robot.energy < row.energy
		var held: bool = row.action != &"" and working > 0 and robot.controls_enabled and Input.is_action_pressed(row.action)
		_boxes[i].redraw_for([_robot_id, i, working, starved, held])
		_pips[i].redraw_for([_robot_id, i, starved, pips])


func _row_at(index: int) -> Vector2:
	var below := mini(_kinds.size(), MAX_ROWS) - 1 - index
	return Vector2(size.x - EDGE - ROW.x, size.y - EDGE - ROW.y - below * (ROW.y + 6.0))


## [{name, action, pips: Array[float] (-1 lost), passive, order}], primaries first.
static func weapon_rows(robot: Robot, ready: Dictionary[int, float]) -> Array[Dictionary]:
	var rows := _group(robot)
	for row in rows:
		row.pips = _pips_of(row, robot, ready)
	return rows


static func _pips_of(row: Dictionary, robot: Robot, ready: Dictionary[int, float]) -> Array[float]:
	var out: Array[float] = []
	for index: int in row.parts:
		var part := robot.parts[index]
		out.append(-1.0 if not part.alive or part.hp <= 0.0 else clampf(ready.get(index, 1.0), 0.0, 1.0))
	return out


## The rows with the indices of their `parts` instead of pips. Stays the same as long as the robot does.
static func _group(robot: Robot) -> Array[Dictionary]:
	var by_id: Dictionary[StringName, Dictionary] = {}
	for part in robot.parts:
		var is_boost := part.def.kind() == &"thruster"
		if part.def.category != PartDef.Category.WEAPON and not is_boost:
			continue
		if not by_id.has(part.def.id):
			var trigger: StringName = &"boost" if is_boost else part.def.stats.get("trigger", &"primary")
			by_id[part.def.id] = {
				name = part.def.name, passive = trigger == &"passive", parts = [] as Array[int],
				action = {&"primary": &"fire_primary", &"secondary": &"fire_secondary", &"boost": &"boost"}.get(trigger, &""),
				order = [&"primary", &"secondary", &"passive", &"boost"].find(trigger),
				energy = float(part.def.stats.get("energy", 0.0)),
			}
		(by_id[part.def.id].parts as Array[int]).append(part.index)
	var rows: Array[Dictionary] = []
	rows.assign(by_id.values())
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.order < b.order if a.order != b.order else a.name < b.name)
	return rows


func _paint_box(on: HudLayer) -> void:
	var row := _kinds[on.look[1]]
	var at := _row_at(on.look[1])
	var count: int = row.parts.size()
	var working: int = on.look[2]
	on.plate(Rect2(at, ROW), BACKING, 10.0)
	on.draw_rect(Rect2(at + Vector2(ROW.x - 3.0, 0), Vector2(3, ROW.y - 10.0)), UiTheme.ACCENT if on.look[4] else UiTheme.LINE)
	var x := at.x + 12.0
	var color := UiTheme.TEXT if working > 0 else UiTheme.FAINT
	if row.action != &"":
		on.key_cap(Vector2(x, at.y + 28.0), key_name(row.action), 14, color)
	else:
		on.label(Vector2(x, at.y + 28.0), "AUTO", &"display", 15, UiTheme.MUTED if working > 0 else UiTheme.FAINT)
	x += NAME_X
	on.label(Vector2(x, at.y + 23.0), row.name, &"bold", 17, color, -1, 0, 138.0)
	if working == 0:
		on.draw_line(Vector2(x, at.y + 17.0), Vector2(x + minf(text_width(row.name, &"bold", 17), 138.0), at.y + 17.0), UiTheme.BAD, 2.0)
	var status := ""
	if working == 0:
		status = "LOST"
	elif on.look[3]:
		status = "NO ENERGY"
	if status != "":
		on.label(Vector2(at.x + ROW.x - 14.0, at.y + 28.0), status, &"display", 15, UiTheme.BAD, 1)
	elif count > 1:
		on.label(Vector2(at.x + ROW.x - 14.0, at.y + 28.0), "%d/%d" % [working, count], &"digits", 16,
			UiTheme.MUTED if working == count else UiTheme.BAD, 1)


func _paint_pips(on: HudLayer) -> void:
	var at := _row_at(on.look[1]) + Vector2(12.0 + NAME_X, 30.0)
	var starved: bool = on.look[2]
	var pips: Array[float] = on.look[3]
	var gap := 3.0
	var each := (132.0 - gap * (pips.size() - 1)) / pips.size()
	for i in pips.size():
		var slot := Rect2(at.x + i * (each + gap), at.y, each, 5.0)
		if pips[i] < 0.0:
			on.draw_rect(slot, Color(UiTheme.BAD, 0.35))
			continue
		on.draw_rect(slot, Color(UiTheme.LINE, 0.9))
		var tint := UiTheme.GOOD if pips[i] >= 0.999 else UiTheme.ACCENT
		on.draw_rect(Rect2(slot.position, Vector2(each * pips[i], slot.size.y)), UiTheme.FAINT if starved else tint)
