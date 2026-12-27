class_name WeaponMount
extends RefCounted
## One weapon part: its timers, turret angles, geometry and moving visual nodes.
## Holds no game rules; WeaponSystem decides when it fires.

const PITCH_MIN := deg_to_rad(-10.0)
const PITCH_MAX := deg_to_rad(90.0)
## Degrees per second. A `turn` entry in the part's stats overrides these.
const TURN_RATES := {&"cannon": 130.0, &"rocket_pod": 180.0, &"laser": 300.0, &"machine_gun": 270.0}
const DEFAULT_TURN_RATE := 240.0
const SAW_SPEED := 32.0
const DRUM_SPEED := 45.0


## Angles of a gun. The simulation and the visuals each have one, so that visuals can run
## at the display rate and on clients.
class Turret:
	extends RefCounted
	var yaw := 0.0
	var pitch := 0.0

	func basis() -> Basis:
		return Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)

	func forward() -> Vector3:
		return -basis().z

	## Turns toward a direction in part space. Returns the closest direction the mount can reach.
	func track(direction: Vector3, step: float) -> Vector3:
		var flat := Vector2(direction.x, direction.z).length()
		var want_yaw := atan2(-direction.x, -direction.z) if flat > 0.001 else yaw
		var want_pitch := clampf(atan2(direction.y, flat), PITCH_MIN, PITCH_MAX)
		# Yaw moves the barrel less the steeper it points, so near the pole it may turn faster.
		yaw = wrapf(rotate_toward(yaw, want_yaw, step / maxf(cos(pitch), 0.12)), -PI, PI)
		pitch = move_toward(pitch, want_pitch, step)
		return -(Basis(Vector3.UP, want_yaw) * Basis(Vector3.RIGHT, want_pitch)).z


var part: Robot.PartState
var index: int
var stats: Dictionary
var kind: StringName
var trigger: StringName
var fx: StringName
var interval: float
var energy: float
var is_turret: bool
var turn_rate: float
## Part space to robot space.
var rest: Transform3D
var turret := Turret.new()

var cooldown := 0.0
## Fraction of the interval this gun waits after the trigger is pulled, so that
## identical fast guns alternate instead of firing on the same tick.
var phase := 0.0
## Seconds until a started swing lands, negative when idle.
var strike_in := -1.0
## Drum speed, 0..1, and whether it is being driven.
var spin := 0.0
var spinning := false
## Saw contact not yet dealt as damage.
var pending := 0.0
var pending_time := 0.0
var pending_target: Robot
var pending_part := -1
var pending_pos := Vector3.ZERO
## Ram: robot id -> seconds until it can be struck again.
var recent: Dictionary[int, float] = {}

var _yaw_origin := Vector3.ZERO
var _pitch_origin := Vector3(0, 0.05, 0)
var _muzzle_offset := Vector3(0, 0, -0.5)
var _yaw_node: Node3D
var _pitch_node: Node3D
var _spin_node: Node3D
var _arm_node: Node3D
var _pitch_rest := Vector3.ZERO
var _spin_rest := Basis.IDENTITY
var _visual_turret := Turret.new()
var _kick := 0.0
var _spin_angle := 0.0
var _swing_time := -1.0


func _init(state: Robot.PartState) -> void:
	part = state
	index = state.index
	stats = state.def.stats
	kind = state.def.kind()
	trigger = stats.get("trigger", &"passive")
	fx = stats.get("fx", &"")
	interval = stats.get("interval", 0.0)
	energy = stats.get("energy", 0.0)
	is_turret = kind == &"hitscan" or kind == &"projectile" or kind == &"cone"
	turn_rate = deg_to_rad(stats.get("turn", TURN_RATES.get(state.def.id, DEFAULT_TURN_RATE)))
	rest = state.placement.transform()
	_read_visual(state.visual)


