class_name Lightning
extends ArenaHazard
## Strikes a list of places one after the other. A ring on the ground shows where it will hit.

const WARN := 2.4
const FLASH := 0.3
const RADIUS := 4.5
const DAMAGE := 62.0

var spots: Array[Vector3] = []
var bolt: Node3D
## One marker per spot.
var rings: Array[Node3D] = []
var lamp: ShaderMaterial
var _sphere := SphereShape3D.new()
var _struck := false


static func create(places: Array[Vector3], start: float, cycle: float) -> Lightning:
	var storm := Lightning.new()
	storm.name = "Lightning"
	storm.collision_layer = 0
	storm.spots = places
	storm.offset = start
	storm.period = cycle
	storm.warning_event = &"lightning_warning"
	storm.strike_event = &"lightning_zap"
	storm._sphere.radius = RADIUS
	return storm


## Index of the place it hits in this cycle.
func turn(clock: float) -> int:
	return floori(maxf(clock - offset, 0.0) / period) % spots.size()


func stage_at(clock: float) -> Stage:
	var t := phase(clock)
	if t < 0.0 or t >= WARN + FLASH:
		return Stage.IDLE
	return Stage.WARNING if t < WARN else Stage.ACTIVE


func apply_clock(clock: float) -> void:
	var now := turn(clock)
	var stage := stage_at(clock)
	for i in rings.size():
		rings[i].visible = i == now and stage != Stage.IDLE
	if bolt:
		bolt.position = spots[now]
		bolt.rotation.y = now * 2.4
		# Flickers once.
		var t := phase(clock) - WARN
		bolt.visible = stage == Stage.ACTIVE and (t < 0.12 or t > 0.17)
	if lamp and stage == Stage.WARNING:
		var t := phase(clock)
		var beats := 2.0 * t + 7.0 * t * t / (2.0 * WARN)
		lamp.set_shader_parameter(&"level", 1.0 if fmod(beats, 1.0) < 0.55 else 0.3)


func tick(delta: float) -> void:
	super(delta)
	if _stage != Stage.ACTIVE:
		_struck = false


func strike() -> void:
	if _struck:
		return
	_struck = true
	var here := event_position()
	GameEvents.explosion.emit(here + Vector3.UP * 0.4, 3.6, &"shell")
	var touched := robots_in(_sphere, Transform3D(Basis.IDENTITY, here))
	for robot in touched:
		var part := touched[robot]
		var at := robot.parts[part].shape.global_position
		var fall := clampf(1.25 - at.distance_to(here) / RADIUS, 0.3, 1.0)
		robot.apply_damage(part, DAMAGE * fall, 0, at)
		var away := robot.global_position - here
		away.y = 0.0
		robot.apply_central_impulse((away.normalized() * 3.0 + Vector3.UP * 3.5) * fall * robot.mass)


func event_position() -> Vector3:
	return arena.global_transform * spots[turn(arena.clock)]


func danger(pos: Vector3, clock: float) -> float:
	if stage_at(clock) == Stage.IDLE:
		return 0.0
	return 1.0 - smoothstep(RADIUS, RADIUS + 2.5, pos.distance_to(spots[turn(clock)]))
