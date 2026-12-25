class_name HudTags
extends HudWidget
## Names and health over the other robots, and arrows at the screen edge toward those out of view.

const BAR := Vector2(96, 7)
const SIGHT_INTERVAL := 0.15

var _sight_wait := 0.0
var _hidden: Dictionary[int, bool] = {}
var _alpha: Dictionary[int, float] = {}
## One per robot. The camera moves all the time, so these are moved and seldom drawn again.
var _marks: Dictionary[int, HudLayer] = {}


func reset() -> void:
	_hidden.clear()
	_alpha.clear()


func _advance(delta: float) -> void:
	if not hud.has_game():
		return
	for id: int in hud.game.robots:
		_alpha[id] = move_toward(_alpha.get(id, 0.0), 0.0 if _hidden.get(id, false) else 1.0, delta * 6.0)


func _physics_process(delta: float) -> void:
	_sight_wait -= delta
	if _sight_wait > 0.0 or not hud.has_game():
		return
	_sight_wait = SIGHT_INTERVAL
	var camera := get_viewport().get_camera_3d()
	if camera == null or not camera.is_inside_tree():
		return
	var space := camera.get_world_3d().direct_space_state
	for id: int in hud.game.robots:
		var robot := hud.robot(id)
		if robot == null or not robot.is_inside_tree() or space == null:
			continue
		# Enemies behind walls keep their secret; team mates are always marked.
		if hud.is_ally(id):
			_hidden[id] = false
			continue
		var query := PhysicsRayQueryParameters3D.create(camera.global_position, _middle(robot), Layers.WORLD)
		_hidden[id] = not space.intersect_ray(query).is_empty()


static func _middle(robot: Robot) -> Vector3:
	var index := robot.blueprint.core_index() if robot.blueprint != null else -1
	var offset := Vector3(robot.blueprint.parts[index].cell) * RobotBlueprint.CELL if index >= 0 else Vector3.ZERO
	return robot.get_global_transform_interpolated() * offset


func _refresh() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not hud.has_game():
		blank()
		return
	var me := hud.local_robot()
	var screen := Rect2(Vector2.ZERO, size)
	for id: int in _marks:
		if not hud.game.robots.has(id):
			_marks[id].visible = false
	for id: int in hud.game.robots:
		if not _marks.has(id):
			_marks[id] = add_layer(_paint_mark)
		# Showing a hidden mark draws it again, so `visible` is set once, to the final value.
		_marks[id].visible = _place(_marks[id], id, me, camera, screen)


## Moves the mark to its robot. False when it has nothing to show.
func _place(mark: HudLayer, id: int, me: Robot, camera: Camera3D, screen: Rect2) -> bool:
	var robot := hud.robot(id)
	if robot == null or robot == me or not robot.alive or not robot.is_inside_tree():
		return false
	var middle := _middle(robot)
	if not camera.is_position_behind(middle) and screen.has_point(camera.unproject_position(middle)):
		return _place_tag(mark, id, robot, camera, middle)
	if hud.state() != Match.State.FIGHT:
		return false
	_place_arrow(mark, id, camera, middle)
	return true


func _place_tag(mark: HudLayer, id: int, robot: Robot, camera: Camera3D, middle: Vector3) -> bool:
	var alpha: float = _alpha.get(id, 1.0)
	if alpha <= 0.01:
		return false
	var at := camera.unproject_position(middle + Vector3.UP * 1.5)
	at.y = maxf(at.y, 130.0)
	mark.position = at.round()
	mark.rotation = 0.0
	mark.modulate.a = alpha * clampf(1.25 - camera.global_position.distance_to(middle) / 90.0, 0.45, 1.0)
	mark.redraw_for([true, hud.color_of(id), hud.name_of(id), clampf(robot.health_fraction(), 0.0, 1.0),
		clampf(robot.shield / robot.shield_max, 0.0, 1.0) if robot.shield_max > 0.0 else 0.0])
	return true


func _place_arrow(mark: HudLayer, id: int, camera: Camera3D, target: Vector3) -> void:
	var local := camera.global_transform.affine_inverse() * target
	var direction := Vector2(local.x, -local.y)
	if local.z > 0.0:
		# Behind the camera: point along the turn that brings it into view.
		direction = Vector2(local.x, absf(local.z) * 0.35)
	if direction.length() < 0.001:
		direction = Vector2.DOWN
	direction = direction.normalized()
	mark.position = size * 0.5 + direction * Vector2(size.x * 0.36, size.y * 0.33)
	mark.rotation = direction.angle()
	mark.modulate.a = 1.0
	mark.redraw_for([false, hud.color_of(id)])


## Drawn around the origin; an arrow points to the right.
func _paint_mark(on: HudLayer) -> void:
	var color: Color = on.look[1]
	var dark := Color(0.02, 0.025, 0.035)
	if not on.look[0]:
		on.draw_colored_polygon(PackedVector2Array([Vector2(20, 0), Vector2(-8, -14.5), Vector2(-8, 14.5)]), Color(dark, 0.6))
		on.draw_colored_polygon(PackedVector2Array([Vector2(15, 0), Vector2(-5, -10), Vector2(-5, 10)]), Color(color, 0.85))
		return
	on.label(Vector2(0, -8), on.look[2], &"bold", 17, color.lightened(0.35), 0, 6, 200.0)
	var rect := Rect2(Vector2(BAR.x * -0.5, 0), BAR)
	on.draw_rect(rect.grow(2.0), Color(dark, 0.8))
	on.draw_rect(Rect2(rect.position, Vector2(BAR.x * on.look[3], BAR.y)), color)
	if on.look[4] > 0.0:
		on.draw_rect(Rect2(rect.position + Vector2(0, -4), Vector2(BAR.x * on.look[4], 3)), Color("b3a6ff"))
