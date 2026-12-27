class_name RollingStone
extends ArenaHazard
## Stone ball that rests on a round track, then rolls a part of the way round it.

const WARN := 2.5
const ROLL := 7.5
const EASE := 1.2
const DAMAGE := 34.0
## Metres ahead of the ball that count as dangerous while it rolls.
const LOOK := 15.0

var radius := 1.9
var track := 23.0
var lamp: ShaderMaterial
var _from := 0.0
var _share := 0.5
var _reach := SphereShape3D.new()


## Rolls `share` of a turn each cycle on a circle of `track_radius` around the middle, starting at angle `from`.
static func create(track_radius: float, ball_radius: float, from: float, share: float, start: float, cycle: float, model_node: Node3D) -> RollingStone:
	var stone := RollingStone.new()
	stone.name = "RollingStone"
	stone.track = track_radius
	stone.radius = ball_radius
	stone._from = from
	stone._share = share
	stone.offset = start
	stone.period = cycle
	stone.warning_event = &"stone_warning"
	stone.strike_event = &"stone_thud"
	var shape := SphereShape3D.new()
	shape.radius = ball_radius
	stone.add_shape(shape)
	stone._reach.radius = ball_radius + 0.35
	stone.add_child(model_node)
	return stone


func stage_at(clock: float) -> Stage:
	var t := phase(clock)
	if t < 0.0 or t >= WARN + ROLL:
		return Stage.IDLE
	return Stage.WARNING if t < WARN else Stage.ACTIVE


## Angle on the track in radians, 0 at +Z. Never jumps back.
func angle(clock: float) -> float:
	var laps := floorf(maxf(clock - offset, 0.0) / period)
	var t := clampf(phase(clock) - WARN, 0.0, ROLL)
	var left := ROLL - t
	var part := (t - EASE * 0.5) / (ROLL - EASE)
	if t < EASE:
		part = t * t / (2.0 * EASE) / (ROLL - EASE)
	elif left < EASE:
		part = 1.0 - left * left / (2.0 * EASE) / (ROLL - EASE)
	return _from + TAU * _share * (laps + part)


func _place(at: float) -> Vector3:
	return Vector3(sin(at) * track, radius + 0.03, cos(at) * track)


func apply_clock(clock: float) -> void:
	var at := angle(clock)
	var rolled := (at - _from) * track / radius
	transform = Transform3D(Basis(Vector3.UP, at) * Basis(Vector3.FORWARD, rolled), _place(at))
	if lamp:
		var level := 0.12
		if stage_at(clock) == Stage.WARNING:
			level = 1.0 if fmod(phase(clock), 0.5) < 0.28 else 0.15
		elif stage_at(clock) == Stage.ACTIVE:
			level = 1.0
		lamp.set_shader_parameter(&"level", level)


func strike() -> void:
	if phase(arena.clock) > WARN + ROLL - EASE * 0.5:
		return
	var at := angle(arena.clock)
	var along := arena.global_basis * Vector3(cos(at), 0, -sin(at))
	for robot in hurt(_reach, global_transform, DAMAGE, 1.0):
		var away := robot.global_position - global_position
		away.y = 0.0
		robot.apply_central_impulse((away.normalized() * 6.0 + along * 3.0 + Vector3.UP * 3.0) * robot.mass)


func danger(pos: Vector3, clock: float) -> float:
	if pos.y > radius * 2.0 + 1.0:
		return 0.0
	var at := angle(clock)
	if stage_at(clock) == Stage.IDLE:
		# It lies in the way like a rock.
		return 0.7 * (1.0 - smoothstep(radius + 0.5, radius + 2.0, Vector2(pos.x - sin(at) * track, pos.z - cos(at) * track).length()))
	var gap := absf(Vector2(pos.x, pos.z).length() - track) - radius
	var near := 1.0 - smoothstep(0.6, 2.4, gap)
	var ahead := wrapf(atan2(pos.x, pos.z) - at, -PI, PI) * track
	return near * (1.0 if ahead > -radius - 1.5 and ahead < LOOK else 0.1)
