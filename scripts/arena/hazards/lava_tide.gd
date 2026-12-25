class_name LavaTide
extends ArenaHazard
## Lava that floods the low ground and drains away again. Between floods it still stands in the
## deepest hollows. Whatever is under the surface burns.

const WARN := 5.0
const RISE := 3.0
const HOLD := 7.0
const DRAIN := 4.0
const INTERVAL := 0.25
const BURN := 7.0
## Bots smell the way to dry ground this far off, in metres.
const SCENT := 14.0
## Rise over 2 m that still counts as a slope.
const CLIMB := 0.8
const AROUND: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]

var low := -0.7
var high := 1.6
## Ground material whose cracks announce the flood.
var ground: ShaderMaterial
var _terrain: ArenaTerrain
var _radius := 40.0
var _reach := BoxShape3D.new()
var _wait := 0.0
## Height of the ground and metres to drive to dry ground, one value per 2 m. Covers `_side`
## cells each way.
var _ground := PackedFloat32Array()
var _way := PackedFloat32Array()
var _side := 0


static func create(terrain: ArenaTerrain, radius: float, low_level: float, high_level: float, start: float, cycle: float) -> LavaTide:
	var tide := LavaTide.new()
	tide.name = "LavaTide"
	tide.collision_layer = 0
	tide._terrain = terrain
	tide._radius = radius
	tide.low = low_level
	tide.high = high_level
	tide.offset = start
	tide.period = cycle
	tide.warning_event = &"tide_warning"
	tide.strike_event = &"lava_rise"
	tide._side = ceili(radius * 0.5) + 1
	tide._find_ways()
	return tide


func stage_at(clock: float) -> Stage:
	var t := phase(clock)
	if t < 0.0 or t >= WARN + RISE + HOLD + DRAIN:
		return Stage.IDLE
	return Stage.WARNING if t < WARN else Stage.ACTIVE


func level(clock: float) -> float:
	var t := phase(clock) - WARN
	if t < 0.0:
		return low
	return lerpf(low, high, smoothstep(0.0, RISE, t) * (1.0 - smoothstep(RISE + HOLD, RISE + HOLD + DRAIN, t)))


func apply_clock(clock: float) -> void:
	position.y = level(clock)
	if ground == null:
		return
	var t := phase(clock)
	var heat := 0.12
	if stage_at(clock) == Stage.WARNING:
		heat = lerpf(0.25, 1.0, t / WARN) * (0.72 + 0.28 * cos(t * 7.0))
	elif stage_at(clock) == Stage.ACTIVE:
		heat = lerpf(1.0, 0.12, smoothstep(WARN + RISE + HOLD, WARN + RISE + HOLD + DRAIN, t))
	ground.set_shader_parameter(&"heat", heat)


## The hollows burn at all times, so this does not wait for a strike.
func tick(delta: float) -> void:
	super(delta)
	_wait -= delta
	if _wait > 0.0:
		return
	_wait += INTERVAL
	const DEPTH := 6.0
	_reach.size = Vector3(_radius * 2.0, DEPTH, _radius * 2.0)
	for robot in robots_in(_reach, global_transform.translated(Vector3.DOWN * DEPTH * 0.5)):
		_burn(robot)


## Eats at the strongest submerged part, so that the damage spreads.
func _burn(robot: Robot) -> void:
	var worst := -1
	for i in robot.parts.size():
		var part := robot.parts[i]
		if part.alive and part.shape.global_position.y < global_position.y + 0.1 and (worst < 0 or part.hp > robot.parts[worst].hp):
			worst = i
	if worst < 0:
		return
	var at := robot.parts[worst].shape.global_position
	robot.apply_damage(worst, BURN, 0, at)
	if may_hit(robot, 0.6):
		GameEvents.arena_event.emit(&"lava_burn", Vector3(at.x, global_position.y, at.z))


func event_position() -> Vector3:
	return Vector3(0, high, 0)


func danger(pos: Vector3, clock: float) -> float:
	if pos.y < level(clock) + 0.15:
		return 1.0
	if pos.y > high + 0.25:
		return 0.0
	if stage_at(clock) == Stage.IDLE:
		return 0.05
	if phase(clock) > WARN + RISE + HOLD:
		return 0.3
	return lerpf(0.55, 0.98, clampf(_distance_to_dry(pos) / SCENT, 0.0, 1.0))


## Follows the shortest way up for a few metres. Going straight for dry ground would end at a cliff.
func way_out(pos: Vector3, clock: float) -> Vector3:
	if stage_at(clock) == Stage.IDLE or phase(clock) > WARN + RISE + HOLD or pos.y > high + 0.25:
		return Vector3.ZERO
	var row := _side * 2 + 1
	var cell := Vector2i(roundi(pos.x * 0.5 + _side), roundi(pos.z * 0.5 + _side))
	cell = cell.clampi(0, row - 1)
	for step in 3:
		var best := cell
		for side in AROUND:
			var other := cell + side
			if Rect2i(0, 0, row, row).has_point(other) and _way[other.y * row + other.x] < _way[best.y * row + best.x] \
					and absf(_cell_height(other) - _cell_height(cell)) < CLIMB * side.length():
				best = other
		cell = best
	var way := Vector3((cell.x - _side) * 2 - pos.x, 0, (cell.y - _side) * 2 - pos.z)
	return way.normalized() if way.length() > 0.5 else Vector3.ZERO


func _distance_to_dry(pos: Vector3) -> float:
	var row := _side * 2 + 1
	var i := clampi(floori(pos.x * 0.5 + _side), 0, row - 2)
	var k := clampi(floori(pos.z * 0.5 + _side), 0, row - 2)
	# The worst corner counts, so that the foot of a cliff does not pass for the way up.
	return maxf(maxf(_way[k * row + i], _way[k * row + i + 1]), maxf(_way[(k + 1) * row + i], _way[(k + 1) * row + i + 1]))


func _cell_height(cell: Vector2i) -> float:
	return _ground[cell.y * (_side * 2 + 1) + cell.x]


## Spreads out from the dry cells over every slope a robot can climb. Cells next to a cliff
## count as longer, which keeps the way clear of walls.
func _find_ways() -> void:
	var row := _side * 2 + 1
	var area := Rect2i(0, 0, row, row)
	for index in row * row:
		_ground.append(_terrain.height_at((index % row - _side) * 2, (index / row - _side) * 2))
	_way.resize(row * row)
	_way.fill(INF)
	var open: Array[Vector2i] = []
	var cost := PackedFloat32Array()
	for index in row * row:
		var cell := Vector2i(index % row, index / row)
		var here := _cell_height(cell)
		cost.append(1.0)
		for side in AROUND:
			if area.has_point(cell + side) and absf(_cell_height(cell + side) - here) >= CLIMB * side.length():
				cost[index] = 2.5
		if here > high + 0.25:
			_way[index] = 0.0
			open.append(cell)
	var next := 0
	while next < open.size():
		var cell := open[next]
		next += 1
		var here := _cell_height(cell)
		for side in AROUND:
			var other := cell + side
			if not area.has_point(other) or absf(_cell_height(other) - here) >= CLIMB * side.length():
				continue
			var index := other.y * row + other.x
			var length := _way[cell.y * row + cell.x] + 2.0 * side.length() * cost[index]
			if length < _way[index] - 0.01:
				_way[index] = length
				open.append(other)
