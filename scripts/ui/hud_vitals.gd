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


func reset() -> void:
	_trail = 1.0
	_hull_seen = 1.0
	_speed = 0.0
	_last_robot = 0


func _process(delta: float) -> void:
	super(delta)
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


func _draw() -> void:
	var robot := hud.local_robot()
	if robot == null or not robot.alive:
		return
	var at := Vector2(EDGE, size.y - EDGE - BOX.y)
	plate(Rect2(at, BOX), BACKING, 18.0)
	draw_rect(Rect2(at + Vector2(0, 18), Vector2(3, BOX.y - 18)), UiTheme.ACCENT)
	HudDiagram.draw(self, robot, Rect2(at + Vector2(14, 8), DIAGRAM))

	var x := at.x + 206.0
	var has_shield := robot.shield_max > 0.0
	var rows := 4 if has_shield else 3
	var step := (BOX.y - 22.0) / rows
	var y := at.y + 14.0 + step * 0.5
	var hull := robot.health_fraction()
	_gauge(Vector2(x, y), "HULL", hull, UiTheme.health_color(hull), "%d%%" % ceili(hull * 100.0), 20.0, _trail)
	y += step
	var core := _core(robot)
	var core_color := UiTheme.health_color(core)
	if core < 0.3 and fmod(Time.get_ticks_msec() * 0.001, 0.5) < 0.25:
		core_color = UiTheme.TEXT
	_gauge(Vector2(x, y), "CORE", core, core_color, "%d%%" % ceili(core * 100.0))
	if has_shield:
		y += step
		var shield := robot.shield / robot.shield_max
		_gauge(Vector2(x, y), "SHIELD", shield, Color("9d8cff"), str(roundi(robot.shield)))
	y += step
	var energy := robot.energy / robot.energy_max if robot.energy_max > 0.0 else 0.0
	var energy_color := UiTheme.ENERGY
	if energy < 0.18 and robot.energy_max > 0.0 and fmod(Time.get_ticks_msec() * 0.001, 0.4) < 0.2:
		energy_color = UiTheme.BAD
	_gauge(Vector2(x, y), "ENERGY", energy, energy_color, str(roundi(robot.energy)))

	var dial := Vector2(at.x + BOX.x - 18.0, at.y + BOX.y - 20.0)
	label(dial - Vector2(0, 22), str(roundi(_speed * 3.6)), &"digits", 40, UiTheme.TEXT, 1)
	label(dial, "KM/H", &"display", 15, UiTheme.MUTED, 1)


func _gauge(at: Vector2, title: String, fraction: float, color: Color, value: String, height := 13.0, trail := 0.0) -> void:
	label(at + Vector2(0, 6), title, &"display", 16, UiTheme.MUTED)
	bar(Rect2(at + Vector2(72, -height * 0.5), Vector2(BAR_WIDTH - 40.0, height)), fraction, color, trail)
	label(at + Vector2(BAR_WIDTH + 98.0, 6), value, &"digits", 18, UiTheme.TEXT, 1)


static func _core(robot: Robot) -> float:
	var index := robot.blueprint.core_index() if robot.blueprint != null else -1
	return robot.core_fraction() if index >= 0 and index < robot.parts.size() else 0.0
