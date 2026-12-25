class_name HudTags
extends HudWidget
## Names and health over the other robots, and arrows at the screen edge toward those out of view.

const BAR := Vector2(96, 7)
const SIGHT_INTERVAL := 0.15

var _sight_wait := 0.0
var _hidden: Dictionary[int, bool] = {}
var _alpha: Dictionary[int, float] = {}


func reset() -> void:
	_hidden.clear()
	_alpha.clear()


func _process(delta: float) -> void:
	super(delta)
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


func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not hud.has_game():
		return
	var me := hud.local_robot()
	for id: int in hud.game.robots:
		var robot := hud.robot(id)
		if robot == null or robot == me or not robot.alive or not robot.is_inside_tree():
			continue
		var middle := _middle(robot)
		var above := middle + Vector3.UP * 1.5
		var on_screen := Rect2(Vector2.ZERO, size).has_point(camera.unproject_position(middle)) and not camera.is_position_behind(middle)
		if on_screen:
			var distance := camera.global_position.distance_to(middle)
			_tag(id, robot, camera.unproject_position(above), distance, _alpha.get(id, 1.0))
		elif hud.state() == Match.State.FIGHT:
			_edge_arrow(id, camera, middle)


func _tag(id: int, robot: Robot, at: Vector2, distance: float, alpha: float) -> void:
	if alpha <= 0.01:
		return
	alpha *= clampf(1.25 - distance / 90.0, 0.45, 1.0)
	at.y = maxf(at.y, 130.0)
	at = at.round()
	var color := hud.color_of(id)
	label(at + Vector2(0, -8), hud.name_of(id), &"bold", 17, Color(color.lightened(0.35), alpha), 0, 6, 200.0)
	var rect := Rect2(at - Vector2(BAR.x * 0.5, 0), BAR)
	var hull := clampf(robot.health_fraction(), 0.0, 1.0)
	draw_rect(rect.grow(2.0), Color(0.02, 0.025, 0.035, 0.8 * alpha))
	draw_rect(Rect2(rect.position, Vector2(BAR.x * hull, BAR.y)), Color(color, alpha))
	if robot.shield_max > 0.0 and robot.shield > 0.0:
		draw_rect(Rect2(rect.position + Vector2(0, -4), Vector2(BAR.x * clampf(robot.shield / robot.shield_max, 0.0, 1.0), 3)),
			Color(Color("b3a6ff"), alpha))


func _edge_arrow(id: int, camera: Camera3D, target: Vector3) -> void:
	var local := camera.global_transform.affine_inverse() * target
	var direction := Vector2(local.x, -local.y)
	if local.z > 0.0:
		# Behind the camera: point along the turn that brings it into view.
		direction = Vector2(local.x, absf(local.z) * 0.35)
	if direction.length() < 0.001:
		direction = Vector2.DOWN
	direction = direction.normalized()
	var at := size * 0.5 + direction * Vector2(size.x * 0.36, size.y * 0.33)
	var side := direction.orthogonal()
	var points := PackedVector2Array([at + direction * 15.0, at + side * 10.0 - direction * 5.0, at - side * 10.0 - direction * 5.0])
	var shadow := PackedVector2Array([at + direction * 20.0, at + side * 14.5 - direction * 8.0, at - side * 14.5 - direction * 8.0])
	draw_colored_polygon(shadow, Color(0.02, 0.025, 0.035, 0.6))
	draw_colored_polygon(points, Color(hud.color_of(id), 0.85))
