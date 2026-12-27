class_name RouteMap
extends RefCounted
## Where robots can drive in an arena, as a grid that finds ways around walls, poles, rocks and holes.
## It is measured from the collision shapes, so a new arena needs nothing extra. Bots share one map
## (Arena.routes); it is measured a few rows per tick because a whole arena at once would stutter.
##
## A column of the grid can have several floors, such as the ground and the bridge above it.

const CELL := 1.0
const FLOORS := 3
const ROWS_PER_TICK := 3
## Rise over one metre that wheels still manage.
const CLIMB := 0.75
## Steeper than this it often slides back, so other ways are better.
const EASY_CLIMB := 0.5
## How far around a snag to stay away, and for how many ticks.
const SNAG_SIZE := 1.6
const SNAG_TICKS := 600
## Extra room to keep from a drop into nothing: scraping along a wall is harmless, sliding off is not.
const EDGE_MARGIN := 0.7
## Deepest ledge worth jumping off, and how much farther it may drive to avoid that, roughly in metres.
const DROP := 2.6
const DROP_COST := 10.0
## Lower bumps than this do not stop a wheel.
const BUMP := 0.25
const HEADROOM := 1.7
## Half widths of robots that get a network of their own; others use the next larger one.
const SIZES: Array[float] = [1.0, 1.6, 2.3]
const FAR := 6.0
## Squares of two cells whose danger is looked up each tick, or more so that the whole map takes no longer than DANGER_TICKS.
const DANGER_PER_TICK := 40
const DANGER_TICKS := 50
## Floors handled per tick while the distances to walls spread out.
const SPREAD_PER_TICK := 1200
const AROUND: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1), Vector2i(1, -1)]

var ready := false

var _arena: Arena
var _origin := Vector3.ZERO
var _width := 0
var _depth := 0
var _top := 0.0
var _bottom := 0.0
## Height of each floor, INF where there is none that a robot fits on.
var _heights := PackedFloat32Array()
## Columns without any ground at all.
var _holes: Dictionary[int, bool] = {}
## Metres to the nearest wall or hole, at most FAR. Less by EDGE_MARGIN for holes.
var _room := PackedFloat32Array()
var _danger := PackedByteArray()
## Steepest way up from here, rise per metre.
var _steep := PackedFloat32Array()
## Tick until which to avoid a floor because someone got stuck there.
var _snags: Dictionary[int, int] = {}
## Bit per direction in AROUND: where it can drive on, and where only by jumping off a ledge.
var _links := PackedByteArray()
var _drops := PackedByteArray()
var _nets: Array[AStar3D] = []
var _row := 0
var _linked := 0
var _edged := 0
## Floors whose neighbours may be closer to a wall than known so far, and how many of them are done.
var _edge: Array[int] = []
var _spread := 0
var _netted := 0
## Points in the nets so far. Those after the floors stand for jumps.
var _extra := 0
## Floors to look up danger for: one per square of two cells.
var _watched := PackedInt32Array()
var _next_watched := 0
var _last_frame := -1
var _ray := PhysicsRayQueryParameters3D.new()
var _fit := PhysicsShapeQueryParameters3D.new()


func _init(arena: Arena) -> void:
	_arena = arena
	var space := arena.bounds()
	# Off the whole metres, where blocks meet: a ray that runs down a seam misses both.
	_origin = space.position + Vector3(0.137, 0.0, 0.083)
	_width = ceili(space.size.x / CELL) + 1
	_depth = ceili(space.size.z / CELL) + 1
	_top = space.end.y
	_bottom = maxf(space.position.y - 6.0, arena.kill_height)
	var count := _width * _depth * FLOORS
	_heights.resize(count)
	_heights.fill(INF)
	_room.resize(count)
	_room.fill(FAR)
	_danger.resize(count)
	_steep.resize(count)
	_links.resize(count)
	_drops.resize(count)
	# Machines that move are danger, not walls.
	var moving: Array[RID] = []
	for hazard in arena.hazards:
		if not hazard.is_floor:
			moving.append(hazard.get_rid())
	_ray.collision_mask = Layers.WORLD
	_ray.exclude = moving
	var body := BoxShape3D.new()
	body.size = Vector3(CELL, HEADROOM - 0.5, CELL)
	_fit.shape = body
	_fit.collision_mask = Layers.WORLD
	_fit.exclude = moving


