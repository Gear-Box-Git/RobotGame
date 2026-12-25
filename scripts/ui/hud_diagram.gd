class_name HudDiagram
extends RefCounted
## The robot as small blocks seen from behind and above, coloured by part health.
## Lost parts stay as outlines. The shape is worked out once, so new colours are cheap.

const ALONG_X := Vector2(0.94, 0.26)
const ALONG_Z := Vector2(-0.52, 0.5)
const ALONG_Y := Vector2(0.0, -0.86)
const HALF := 0.46
## Two triangles for each of the back, side and top face, four points a face.
const FACES: Array[int] = [0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7, 8, 9, 10, 8, 10, 11]
const FACE_POINTS := 12
const DOT_POINTS := 24


class Block:
	extends RefCounted
	var part: int
	var cell: Vector3i
	var is_core: bool
	## Index of its first point.
	var first: int


## Farthest first.
var _blocks: Array[Block] = []
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()
## Health the colours and indices were made for, per part. -1 when lost.
var _health := PackedFloat32Array()


func _init(robot: Robot, area: Rect2) -> void:
	if robot.blueprint == null:
		return
	var low := Vector2.INF
	var high := -Vector2.INF
	for part in robot.parts:
		for cell in part.placement.world_cells():
			var block := Block.new()
			block.part = part.index
			block.cell = cell
			block.is_core = part.def.category == PartDef.Category.CORE
			_blocks.append(block)
			var at := _project(Vector3(cell))
			low = low.min(at)
			high = high.max(at)
	if _blocks.is_empty():
		return
	var extent := high - low + Vector2(1.6, 1.8)
	var scale := minf(minf(area.size.x / extent.x, area.size.y / extent.y), 26.0)
	var origin := area.get_center() - (low + high) * 0.5 * scale
	_blocks.sort_custom(func(a: Block, b: Block) -> bool: return _depth(a.cell) < _depth(b.cell))
	for block in _blocks:
		_shape(block, origin, scale)


## `health` is the fraction left of each part, or -1 when it is lost.
func draw(canvas: CanvasItem, health: PackedFloat32Array) -> void:
	if _blocks.is_empty():
		return
	_update(health)
	_outline_lost(canvas)
	if not _indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), _indices, _points, _colors)


static func _depth(cell: Vector3i) -> int:
	return cell.y * 100 + cell.z * 10 + cell.x


static func _project(at: Vector3) -> Vector2:
	return ALONG_X * at.x + ALONG_Z * at.z + ALONG_Y * at.y


func _shape(block: Block, origin: Vector2, scale: float) -> void:
	var corners: Array[Vector2] = []
	for offset: Vector3 in [Vector3(-1, 1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1), Vector3(-1, 1, 1),
			Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, -1, -1)]:
		corners.append(origin + _project(Vector3(block.cell) + offset * HALF) * scale)
	block.first = _points.size()
	for corner: int in [3, 2, 5, 4, 2, 1, 6, 5, 0, 1, 2, 3]:
		_points.append(corners[corner])
	if block.is_core:
		var middle := (corners[3] + corners[5]) * 0.5
		for radius: float in [scale * 0.24, scale * 0.15]:
			for i in DOT_POINTS:
				_points.append(middle + Vector2.from_angle(TAU * i / DOT_POINTS) * radius)
	_colors.resize(_points.size())
	if block.is_core:
		for i in DOT_POINTS:
			_colors[block.first + FACE_POINTS + i] = UiTheme.SUNKEN
			_colors[block.first + FACE_POINTS + DOT_POINTS + i] = UiTheme.TEXT


func _update(health: PackedFloat32Array) -> void:
	var rebuild := _health.size() != health.size()
	if rebuild:
		_health.resize(health.size())
		_health.fill(-2.0)
	for block in _blocks:
		var fraction := health[block.part]
		var before := _health[block.part]
		if fraction == before:
			continue
		rebuild = rebuild or (fraction < 0.0) != (before < 0.0)
		if fraction >= 0.0:
			var color := UiTheme.health_color(fraction)
			var back := color.darkened(0.3)
			var side := color.darkened(0.5)
			for i in 4:
				_colors[block.first + i] = back
				_colors[block.first + 4 + i] = side
				_colors[block.first + 8 + i] = color
	_health = health
	if not rebuild:
		return
	_indices.clear()
	for block in _blocks:
		if health[block.part] < 0.0:
			continue
		for i in FACES:
			_indices.append(block.first + i)
		if block.is_core:
			for dot in 2:
				var start := block.first + FACE_POINTS + dot * DOT_POINTS
				for i in range(1, DOT_POINTS - 1):
					_indices.append_array([start, start + i, start + i + 1])


func _outline_lost(canvas: CanvasItem) -> void:
	var filled: Dictionary[Vector3i, bool] = {}
	for block in _blocks:
		if _health[block.part] >= 0.0:
			filled[block.cell] = true
	if filled.size() == _blocks.size():
		return
	var faint := Color(UiTheme.BAD, 0.38)
	for block in _blocks:
		if filled.has(block.cell):
			continue
		for face: int in [8, 0, 4]:
			var loop := _points.slice(block.first + face, block.first + face + 4)
			loop.append(loop[0])
			canvas.draw_polyline(loop, faint, 1.0)
