class_name HudReticle
extends HudWidget
## Crosshair, where a railgun really points, hit and kill markers, damage dealt, and where damage comes from.

const HIT_TIME := 0.28
const KILL_TIME := 1.6
const TALLY_TIME := 1.4
const SOURCE_TIME := 1.6
const SIGHT_RADIUS := 27.0
## Sights further from the centre than this, in halves of the screen's height, wait there.
const SIGHT_LIMIT := 0.84

var _hit_age := 9.0
var _hit_power := 0.0
var _kill_age := 9.0
var _kill_name := ""
var _tally := 0.0
var _tally_age := 9.0
var _parts_broken := 0
var _parts_age := 9.0
var _hurt := 0.0
## [{pos: Vector3, id: int, age: float, power: float}]
var _sources: Array[Dictionary] = []
var _crosshair: HudLayer
var _sights: HudLayer


func _ready() -> void:
	_crosshair = add_layer(_paint_crosshair, true)
	_sights = add_layer(_paint_sights, true)
	GameEvents.hit.connect(_on_hit)
	GameEvents.robot_destroyed.connect(_on_robot_destroyed)
	GameEvents.parts_destroyed.connect(_on_parts_destroyed)


func reset() -> void:
	_hit_age = 9.0
	_kill_age = 9.0
	_tally_age = 9.0
	_parts_age = 9.0
	_hurt = 0.0
	_sources.clear()


func _advance(delta: float) -> void:
	_hit_age += delta
	_kill_age += delta
	_tally_age += delta
	_parts_age += delta
	_hurt = move_toward(_hurt, 0.0, delta * 1.3)
	if not _sources.is_empty():
		for source in _sources:
			source.age += delta
		_sources = _sources.filter(func(s: Dictionary) -> bool: return s.age < SOURCE_TIME)


func _refresh() -> void:
	var robot := hud.local_robot()
	var fighting := robot != null and robot.alive and hud.state() == Match.State.FIGHT
	_crosshair.redraw_for([robot.controls_enabled] if fighting else [])
	_sights.redraw_for(_find_sights(robot) if fighting else [])
	var moving := _hit_age < HIT_TIME or _kill_age < KILL_TIME or _parts_age < TALLY_TIME \
		or _tally_age < TALLY_TIME or (fighting and not _sources.is_empty()) or _edge_strength(robot) > 0.01
	# Everything but the crosshair moves or fades all the time it is on screen.
	redraw_for([Engine.get_process_frames()] if moving else [])


func _on_hit(target_id: int, _part: int, amount: float, pos: Vector3, source_id: int) -> void:
	if amount <= 0.0:
		return
	var me := hud.local_id()
	if target_id == me:
		_hurt = minf(_hurt + amount * 0.012, 0.75)
		if source_id == me:
			return
		for source in _sources:
			if source.id == source_id and source_id != 0:
				source.age = 0.0
				source.pos = pos
				source.power = minf(source.power + amount, 100.0)
				return
		_sources.append({pos = pos, id = source_id, age = 0.0, power = amount})
		if _sources.size() > 6:
			_sources.pop_front()
	elif source_id == me:
		_hit_age = 0.0
		_hit_power = clampf(amount / 45.0, 0.0, 1.0)
		if _tally_age > TALLY_TIME:
			_tally = 0.0
		_tally += amount
		_tally_age = 0.0


func _on_parts_destroyed(robot_id: int, indices: PackedInt32Array, source_id: int) -> void:
	if source_id == hud.local_id() and robot_id != source_id:
		if _parts_age > TALLY_TIME:
			_parts_broken = 0
		_parts_broken += indices.size()
		_parts_age = 0.0


func _on_robot_destroyed(robot_id: int, killer_id: int, _pos: Vector3) -> void:
	if killer_id == hud.local_id() and robot_id != killer_id:
		_kill_age = 0.0
		_kill_name = hud.name_of(robot_id)


func _draw() -> void:
	if look.is_empty():
		return
	var robot := hud.local_robot()
	_draw_edges(robot)
	var center := (size * 0.5).round()
	var alive := robot != null and robot.alive
	if alive and hud.state() == Match.State.FIGHT:
		_draw_sources(center, robot)
	if _hit_age < HIT_TIME:
		_draw_cross(center, 9.0 + _hit_power * 4.0, 9.0 + _hit_power * 9.0, 2.5 + _hit_power,
			Color(1, 1, 1, 1.0 - _hit_age / HIT_TIME))
	if _kill_age < KILL_TIME:
		var fade := clampf((KILL_TIME - _kill_age) / 0.5, 0.0, 1.0)
		var pop := 1.0 + maxf(0.0, 0.16 - _kill_age) * 5.0
		_draw_cross(center, 14.0 * pop, 20.0 * pop, 5.0, Color(UiTheme.BAD, fade))
		label(center + Vector2(0, 92), "DESTROYED", &"title", 30, Color(UiTheme.BAD, fade), 0, 8)
		label(center + Vector2(0, 120), _kill_name, &"bold", 20, Color(UiTheme.TEXT, fade), 0, 6)
	elif _parts_age < TALLY_TIME:
		var parts := "PART TORN OFF" if _parts_broken == 1 else "%d PARTS TORN OFF" % _parts_broken
		label(center + Vector2(0, 76), parts, &"display", 18,
			Color(UiTheme.ACCENT, clampf((TALLY_TIME - _parts_age) * 3.0, 0.0, 1.0)), 0, 6)
	if _tally_age < TALLY_TIME and _tally >= 1.0:
		label(center + Vector2(38, -20), str(roundi(_tally)), &"digits", 22,
			Color(UiTheme.TEXT, clampf((TALLY_TIME - _tally_age) * 3.0, 0.0, 1.0)), -1, 6)