## Every bot calls this each tick; the first one does the work.
func update() -> void:
	var frame := Engine.get_physics_frames()
	if frame == _last_frame:
		return
	_last_frame = frame
	if ready:
		_watch_danger()
		for at: int in _snags.keys():
			if frame > _snags[at]:
				_snags.erase(at)
				_weigh(at)
	else:
		_measure_some()


## Measures everything at once, for tests and tools.
func finish() -> void:
	while not ready:
		_measure_some()
	for i in DANGER_TICKS:
		_watch_danger()


## Someone got stuck at `pos`: everyone goes around it for a while.
func report_snag(pos: Vector3) -> void:
	if not ready:
		return
	for z in range(-2, 3):
		for x in range(-2, 3):
			var at := floor_at(pos + Vector3(x, 0, z) * CELL)
			if at >= 0 and Vector2(_place(at).x - pos.x, _place(at).z - pos.z).length() < SNAG_SIZE:
				_snags[at] = Engine.get_physics_frames() + SNAG_TICKS
				_weigh(at)


func _weigh(at: int) -> void:
	for k in SIZES.size():
		_nets[k].set_point_weight_scale(at, _weight(at, SIZES[k]))


## Whether a robot that wide can drive straight there without jumping. Ends count as wide enough: it already stands
## there, or wants to touch an enemy who does.
func is_straight(from: Vector3, to: Vector3, half_width: float) -> bool:
	var length := Vector2(to.x - from.x, to.z - from.z).length()
	return free_way(from, to - from, length, half_width) >= length - 0.01


## Metres it can drive that way before it scrapes along something, at most `limit`.
func free_way(from: Vector3, direction: Vector3, limit: float, half_width: float) -> float:
	var at := floor_at(from) if ready else -1
	if at < 0:
		return limit
	var way := Vector3(direction.x, 0.0, direction.z).normalized()
	var room := _room[at]
	var step := CELL * 0.5
	var distance := step
	while distance < limit:
		var next := _follow(at, from + way * distance)
		if next < 0:
			return distance - step
		var wide := _room[next]
		# Leaving a tight spot is fine, going deeper into one is not.
		if wide < half_width and wide < room and limit - distance > half_width:
			return distance - step
		if _danger[next] > 0 and _danger[at] == 0 or _snags.has(next) and not _snags.has(at):
			return distance - step
		at = next
		room = wide
		distance += step
	return limit


## Where to head now to get from one place to the other, or `to` itself when the way is free or unknown.
func next_point(from: Vector3, to: Vector3, half_width: float) -> Vector3:
	if not ready:
		return to
	var start := _nearest_floor(from)
	var goal := _nearest_floor(to)
	if start < 0 or goal < 0:
		return to
	if floor_at(from) < 0:
		# Pressed against something: back to where the map knows the ground first.
		return _place(start)
	if is_straight(from, to, half_width):
		return to
	var path := _net_for(half_width).get_id_path(start, goal, true)
	if path.size() < 2:
		return to
	# A ledge to jump off: aim for the ground below.
	if path[1] >= _heights.size():
		return _place(path[2])
	# The farthest point in a straight line, so that it cuts corners as far as its width allows.
	var best := _place(path[1])
	for i in range(2, path.size(), 2):
		if path[i] >= _heights.size() or path[i - 1] >= _heights.size():
			break
		var point := _place(path[i])
		if not is_straight(from, point, half_width):
			break
		best = point
	return best


## Where to head to leave the danger it stands in by the shortest drivable way, or `from` if unknown.
func way_out(from: Vector3) -> Vector3:
	var start := _nearest_floor(from) if ready else -1
	if start < 0 or _danger[start] == 0:
		return from
	var came_from: Dictionary[int, int] = {start: -1}
	var queue: Array[int] = [start]
	var next := 0
	while next < queue.size() and next < 400:
		var at := queue[next]
		next += 1
		if _danger[at] == 0:
			# A few steps along the way there.
			var steps: Array[int] = []
			while at >= 0:
				steps.append(at)
				at = came_from[at]
			return _place(steps[maxi(steps.size() - 4, 0)])
		var cell := at / FLOORS
		for direction in AROUND.size():
			if _links[at] & (1 << direction):
				var other := _neighbour(at, cell, direction)
				if not came_from.has(other) and _heights[other] - _heights[at] < EASY_CLIMB * AROUND[direction].length():
					came_from[other] = at
					queue.append(other)
	return from


## Whether there is any way for a robot that wide, for tools that pick places at random.
func is_connected_to(from: Vector3, to: Vector3) -> bool:
	var start := floor_at(from)
	var goal := floor_at(to)
	return start >= 0 and goal >= 0 and not _nets[0].get_id_path(start, goal).is_empty()


