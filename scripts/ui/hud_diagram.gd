class_name HudDiagram
## The robot as small blocks seen from behind and above, coloured by part health.
## Lost parts stay as outlines.

const ALONG_X := Vector2(0.94, 0.26)
const ALONG_Z := Vector2(-0.52, 0.5)
const ALONG_Y := Vector2(0.0, -0.86)


static func draw(canvas: CanvasItem, robot: Robot, area: Rect2) -> void:
	if robot.blueprint == null:
		return
	# [cell, health fraction or -1 when lost, is_core]
	var blocks: Array[Array] = []
	var filled: Dictionary[Vector3i, bool] = {}
	var low := Vector2.INF
	var high := -Vector2.INF
	for part in robot.parts:
		var lost := not part.alive or part.hp <= 0.0
		var fraction := -1.0 if lost else clampf(part.hp / maxf(part.def.hp, 1.0), 0.0, 1.0)
		for cell in part.placement.world_cells():
			blocks.append([cell, fraction, part.def.category == PartDef.Category.CORE])
			if not lost:
				filled[cell] = true
			var at := _project(Vector3(cell))
			low = low.min(at)
			high = high.max(at)
	if blocks.is_empty():
		return
	var extent := high - low + Vector2(1.6, 1.8)
	var scale := minf(minf(area.size.x / extent.x, area.size.y / extent.y), 26.0)
	var origin := area.get_center() - (low + high) * 0.5 * scale
	blocks.sort_custom(func(a: Array, b: Array) -> bool: return _depth(a[0]) < _depth(b[0]))
	for lost_pass: bool in [true, false]:
		for block in blocks:
			var cell: Vector3i = block[0]
			var fraction: float = block[1]
			if (fraction < 0.0) != lost_pass or (lost_pass and filled.has(cell)):
				continue
			_block(canvas, origin, scale, Vector3(cell), fraction, block[2])


static func _depth(cell: Vector3i) -> int:
	return cell.y * 100 + cell.z * 10 + cell.x


static func _project(at: Vector3) -> Vector2:
	return ALONG_X * at.x + ALONG_Z * at.z + ALONG_Y * at.y


static func _block(canvas: CanvasItem, origin: Vector2, scale: float, cell: Vector3, fraction: float, core: bool) -> void:
	var corners: Array[Vector2] = []
	var half := 0.46
	for offset: Vector3 in [Vector3(-1, 1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1), Vector3(-1, 1, 1),
			Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, -1, -1)]:
		corners.append(origin + _project(cell + offset * half) * scale)
	var top := PackedVector2Array([corners[0], corners[1], corners[2], corners[3]])
	var back := PackedVector2Array([corners[3], corners[2], corners[5], corners[4]])
	var side := PackedVector2Array([corners[2], corners[1], corners[6], corners[5]])
	if fraction < 0.0:
		var faint := Color(UiTheme.BAD, 0.38)
		for face: PackedVector2Array in [top, back, side]:
			var loop := face.duplicate()
			loop.append(face[0])
			canvas.draw_polyline(loop, faint, 1.0)
		return
	var color := UiTheme.health_color(fraction)
	canvas.draw_colored_polygon(back, color.darkened(0.3))
	canvas.draw_colored_polygon(side, color.darkened(0.5))
	canvas.draw_colored_polygon(top, color)
	if core:
		var middle := (corners[3] + corners[5]) * 0.5
		canvas.draw_circle(middle, scale * 0.24, UiTheme.SUNKEN)
		canvas.draw_circle(middle, scale * 0.15, UiTheme.TEXT)
