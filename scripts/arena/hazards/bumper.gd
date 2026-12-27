class_name Bumper
extends ArenaHazard
## Pinball bumper: whoever touches it is thrown back. Always on. The post itself belongs to the arena's ground.

const KICK := 10.0
const DAMAGE := 4.0
const GLOW_TIME := 0.45

var radius := 1.6
var lamp: ShaderMaterial
var _reach := CylinderShape3D.new()
var _glow := 0.0


static func create(at: Vector3, post_radius: float) -> Bumper:
	var bumper := Bumper.new()
	bumper.name = "Bumper"
	bumper.position = at
	bumper.radius = post_radius
	bumper.collision_layer = 0
	bumper._reach.radius = post_radius + 0.35
	bumper._reach.height = 1.6
	return bumper


func _ready() -> void:
	# Clients see the event too, so the lamp flashes on every machine.
	GameEvents.arena_event.connect(_on_arena_event)


func _on_arena_event(event: StringName, pos: Vector3) -> void:
	if event == &"bumper_bounce" and pos.distance_squared_to(global_position) < 4.0:
		_glow = GLOW_TIME


func _process(delta: float) -> void:
	_glow = maxf(_glow - delta, 0.0)
	if lamp:
		lamp.set_shader_parameter(&"level", 0.35 + 1.4 * _glow / GLOW_TIME)


func stage_at(_clock: float) -> Stage:
	return Stage.ACTIVE


func strike() -> void:
	for robot in hurt(_reach, global_transform.translated(Vector3.UP * 0.8), DAMAGE, 0.4):
		var away := robot.global_position - global_position
		away.y = 0.0
		away = away.normalized()
		# Always leaves at the same speed, however hard it came in.
		var missing := KICK - robot.linear_velocity.dot(away)
		robot.apply_central_impulse((away * clampf(missing, 0.0, KICK * 2.0) + Vector3.UP * 2.0) * robot.mass)
		GameEvents.arena_event.emit(&"bumper_bounce", global_position)


func danger(pos: Vector3, _clock: float) -> float:
	if pos.y > position.y + 3.0:
		return 0.0
	return 0.6 * (1.0 - smoothstep(radius + 0.5, radius + 2.0, Vector2(pos.x - position.x, pos.z - position.z).length()))