func room_at(pos: Vector3) -> float:
	var at := floor_at(pos)
	return _room[at] if at >= 0 else 0.0


## The floor below `pos`, or -1.
func floor_at(pos: Vector3) -> int:
	var column := _column(roundi((pos.x - _origin.x) / CELL), roundi((pos.z - _origin.z) / CELL))
	if column < 0:
		return -1
	for i in range(column, column + FLOORS):
		if _heights[i] <= pos.y + 0.5 and _heights[i] > pos.y - 4.0:
			return i
	return -1


func _nearest_floor(pos: Vector3) -> int:
	var at := floor_at(pos)
	if at >= 0:
		return at
	var best := -1
	var best_distance := INF
	for z in range(-3, 4):
		for x in range(-3, 4):
			var other := floor_at(pos + Vector3(x, 0, z) * CELL)
			if other >= 0:
				var distance := _place(other).distance_squared_to(pos)
				if distance < best_distance:
					best_distance = distance
					best = other
	return best


## The floor at `pos` that can be driven to from the floor `at` next to it, or -1.
func _follow(at: int, pos: Vector3) -> int:
	var x := roundi((pos.x - _origin.x) / CELL)
	var z := roundi((pos.z - _origin.z) / CELL)
	var cell := at / FLOORS
	var side := Vector2i(x - cell % _width, z - cell / _width)
	if side == Vector2i.ZERO:
		return at
	var direction := AROUND.find(side)
	if direction < 0 or _links[at] & (1 << direction) == 0:
		return -1
	return _link_end(at, _column(x, z))


func _net_for(half_width: float) -> AStar3D:
	for i in SIZES.size():
		if half_width <= SIZES[i]:
			return _nets[i]
	return _nets[-1]


func _column(x: int, z: int) -> int:
	return (z * _width + x) * FLOORS if x >= 0 and z >= 0 and x < _width and z < _depth else -1


func _place(at: int) -> Vector3:
	var cell := at / FLOORS
	return Vector3(_origin.x + (cell % _width) * CELL, _heights[at], _origin.z + (cell / _width) * CELL)


# --- measuring ----------------------------------------------------------------------------------

func _measure_some() -> void:
	var space := _arena.get_world_3d().direct_space_state
	for i in ROWS_PER_TICK:
		if _row < _depth:
			for x in _width:
				_measure_column(space, x, _row)
			_row += 1
		elif _linked < _depth:
			for x in _width:
				for at in range(_column(x, _linked), _column(x, _linked) + FLOORS):
					if _heights[at] < INF:
						_link(space, at, x, _linked)
			_linked += 1
		elif _edged < _depth:
			_find_edges(_edged)
			_edged += 1
		elif _spread < _edge.size():
			_spread_room()
			return
		elif _extra == 0:
			_edge.clear()
			_spread = 0
			_pick_watched()
			_extra = _heights.size()
			return
		elif _nets.size() < SIZES.size():
			_nets.append(_start_net(SIZES[_nets.size()]))
			return
		elif _netted < _depth:
			_connect_row(_netted)
			_netted += 1
		else:
			ready = true
			return


func _measure_column(space: PhysicsDirectSpaceState3D, x: int, z: int) -> void:
	var at := _column(x, z)
	var end := at + FLOORS
	var from := Vector3(_origin.x + x * CELL, _top, _origin.z + z * CELL)
	for attempt in 8:
		_ray.from = from
		_ray.to = Vector3(from.x, _bottom, from.z)
		var hit := space.intersect_ray(_ray)
		if hit.is_empty() and attempt == 0:
			_holes[at] = true
		if hit.is_empty() or at == end:
			return
		var ground: Vector3 = hit.position
		_fit.transform.origin = ground + Vector3.UP * (HEADROOM + 0.5) * 0.5
		if (hit.normal as Vector3).y > 0.65 and space.intersect_shape(_fit, 1).is_empty():
			_heights[at] = ground.y
			at += 1
		from.y = ground.y - 0.05


## Highest floor of a neighbouring column that can be reached from `at`, or -1.
func _link_end(at: int, column: int) -> int:
	if column < 0:
		return -1
	for other in range(column, column + FLOORS):
		var rise := _heights[other] - _heights[at]
		if rise < CLIMB * 1.42 and rise > -DROP:
			return other
	return -1


func _neighbour(at: int, cell: int, direction: int) -> int:
	return _link_end(at, _column(cell % _width + AROUND[direction].x, cell / _width + AROUND[direction].y))