func _paint_crosshair(on: HudLayer) -> void:
	var center := (size * 0.5).round()
	var armed: bool = on.look[0]
	var color := Color(UiTheme.TEXT, 0.95 if armed else 0.4)
	var shadow := Color(0, 0, 0, 0.55 if armed else 0.25)
	for pass_index in 2:
		var tint := shadow if pass_index == 0 else color
		var thick := 5.0 if pass_index == 0 else 2.5
		var extra := 1.25 if pass_index == 0 else 0.0
		for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
			on.draw_line(center + direction * (11.0 - extra), center + direction * (21.0 + extra), tint, thick)
		on.draw_circle(center, 3.2 if pass_index == 0 else 2.0, tint if pass_index == 0 else UiTheme.ACCENT)


## [[offset from the centre in whole pixels, WeaponSystem.Sight]] for every gun that has a sight.
func _find_sights(robot: Robot) -> Array:
	var camera := get_viewport().get_camera_3d() as OrbitCamera
	if camera == null or not is_instance_valid(robot.weapons):
		return []
	return robot.weapons.sights().map(func(sight: Dictionary) -> Array:
		var offset := camera.from_crosshair(sight.pos).limit_length(SIGHT_LIMIT)
		return [(offset * size.y * 0.5).round(), sight.state])


func _paint_sights(on: HudLayer) -> void:
	var center := (size * 0.5).round()
	for sight: Array in on.look:
		var at: Vector2 = center + sight[0]
		var color: Color = {WeaponSystem.Sight.ON_AIM: UiTheme.GOOD, WeaponSystem.Sight.OFF_AIM: UiTheme.TEXT,
			WeaponSystem.Sight.NO_SHOT: UiTheme.BAD}[sight[1]]
		on.draw_arc(at, SIGHT_RADIUS, 0.0, TAU, 48, Color(0, 0, 0, 0.55), 5.0, true)
		on.draw_arc(at, SIGHT_RADIUS, 0.0, TAU, 48, color, 2.5, true)
		if sight[1] == WeaponSystem.Sight.NO_SHOT:
			# Not by colour alone.
			var slash := Vector2.from_angle(-PI / 4.0) * SIGHT_RADIUS
			on.draw_line(at - slash, at + slash, Color(0, 0, 0, 0.55), 5.0, true)
			on.draw_line(at - slash, at + slash, color, 2.5, true)


func _draw_cross(center: Vector2, inner: float, length: float, thick: float, color: Color) -> void:
	for x: int in [-1, 1]:
		for y: int in [-1, 1]:
			var direction := Vector2(x, y).normalized()
			draw_line(center + direction * (inner - 1.0), center + direction * (inner + length + 1.0),
				Color(0, 0, 0, color.a * 0.6), thick + 2.5)
			draw_line(center + direction * inner, center + direction * (inner + length), color, thick)


func _draw_sources(center: Vector2, robot: Robot) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	for source in _sources:
		var attacker := hud.robot(source.id)
		var from: Vector3 = attacker.global_position if attacker != null and attacker.is_inside_tree() else source.pos
		var offset := from - robot.global_position
		var local := camera.global_basis.inverse() * offset
		var flat := Vector2(local.x, local.z)
		if flat.length() < 0.05:
			continue
		var angle := flat.angle()
		var fade := clampf((SOURCE_TIME - source.age) / 0.6, 0.0, 1.0)
		var spread := 0.2 + clampf(source.power / 100.0, 0.0, 1.0) * 0.25
		var color := Color(UiTheme.BAD, fade)
		var radius := 150.0
		draw_arc(center, radius, angle - spread, angle + spread, 20, Color(0, 0, 0, fade * 0.5), 13.0)
		draw_arc(center, radius, angle - spread, angle + spread, 20, color, 8.0)
		var out := Vector2.from_angle(angle)
		var side := out.orthogonal()
		draw_colored_polygon(PackedVector2Array([center + out * (radius + 24.0),
			center + out * (radius + 6.0) + side * 13.0, center + out * (radius + 6.0) - side * 13.0]), color)


## How red the screen edges are: when hurt, and in a slow pulse while the core is nearly gone.
func _edge_strength(robot: Robot) -> float:
	var strength := _hurt
	if robot != null and robot.alive and robot.blueprint != null and robot.blueprint.core_index() >= 0 \
			and robot.parts.size() > robot.blueprint.core_index() and robot.core_fraction() < 0.3:
		strength = maxf(strength, 0.22 + 0.12 * sin(Time.get_ticks_msec() * 0.006))
	return strength


func _draw_edges(robot: Robot) -> void:
	var strength := _edge_strength(robot)
	if strength <= 0.01:
		return
	# Two rings, so the red falls off quickly and then trails out.
	_ring(0.0, size.y * 0.06, strength * 0.75, strength * 0.28)
	_ring(size.y * 0.06, size.y * 0.17, strength * 0.28, 0.0)


func _ring(outer_inset: float, inner_inset: float, outer_alpha: float, inner_alpha: float) -> void:
	var outer := _corners(outer_inset)
	var inner := _corners(inner_inset)
	var hot := Color(UiTheme.BAD, outer_alpha)
	var cool := Color(UiTheme.BAD, inner_alpha)
	for side in 4:
		var next := (side + 1) % 4
		draw_polygon(PackedVector2Array([outer[side], outer[next], inner[next], inner[side]]),
			PackedColorArray([hot, hot, cool, cool]))


func _corners(inset: float) -> Array[Vector2]:
	return [Vector2(inset, inset), Vector2(size.x - inset, inset), size - Vector2(inset, inset), Vector2(inset, size.y - inset)]
