class_name HudTags
extends HudWidget
## Names and health over the other robots, and arrows at the screen edge toward those out of view.

const BAR := Vector2(96, 7)
const SIGHT_INTERVAL := 0.15
## From the middle of a mark to its corner. Godot skips a Control whose own box is off the screen,
## whatever it draws outside, so the box must hold the longest name.
const REACH := Vector2(110, 40)
## Seconds between looks at a robot's health and shield. A hit shows at once.
const READ_INTERVAL := 0.1

var _sight_wait := 0.0
var _hidden: Dictionary[int, bool] = {}
var _alpha: Dictionary[int, float] = {}
## One per robot. The camera moves all the time, so these are moved and seldom drawn again.
## Each hangs from a Node2D that does the moving, because turning a Control draws it again.
var _marks: Dictionary[int, HudLayer] = {}
## When each mark's contents are due to be read again, on `_clock`.
var _read_at: Dictionary[int, float] = {}
var _clock := 0.0


func _ready() -> void:
	GameEvents.hit.connect(func(id: int, _part: int, _amount: float, _pos: Vector3, _source: int) -> void: _read_at.erase(id))


func reset() -> void:
	_hidden.clear()
	_alpha.clear()
	_read_at.clear()


func _advance(delta: float) -> void:
	_clock += delta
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
			_holder(_marks[id]).visible = false
	for id: int in hud.game.robots:
		if not _marks.has(id):
			_marks[id] = _add_mark()
		# Showing a hidden mark draws it again, so `visible` is set once, to the final value.
		_holder(_marks[id]).visible = _place(_marks[id], id, me, camera, screen)


func _add_mark() -> HudLayer:
	var mark := add_layer(_paint_mark)
	mark.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	mark.size = REACH * 2.0
	mark.position = -REACH
	var holder := Node2D.new()
	remove_child(mark)
	holder.add_child(mark)
	add_child(holder)
	return mark


static func _holder(mark: HudLayer) -> Node2D:
	return mark.get_parent()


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
	var holder := _holder(mark)
	holder.position = at.round()
	holder.rotation = 0.0
	holder.modulate.a = alpha * clampf(1.25 - camera.global_position.distance_to(middle) / 90.0, 0.45, 1.0)
	if _is_due(mark, id, true):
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
	var holder := _holder(mark)
	holder.position = size * 0.5 + direction * Vector2(size.x * 0.36, size.y * 0.33)
	holder.rotation = direction.angle()
	holder.modulate.a = 1.0
	if _is_due(mark, id, false):
		mark.redraw_for([false, hud.color_of(id)])


func _is_due(mark: HudLayer, id: int, as_tag: bool) -> bool:
	if _clock < _read_at.get(id, 0.0) and not mark.look.is_empty() and mark.look[0] == as_tag:
		return false
	_read_at[id] = _clock + READ_INTERVAL
	return true


## Drawn around the middle of its box; an arrow points to the right.
func _paint_mark(on: HudLayer) -> void:
	var color: Color = on.look[1]
	on.draw_set_transform(REACH)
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
