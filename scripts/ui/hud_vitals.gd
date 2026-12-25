class_name HudVitals
extends HudWidget
## Bottom left: damage diagram, hull, core, shield, energy and speed.

const BOX := Vector2(620, 178)
const DIAGRAM := Vector2(170, 162)
const BAR_WIDTH := 240.0

var _trail := 1.0
var _hull_seen := 1.0
var _trail_wait := 0.0
var _speed := 0.0
var _last_pos := Vector3.INF
var _last_robot := 0
var _travel := 0.0
var _travel_time := 0.0

var _diagram: HudDiagram
var _diagram_key: Array = []
## Full health of each part of the robot in `_diagram_key`.
var _full := PackedFloat32Array()
var _full_sum := 0.0
var _blocks: HudLayer
var _dial: HudLayer
var _gauges: Dictionary[StringName, HudLayer] = {}


func _ready() -> void:
	_blocks = add_layer(_paint_diagram)
	_dial = add_layer(_paint_dial)
	for title: StringName in [&"HULL", &"CORE", &"SHIELD", &"ENERGY"]:
		_gauges[title] = add_layer(_paint_gauge)


func reset() -> void:
	_trail = 1.0
	_hull_seen = 1.0
	_speed = 0.0
	_last_robot = 0


func _advance(delta: float) -> void:
	var robot := hud.local_robot()
	if robot == null:
		_last_robot = 0
		return
	var hull := robot.health_fraction() if robot.alive else 0.0
	if hull < _hull_seen - 0.001:
		_trail_wait = 0.5
	_hull_seen = hull
	_trail_wait -= delta
	if _trail_wait <= 0.0:
		_trail = maxf(hull, move_toward(_trail, hull, delta * 0.6))
	_measure_speed(robot, delta)


## Measured from movement, because a client's puppet has no reliable velocity.
func _measure_speed(robot: Robot, delta: float) -> void:
	var pos := robot.global_position
	if _last_robot != robot.get_instance_id():
		_last_robot = robot.get_instance_id()
		_last_pos = pos
		_travel = 0.0
		_travel_time = 0.0
		return
	_travel += Vector2(pos.x - _last_pos.x, pos.z - _last_pos.z).length()
	_travel_time += delta
	_last_pos = pos
	if _travel_time >= 0.12:
		var measured := _travel / _travel_time
		# A respawn or snap is not speed.
		_speed = lerpf(_speed, measured, 0.6) if measured < 80.0 else 0.0
		_travel = 0.0
		_travel_time = 0.0


func _refresh() -> void:
	var robot := hud.local_robot()
	if robot == null or not robot.alive:
		blank()
		return
	_study(robot)
	var health := PackedFloat32Array()
	health.resize(_full.size())
	var left := 0.0
	for i in _full.size():
		var part := robot.parts[i]
		left += part.hp
		health[i] = clampf(part.hp / _full[i], 0.0, 1.0) if part.alive and part.hp > 0.0 else -1.0
	var hull := left / _full_sum if _full_sum > 0.0 else 0.0
	var has_shield := robot.shield_max > 0.0
	redraw_for([has_shield])
	_blocks.redraw_for([_diagram, health])
	_dial.redraw_for([roundi(_speed * 3.6)])

	var seconds := Time.get_ticks_msec() * 0.001
	# [row, fill, colour, number, height, trail]
	_gauges[&"HULL"].redraw_for([0, hull, UiTheme.health_color(hull), "%d%%" % ceili(hull * 100.0), 20.0, _trail])
	var core := _core(robot)
	var core_color := UiTheme.health_color(core)
	if core < 0.3 and fmod(seconds, 0.5) < 0.25:
		core_color = UiTheme.TEXT
	_gauges[&"CORE"].redraw_for([1, core, core_color, "%d%%" % ceili(core * 100.0), 13.0, 0.0])
	_gauges[&"SHIELD"].redraw_for([2, robot.shield / robot.shield_max, Color("9d8cff"), str(roundi(robot.shield)), 13.0, 0.0]
			if has_shield else [])
	var energy := robot.energy / robot.energy_max if robot.energy_max > 0.0 else 0.0
	var energy_color := UiTheme.ENERGY
	if energy < 0.18 and robot.energy_max > 0.0 and fmod(seconds, 0.4) < 0.2:
		energy_color = UiTheme.BAD
	_gauges[&"ENERGY"].redraw_for([3 if has_shield else 2, energy, energy_color, str(roundi(robot.energy)), 13.0, 0.0])


## Works out once per robot and screen size what does not change during a round.
func _study(robot: Robot) -> void:
	var key := [robot.get_instance_id(), size]
	if key == _diagram_key:
		return
	_diagram_key = key
	_diagram = HudDiagram.new(robot, Rect2(_corner() + Vector2(14, 8), DIAGRAM))
	_full.resize(robot.parts.size())
	_full_sum = 0.0
	for i in _full.size():
		_full[i] = maxf(robot.parts[i].def.hp, 1.0)
		_full_sum += robot.parts[i].def.hp


func _corner() -> Vector2:
	return Vector2(EDGE, size.y - EDGE - BOX.y)


## Left end of a gauge, at half its height.
func _gauge_at(row: int, rows: int) -> Vector2:
	var step := (BOX.y - 22.0) / rows
	return _corner() + Vector2(206.0, 14.0 + step * (row + 0.5))


func _draw() -> void:
	if look.is_empty():
		return
	var at := _corner()
	plate(Rect2(at, BOX), BACKING, 18.0)
	draw_rect(Rect2(at + Vector2(0, 18), Vector2(3, BOX.y - 18)), UiTheme.ACCENT)
	var titles := ["HULL", "CORE", "SHIELD", "ENERGY"] if look[0] else ["HULL", "CORE", "ENERGY"]
	for row in titles.size():
		label(_gauge_at(row, titles.size()) + Vector2(0, 6), titles[row], &"display", 16, UiTheme.MUTED)
	label(at + BOX - Vector2(18, 20), "KM/H", &"display", 15, UiTheme.MUTED, 1)


func _paint_diagram(on: HudLayer) -> void:
	(on.look[0] as HudDiagram).draw(on, on.look[1])


func _paint_dial(on: HudLayer) -> void:
	on.label(_corner() + BOX - Vector2(18, 42), str(on.look[0]), &"digits", 40, UiTheme.TEXT, 1)


func _paint_gauge(on: HudLayer) -> void:
	var at := _gauge_at(on.look[0], 4 if look[0] else 3)
	var height: float = on.look[4]
	on.bar(Rect2(at + Vector2(72, -height * 0.5), Vector2(BAR_WIDTH - 40.0, height)), on.look[1], on.look[2], on.look[5])
	on.label(at + Vector2(BAR_WIDTH + 98.0, 6), on.look[3], &"digits", 18, UiTheme.TEXT, 1)


static func _core(robot: Robot) -> float:
	var index := robot.blueprint.core_index() if robot.blueprint != null else -1
	return robot.core_fraction() if index >= 0 and index < robot.parts.size() else 0.0
