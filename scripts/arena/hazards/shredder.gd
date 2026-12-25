class_name Shredder
extends ArenaHazard
## Two toothed drums in the floor that never stop. They bite and toss robots out sideways.

const DRUM := 1.15
const SHOW := 0.3
const BITE := 16.0

var size := Vector2(6, 5)
var _drums: Array[Node3D] = []
var _reach := BoxShape3D.new()


## `area` is the opening in the floor; the drums lie along local X.
static func create(at: Transform3D, area: Vector2, steel: Material) -> Shredder:
	var out := Shredder.new()
	out.name = "Shredder"
	out.transform = at
	out.collision_layer = 0
	out.size = area
	out._reach.size = Vector3(area.x - 0.2, 0.9, area.y - 0.2)
	for side: float in [-1.0, 1.0]:
		var drum := ArenaKit.model(func(kit: ArenaKit) -> void: _build_drum(kit, steel, area.x - 0.3))
		drum.position = Vector3(0, SHOW - DRUM, side * area.y * 0.25)
		out._drums.append(drum)
		out.add_child(drum)
	return out


static func _build_drum(kit: ArenaKit, steel: Material, length: float) -> void:
	var lying := Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO)
	kit.cylinder(steel, lying, DRUM - 0.32, DRUM - 0.32, length, Color(0.20, 0.20, 0.22), 18)
	var discs := int(length / 0.55)
	for i in discs:
		var x := (i + 0.5) * length / discs - length * 0.5
		for tooth in 6:
			var turn := Basis(Vector3.RIGHT, (tooth + (i % 3) / 3.0) * TAU / 6)
			kit.box(steel, Transform3D(turn, Vector3(x, 0, 0) + turn * Vector3(0, DRUM - 0.24, 0)), Vector3(0.3, 0.46, 0.34), Color(0.70, 0.66, 0.62))


func stage_at(_clock: float) -> Stage:
	return Stage.ACTIVE


func apply_clock(clock: float) -> void:
	# Both turn inwards.
	_drums[0].rotation.x = fmod(clock * 5.0, TAU)
	_drums[1].rotation.x = -fmod(clock * 5.0, TAU)


func strike() -> void:
	var here := global_transform
	for robot in hurt(_reach, here.translated_local(Vector3.UP * 0.45), BITE, 0.35):
		var side := (here.affine_inverse() * robot.global_position).x
		var out := here.basis.x * (1.0 if side >= 0.0 else -1.0)
		robot.apply_central_impulse((out * 2.4 + Vector3.UP * 2.0) * robot.mass)
		GameEvents.arena_event.emit(&"shredder_grind", robot.core_position())


func danger(pos: Vector3, _clock: float) -> float:
	var local := transform.affine_inverse() * pos
	if absf(local.y) > 3.0:
		return 0.0
	var gap := Vector2(maxf(absf(local.x) - size.x * 0.5, 0.0), maxf(absf(local.z) - size.y * 0.5, 0.0)).length()
	return 1.0 - smoothstep(0.2, 1.8, gap)
