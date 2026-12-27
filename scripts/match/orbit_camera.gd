class_name OrbitCamera
extends Camera3D
## Third-person camera that circles a pivot above its target. PlayerControl steers it.

const RADIANS_PER_PIXEL := 0.0025
const PITCH_MIN := -1.35
const PITCH_MAX := 0.6
const START_PITCH := -0.17
const ZOOM_MIN := 3.5
const ZOOM_MAX := 16.0
const PROBE_RADIUS := 0.25
const BASE_FOV := 70.0
## Looking through a scope, about three times closer, and the seconds it takes to get there.
const SCOPE_FOV := 24.0
const SCOPE_TIME := 0.12
const AIM_RANGE := 300.0
const SHAKE_DECAY := 1.6
## With a wall right behind the robot the camera looks over it from above instead of
## being pushed into it. Extra height, on top of the robot's own size.
const LIFT := 0.35
const SQUEEZED_FOV := 14.0

var target: Robot
var yaw := 0.0
## Negative looks down.
var pitch := START_PITCH
var zoom := 7.0
## Radians per second of turning by itself, for overviews.
var drift := 0.0
## Zooms in without moving the camera, so that the crosshair stays on the same spot.
var scoped := false

var _pivot := Vector3(0, 2, 0)
var _pivot_speed := 0.0
var _smooth_zoom := 7.0
var _distance := 7.0
## How far a wall has pushed the camera in: 0 not at all, 1 onto the robot.
var _squeeze := 0.0
var _size := 1.0
var _scope := 0.0
var _noise_time := 0.0
var _noise := FastNoiseLite.new()
var _probe := SphereShape3D.new()
## Where the camera would be without shake; aiming uses this so that shake never spoils a shot.
var _steady := Transform3D.IDENTITY


func _init() -> void:
	top_level = true
	fov = BASE_FOV
	far = 600.0
	_noise.frequency = 1.0
	_probe.radius = PROBE_RADIUS
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## Jumps behind a robot, with a distance that suits its size.
func attach(robot: Robot, keep_view := false) -> void:
	target = robot
	if robot == null:
		return
	_size = _extent(robot)
	if not keep_view:
		_squeeze = 0.0
		var forward := -robot.global_basis.z
		yaw = atan2(-forward.x, -forward.z)
		pitch = START_PITCH
		zoom = 4.4 + _size * 1.1
		_smooth_zoom = zoom
		_distance = zoom
		_pivot = _pivot_goal()
	_pivot_speed = 0.0


func look(pixels: Vector2) -> void:
	var speed := RADIANS_PER_PIXEL * float(Settings.value("mouse_sensitivity")) / magnification()
	yaw = wrapf(yaw - pixels.x * speed, -PI, PI)
	var vertical := pixels.y if not Settings.value("invert_y") else -pixels.y
	pitch = clampf(pitch - vertical * speed, PITCH_MIN, PITCH_MAX)


func zoom_by(steps: float) -> void:
	zoom = clampf(zoom * pow(1.12, steps), ZOOM_MIN, ZOOM_MAX)


## How much larger things look than without a scope.
func magnification() -> float:
	return maxf(tan(deg_to_rad(BASE_FOV * 0.5)) / tan(deg_to_rad(fov * 0.5)), 1.0)


## Where a world position is on the screen, from the centre, in halves of the screen's height with
## y down. Without shake, like the crosshair. Positions behind the camera are far off to their side.
func from_crosshair(pos: Vector3) -> Vector2:
	var local := _steady.affine_inverse() * pos
	var flat := Vector2(local.x, -local.y)
	if local.z > -0.05:
		return flat.normalized() * 100.0
	return flat / (-local.z * tan(deg_to_rad(fov * 0.5)))


## What the crosshair rests on. Starts level with the robot, so nothing between it and
## the camera is hit, and never hits `ignore`.
func aim_point(ignore: Robot) -> Vector3:
	var forward := -_steady.basis.z
	var from := _steady.origin + forward * maxf((_pivot - _steady.origin).dot(forward), 0.0)
	var to := from + forward * AIM_RANGE
	var query := PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD | Layers.ROBOTS)
	if is_instance_valid(ignore):
		query.exclude = [ignore.get_rid()]
	var found := get_world_3d().direct_space_state.intersect_ray(query)
	return found.position if not found.is_empty() else to