func _read_visual(visual: Node3D) -> void:
	if not is_instance_valid(visual):
		return
	_yaw_node = _moving_node(visual, "Yaw")
	_pitch_node = _moving_node(visual, "Pitch")
	_spin_node = _moving_node(visual, "Spin")
	_arm_node = _moving_node(visual, "Arm")
	if _spin_node:
		_spin_rest = _spin_node.basis
	if _yaw_node:
		_yaw_origin = _origin_in(_yaw_node, visual)
	if _pitch_node:
		_pitch_rest = _pitch_node.position
		_pitch_origin = _origin_in(_pitch_node, _yaw_node if _yaw_node else visual)
		var muzzle := visual.find_child("Muzzle", true, false) as Node3D
		if muzzle and _pitch_node.is_ancestor_of(muzzle):
			_muzzle_offset = _origin_in(muzzle, _pitch_node)


func _moving_node(visual: Node3D, node_name: String) -> Node3D:
	var node := visual.find_child(node_name, true, false) as Node3D
	if node:
		# Posed every rendered frame, so the engine must not interpolate it between physics ticks.
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return node


static func _origin_in(node: Node3D, ancestor: Node3D) -> Vector3:
	var pos := node.position
	var parent := node.get_parent() as Node3D
	while parent and parent != ancestor:
		pos = parent.transform * pos
		parent = parent.get_parent() as Node3D
	return pos


## Part-space point the barrel swings around. Always inside the weapon's own cell, so rays
## from here cannot start on the far side of something the barrel is poking through.
func pivot(at := turret) -> Vector3:
	return _yaw_origin + Basis(Vector3.UP, at.yaw) * _pitch_origin


func muzzle(at := turret) -> Vector3:
	return pivot(at) + at.basis() * _muzzle_offset


## The angles the barrel is drawn with. The only ones that exist on clients.
func drawn_turret() -> Turret:
	return _visual_turret


func energy_ready(available: float) -> float:
	return 1.0 if energy <= 0.0 else clampf(available / energy, 0.0, 1.0)


func readiness(available_energy: float) -> float:
	if kind == &"drum":
		return spin
	var loaded := 1.0
	# A bar that refills several times a second only flickers.
	if interval > 0.3:
		loaded = clampf(1.0 - cooldown / interval, 0.0, 1.0)
	return minf(loaded, energy_ready(available_energy))


## Barrel recoil. Called on every machine when the weapon fires.
func show_shot() -> void:
	_kick = 0.12 if interval > 0.3 else 0.05


func show_swing() -> void:
	_swing_time = 0.0


## `aim` is the wanted direction in part space.
func animate(aim: Vector3, delta: float) -> void:
	if is_turret:
		_visual_turret.track(aim, turn_rate * delta)
		if is_instance_valid(_yaw_node):
			_yaw_node.basis = Basis(Vector3.UP, _visual_turret.yaw)
		if is_instance_valid(_pitch_node):
			_kick = move_toward(_kick, 0.0, delta * 0.9)
			var tilt := Basis(Vector3.RIGHT, _visual_turret.pitch)
			_pitch_node.transform = Transform3D(tilt, _pitch_rest + tilt.z * _kick)
	if is_instance_valid(_spin_node):
		var axis := Vector3.RIGHT if kind == &"drum" and not stats.get("flat", false) else Vector3.UP
		_spin_angle = fposmod(_spin_angle + delta * (DRUM_SPEED * spin if kind == &"drum" else SAW_SPEED), TAU)
		_spin_node.basis = _spin_rest * Basis(axis, _spin_angle)
	if _swing_time >= 0.0:
		_swing_time += delta
		var pose := _swing_pose()
		if is_instance_valid(_arm_node):
			var angle: float = _arm_node.get_meta("swing", 1.7 if kind == &"hammer" else 0.9)
			_arm_node.rotation.x = angle * pose
		if _swing_time > 1.0:
			_swing_time = -1.0


## 0 at rest, 1 at the end of the strike: a fast hit, a short hold and a slow return.
func _swing_pose() -> float:
	var hit_time := WeaponSystem.strike_delay(kind)
	if _swing_time < hit_time:
		return pow(_swing_time / hit_time, 2.0)
	return 1.0 - smoothstep(hit_time + 0.15, 0.95, _swing_time)