func _link(space: PhysicsDirectSpaceState3D, at: int, x: int, z: int) -> void:
	for direction in AROUND.size():
		var side := AROUND[direction]
		var other := _link_end(at, _column(x + side.x, z + side.y))
		if other < 0 or _heights[other] - _heights[at] > CLIMB * side.length():
			continue
		_ray.from = _place(at) + Vector3.UP * BUMP
		_ray.to = _place(other) + Vector3.UP * BUMP
		if _heights[other] < _heights[at] - CLIMB * side.length():
			_ray.to.y = _ray.from.y
		var hit := space.intersect_ray(_ray)
		if hit.is_empty() or (hit.normal as Vector3).y > 0.65:
			if _heights[other] < _heights[at] - CLIMB * side.length():
				_drops[at] |= 1 << direction
			else:
				_links[at] |= 1 << direction
				_steep[at] = maxf(_steep[at], (_heights[other] - _heights[at]) / side.length())


func _find_edges(z: int) -> void:
	for at in range(_column(0, z), _column(0, z) + _width * FLOORS):
		if _heights[at] < INF and _links[at] | _drops[at] != 255:
			_room[at] = CELL * 0.5
			var cell := at / FLOORS
			for side in AROUND:
				if _holes.has(_column(cell % _width + side.x, cell / _width + side.y)):
					_room[at] = CELL * 0.5 - EDGE_MARGIN
			_edge.append(at)


## Spreads the distance to the nearest wall or hole outwards from there.
func _spread_room() -> void:
	var stop := mini(_spread + SPREAD_PER_TICK, _edge.size())
	while _spread < stop:
		var at := _edge[_spread]
		_spread += 1
		var cell := at / FLOORS
		for direction in AROUND.size():
			if _links[at] & (1 << direction) == 0:
				continue
			var other := _neighbour(at, cell, direction)
			var room := _room[at] + AROUND[direction].length() * CELL
			if room < _room[other] - 0.01:
				_room[other] = room
				_edge.append(other)


func _start_net(size: float) -> AStar3D:
	var net := AStar3D.new()
	net.reserve_space(_width * _depth)
	for at in _heights.size():
		if _heights[at] < INF:
			net.add_point(at, _place(at), _weight(at, size))
	return net


func _pick_watched() -> void:
	for z in range(0, _depth, 2):
		for x in range(0, _width, 2):
			for level in FLOORS:
				# Any floor of the square will do.
				for step: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
					var column := _column(x + step.x, z + step.y)
					if column >= 0 and _heights[column + level] < INF:
						_watched.append(column + level)
						break


func _connect_row(z: int) -> void:
	for at in range(_column(0, z), _column(0, z) + _width * FLOORS):
		for direction in AROUND.size():
			if (_links[at] | _drops[at]) & (1 << direction) == 0:
				continue
			var other := _neighbour(at, at / FLOORS, direction)
			if _links[at] & (1 << direction):
				for net in _nets:
					net.connect_points(at, other, false)
				continue
			# A point of its own in mid-air makes the jump cost extra.
			for net in _nets:
				net.add_point(_extra, _place(at).lerp(_place(other), 0.5), DROP_COST / AROUND[direction].length())
				net.connect_points(at, _extra, false)
				net.connect_points(_extra, other, false)
			_extra += 1


## Tight places stay possible, in case the only way leads through one.
func _weight(at: int, size: float) -> float:
	var weight := 1.0 + maxf(size + 0.5 - _room[at], 0.0) * 0.5
	if _room[at] < size:
		weight += 6.0
	weight += maxf(_steep[at] - EASY_CLIMB, 0.0) * 60.0
	if _snags.has(at):
		weight += 25.0
	return weight + (25.0 if _danger[at] > 0 else 0.0)


## Hazards come and go, so the map keeps asking the arena about them.
func _watch_danger() -> void:
	for i in mini(maxi(DANGER_PER_TICK, ceili(float(_watched.size()) / DANGER_TICKS)), _watched.size()):
		_next_watched = (_next_watched + 1) % _watched.size()
		var at := _watched[_next_watched]
		var danger := int(_arena.danger_at(_place(at)) > 0.5)
		if danger == _danger[at]:
			continue
		var cell := at / FLOORS
		var x := cell % _width & ~1
		var z := cell / _width & ~1
		for dz in 2:
			for dx in 2:
				var other := _column(x + dx, z + dz)
				if other < 0 or _heights[other + at % FLOORS] == INF:
					continue
				other += at % FLOORS
				_danger[other] = danger
				_weigh(other)