func update(delta: float) -> void:
	yaw = wrapf(yaw + drift * delta, -PI, PI)
	var goal := _pivot_goal()
	var old_pivot := _pivot
	# Stiff sideways, softer vertically, so bumps in the floor do not rattle the view.
	var flat := 1.0 - exp(-24.0 * delta)
	_pivot.x = lerpf(_pivot.x, goal.x, flat)
	_pivot.z = lerpf(_pivot.z, goal.z, flat)
	_pivot.y = lerpf(_pivot.y, goal.y, 1.0 - exp(-10.0 * delta))
	_smooth_zoom = lerpf(_smooth_zoom, zoom, 1.0 - exp(-12.0 * delta))

	var turn := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	var room := _free_distance(_pivot, turn.z, _smooth_zoom)
	var wanted := smoothstep(0.35, 0.85, 1.0 - room / _smooth_zoom)
	_squeeze = lerpf(_squeeze, wanted, 1.0 - exp(-(9.0 if wanted > _squeeze else 4.0) * delta))
	var lift := (LIFT + _size * 0.35) * _squeeze
	if lift > 0.01:
		lift = _free_distance(_pivot, Vector3.UP, lift)
	var eye := _pivot + Vector3.UP * lift
	var free := maxf(_free_distance(eye, turn.z, _smooth_zoom), 0.4)
	# In at once when something blocks the view, back out gently.
	_distance = free if free < _distance else lerpf(_distance, free, 1.0 - exp(-5.0 * delta))
	_steady = Transform3D(turn, eye + turn.z * _distance)

	if delta > 0.0:
		var speed := minf(old_pivot.distance_to(_pivot) / delta, 40.0)
		_pivot_speed = lerpf(_pivot_speed, speed, 1.0 - exp(-3.0 * delta))
	_scope = move_toward(_scope, 1.0 if scoped else 0.0, delta / SCOPE_TIME)
	var wide := BASE_FOV + maxf(clampf(_pivot_speed - 8.0, 0.0, 16.0) * 0.6, SQUEEZED_FOV * _squeeze)
	fov = lerpf(wide, SCOPE_FOV, smoothstep(0.0, 1.0, _scope))
	global_transform = _steady * _shake(delta)


func _pivot_goal() -> Vector3:
	if not is_instance_valid(target) or not target.is_inside_tree():
		return _pivot
	var core := Vector3(target.blueprint.parts[target.blueprint.core_index()].cell) * RobotBlueprint.CELL
	# Raised so the robot sits below the crosshair.
	return target.get_global_transform_interpolated() * core + Vector3.UP * (0.9 + _smooth_zoom * 0.1)


## How far the camera can go from a point before it touches the world.
func _free_distance(from: Vector3, direction: Vector3, wanted: float) -> float:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _probe
	query.transform = Transform3D(Basis.IDENTITY, from)
	query.motion = direction * wanted
	query.collision_mask = Layers.WORLD
	var travel := get_world_3d().direct_space_state.cast_motion(query)
	return wanted * travel[0]


func _shake(delta: float) -> Transform3D:
	var strength := clampf(Fx.shake, 0.0, 1.0)
	Fx.shake = move_toward(Fx.shake, 0.0, SHAKE_DECAY * delta)
	if strength <= 0.0:
		return Transform3D.IDENTITY
	_noise_time += delta * 22.0
	# Squared, so that small hits barely show and big ones do.
	var amount := strength * strength / magnification()
	var angles := Vector3(_noise.get_noise_2d(_noise_time, 0.0), _noise.get_noise_2d(_noise_time, 50.0),
		_noise.get_noise_2d(_noise_time, 100.0)) * amount
	return Transform3D(Basis.from_euler(angles * Vector3(0.07, 0.07, 0.1)),
		Vector3(angles.y, angles.x, 0.0) * 0.35)


static func _extent(robot: Robot) -> float:
	var out := 0.5
	var core := robot.blueprint.parts[robot.blueprint.core_index()].cell
	for part in robot.blueprint.parts:
		out = maxf(out, Vector3(part.cell - core).length() * RobotBlueprint.CELL)
	return out
