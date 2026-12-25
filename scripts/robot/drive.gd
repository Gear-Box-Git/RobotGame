class_name RobotDrive
extends RefCounted
## Suspension, traction, steering, thrusters, gyro and self-righting of one Robot,
## plus the matching wheel and nozzle animation. Forces are only applied by simulate();
## clients call it only for the robot they predict. visual_tick() and puppet_tick() are safe on every machine.
##
## Yaw is steered by one torque limited by what the grounded wheels can push, instead of by
## opposing wheel forces. Real skid steering needs a wide, short wheelbase to work, and
## players will build long robots.

const GRAVITY := 9.8
## Side grip above physical values so that fast robots corner inside the arena.
const SIDE_GRIP := 2.0
const TRACTION := 1.3
## How far up towards the centre of mass tyre forces act. 1 would remove all body roll.
const ANTI_ROLL := 0.85
const ANTI_PITCH := 0.7
const HOVER_BAND := 0.35
const THRUST_SPEED := 22.0
const RIGHTING_TIME := 1.6
const RIGHTING_COOLDOWN := 4.0
## Seconds a robot has to try in vain, resting on its belly or an edge, before it hops free.
const HUNG_TIME := 0.6



class Foot:
	extends RefCounted
	## Hub in robot space.
	var hub: Vector3
	## Static load in newtons this foot is tuned to hold at its resting length.
	var rest_load := 100.0
	var sag := 0.08
	var max_load := 1000.0
	var ground_distance := INF


class Unit:
	extends RefCounted
	var part: Robot.PartState
	var hover := false
	var axle: Vector3
	var radius: float
	var force: float
	var speed: float
	var grip: float
	var feet: Array[Foot] = []
	var spinners: Array[Node3D] = []
	var spinner_rest: Array[Vector3] = []
	var spin_speed := 0.0
	var offset := 0.0


class Nozzle:
	extends RefCounted
	var part: Robot.PartState


var robot: Robot
var units: Array[Unit] = []
var nozzles: Array[Nozzle] = []
var grounded_feet := 0
var boosting := false
var righting := 0.0
var righting_cooldown := 0.0
var gyro_torque := 0.0
## 1 while within the load rating of the wheels, less when overloaded.
var load_factor := 1.0

var _query := PhysicsRayQueryParameters3D.new()
var _turn_rate := 0.0
var _steered := 0.0
var _foot_count := 0
var _boost_locked := false
var _hung_for := 0.0


func _init(owner: Robot) -> void:
	robot = owner
	_query.collision_mask = Layers.WORLD | Layers.ROBOTS
	for part in robot.parts:
		match part.def.kind():
			&"wheel", &"track", &"hover":
				units.append(_make_unit(part))
			&"thruster":
				var nozzle := Nozzle.new()
				nozzle.part = part
				nozzles.append(nozzle)


func _make_unit(part: Robot.PartState) -> Unit:
	var unit := Unit.new()
	var stats := part.def.stats
	var pose := part.placement.transform()
	unit.part = part
	unit.axle = pose.basis.y
	unit.force = stats.force
	unit.speed = stats.speed
	unit.grip = stats.get("grip", 0.4)
	unit.hover = part.def.kind() == &"hover"
	unit.radius = stats.height if unit.hover else stats.radius
	var offsets: Array[float] = [0.0]
	if part.def.kind() == &"track":
		var half := part.def.local_aabb().size.z * 0.5 - unit.radius
		offsets = [-half, -half / 3.0, half / 3.0, half]
	for along in offsets:
		var foot := Foot.new()
		foot.hub = pose * Vector3(0, 0, along)
		foot.sag = HOVER_BAND if unit.hover else clampf(0.01 + 0.2 * unit.radius, 0.06, 0.16)
		foot.max_load = float(stats.load) * GRAVITY / offsets.size()
		unit.feet.append(foot)
	if not unit.hover:
		for node in part.visual.find_children("Spin*", "Node3D", true, false):
			unit.spinners.append(node as Node3D)
			unit.spinner_rest.append((node as Node3D).position)
	return unit


## Call after the set of living parts or the mass changed.
func rebuild() -> void:
	units = units.filter(func(u: Unit) -> bool: return u.part.alive)
	nozzles = nozzles.filter(func(n: Nozzle) -> bool: return n.part.alive)
	gyro_torque = 0.0
	for part in robot.parts:
		if part.alive and part.def.kind() == &"gyro":
			gyro_torque += float(part.def.stats.torque)
	_distribute_load()


## Tunes each spring so that the robot stands level whatever its centre of mass, by finding
## foot loads of the form capacity * (a + b x + c z) that balance the weight.
func _distribute_load() -> void:
	var feet: Array[Foot] = []
	var lowest := INF
	var fastest := 0.0
	for unit in units:
		fastest = maxf(fastest, unit.speed)
		for foot in unit.feet:
			lowest = minf(lowest, foot.hub.y - unit.radius)
	var capacity := 0.0
	_foot_count = 0
	for unit in units:
		if not _can_carry(unit):
			continue
		_foot_count += unit.feet.size()
		for foot in unit.feet:
			foot.rest_load = foot.max_load * 0.5
			if foot.hub.y - unit.radius < lowest + 0.12:
				feet.append(foot)
				capacity += foot.max_load
	_turn_rate = clampf(fastest * 0.2, 1.8, 3.4)
	load_factor = 1.0
	if feet.is_empty():
		return
	var weight := robot.mass * GRAVITY
	var center := robot.center_of_mass
	load_factor = clampf(capacity / weight, 0.35, 1.0)
	var m := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	for foot in feet:
		var w := foot.max_load / capacity
		var v := Vector3(1.0, foot.hub.x - center.x, foot.hub.z - center.z)
		m.x += v * v.x * w
		m.y += v * v.y * w
		m.z += v * v.z * w
	# Keeps the system solvable when all feet are in one line or one point.
	m.y.y += 0.002
	m.z.z += 0.002
	var solution := m.inverse() * Vector3(weight, 0, 0)
	for foot in feet:
		var share := foot.max_load / capacity
		var wanted := share * solution.dot(Vector3(1.0, foot.hub.x - center.x, foot.hub.z - center.z))
		foot.rest_load = clampf(wanted, 0.15 * weight * share, foot.max_load)


static func _can_carry(unit: Unit) -> bool:
	return unit.axle.y < -0.5 if unit.hover else absf(unit.axle.y) < 0.5


## Robot-space direction in which the unit looks for ground. Zero when it cannot reach any.
## Wheels also work upside down or with the robot on its side.
func _down_axis(unit: Unit, world_down: Vector3) -> Vector3:
	if unit.hover:
		return unit.axle if unit.axle.dot(world_down) > 0.5 else Vector3.ZERO
	var best := Vector3.ZERO
	var best_score := 0.35
	for normal in RobotBlueprint.NORMALS:
		var axis := Vector3(normal)
		if absf(axis.dot(unit.axle)) > 0.5:
			continue
		# The preference for the robot's own up and down keeps wheels planted on steep ramps.
		var score := axis.dot(world_down) + (0.5 if normal.y != 0 else 0.0)
		if axis.dot(world_down) > 0.35 and score > best_score:
			best_score = score
			best = axis
	return best


func simulate(delta: float) -> void:
	var driving := robot.controls_enabled
	var throttle := clampf(robot.input.throttle, -1.0, 1.0) if driving else 0.0
	var steer := clampf(robot.input.steer, -1.0, 1.0) if driving else 0.0
	righting_cooldown = maxf(righting_cooldown - delta, 0.0)
	if driving and robot.input.self_right:
		_try_self_right()
	if righting > 0.0:
		_simulate_righting(delta)
	else:
		_simulate_gyro(delta)
	_simulate_ground(delta, throttle, steer)
	_free_when_hung(delta, throttle, steer)
	_simulate_thrusters(delta, driving and robot.input.boost)


func _simulate_ground(delta: float, throttle: float, steer: float) -> void:
	var xform := robot.global_transform
	var basis := xform.basis.orthonormalized()
	var world_down := basis.inverse() * Vector3.DOWN
	var com := xform * robot.center_of_mass
	var velocity := robot.linear_velocity
	var spin := robot.angular_velocity
	var space := robot.get_world_3d().direct_space_state
	var forward := -basis.z
	var travel := forward * signf(throttle) if absf(throttle) > 0.1 else velocity
	_query.exclude = [robot.get_rid()]

	var grounded: Array[Unit] = []
	var normals: Array[Vector3] = []
	var points: Array[Vector3] = []
	var rest_loads := PackedFloat32Array()
	var load_sum := 0.0
	var rest_sum := 0.0
	var hovering := false
	var ground_speeds: Array[Vector3] = []
	for unit in units:
		var axis := _down_axis(unit, world_down)
		var ray := basis * axis
		# A second ray towards the direction of travel lets wheels roll up over edges.
		var lead := ray
		if not unit.hover and axis != Vector3.ZERO:
			var axle := basis * unit.axle
			var ahead := travel - axle * travel.dot(axle) - ray * travel.dot(ray)
			if ahead.length_squared() > 0.25:
				lead = (ray + ahead.normalized() * 0.85).normalized()
		for i in unit.feet.size():
			var foot := unit.feet[i]
			foot.ground_distance = INF
			if axis == Vector3.ZERO:
				continue
			var hub := xform * foot.hub
			var reach := unit.radius + foot.sag
			var hit := _cast(space, hub, ray, reach)
			var ray_used := ray
			if lead != ray:
				var other := _cast(space, hub, lead, reach)
				if not other.is_empty() and (hit.is_empty() or
						hub.distance_squared_to(other.position) < hub.distance_squared_to(hit.position)):
					hit = other
					ray_used = lead
			if hit.is_empty():
				continue
			var point: Vector3 = hit.position
			var distance := hub.distance_to(point)
			foot.ground_distance = distance
			var normal: Vector3 = hit.normal
			if normal.dot(-ray_used) < 0.7:
				normal = -ray_used
			var ground := _ground_velocity(hit.collider, point)
			# A cushion pushes on its pad. Pushing at the ground below would tip the robot over.
			var contact := hub if unit.hover else point
			var closing := -(velocity + spin.cross(contact - com) - ground).dot(normal)
			var stiffness := foot.rest_load / foot.sag
			var damping := 2.0 * (0.8 if unit.hover else 0.7) * foot.rest_load / sqrt(GRAVITY * foot.sag)
			var load_n := clampf(stiffness * (reach - distance) + damping * closing, 0.0, foot.max_load * 3.0)
			robot.apply_force(normal * load_n, contact - xform.origin)
			var other_robot := hit.collider as Robot
			if other_robot != null and other_robot.simulate and other_robot.alive:
				other_robot.apply_force(-normal * minf(load_n, foot.max_load * 1.5), point - other_robot.global_position)
			grounded.append(unit)
			normals.append(normal)
			points.append(point)
			rest_loads.append(foot.rest_load)
			rest_sum += foot.rest_load
			load_sum += minf(load_n, foot.rest_load * 2.0)
			hovering = hovering or unit.hover
			ground_speeds.append(ground)

	grounded_feet = grounded.size()
	if grounded_feet == 0 or (righting > 0.0 and basis.y.y < 0.7):
		return

	var up := Vector3.ZERO
	var ground_velocity := Vector3.ZERO
	for i in grounded_feet:
		up += normals[i]
		ground_velocity += ground_speeds[i] / grounded_feet
	up = up.normalized() if up.length_squared() > 0.01 else Vector3.UP
	var heading := forward - up * forward.dot(up)
	if heading.length_squared() < 0.04:
		return
	heading = heading.normalized()
	var right := heading.cross(up)
	var slip := velocity - ground_velocity
	var v_long := slip.dot(heading)
	var v_side := slip.dot(right)
	var mass_share := robot.mass / grounded_feet
	var slope_long := -GRAVITY * heading.y
	var slope_side := -GRAVITY * right.y
	var side_total := 0.0
	var side_point := Vector3.ZERO
	var turn_limit := 0.0
	var side_limit := 0.0
	for i in grounded_feet:
		var unit := grounded[i]
		var height := (com - points[i]).dot(up)
		# Shared like at rest. Following every bounce would make weight shift steer the robot.
		var traction := unit.grip * TRACTION * rest_loads[i] * load_sum / rest_sum
		var push := unit.force / unit.feet.size()
		var aligned := 1.0
		if not unit.hover:
			var roll := (basis * unit.axle).cross(up)
			aligned = absf(roll.normalized().dot(heading)) if roll.length_squared() > 0.01 else 0.0
			if aligned < 0.5:
				# A wheel mounted across the robot rolls along as a caster.
				continue
			push = minf(push, traction)
		push *= aligned
		var top := unit.speed * load_factor
		var target := throttle * top
		var gap := target - v_long
		var drive := 0.0
		if absf(throttle) < 0.05 or target * v_long < 0.0 and absf(v_long) > 0.5 and absf(throttle) < 0.3:
			var hold := (-v_long * 0.35 / delta - slope_long) * mass_share
			drive = clampf(hold, -push * 0.7, push * 0.7)
			if unit.hover:
				drive = clampf(-v_long * 1.6 * mass_share, -push * 0.6, push * 0.6)
		else:
			drive = push * clampf(gap / (0.3 * top), -1.0, 1.0)
			if signf(gap) != signf(target):
				drive *= 0.25
		robot.apply_force(heading * drive, points[i] + up * height * (1.0 if unit.hover else ANTI_PITCH) - xform.origin)

		var grip_limit := push * 1.1 if unit.hover else traction * SIDE_GRIP * aligned
		var gain := 3.0 if unit.hover else 0.4 / delta
		side_total += clampf((-v_side * gain - (0.0 if unit.hover else slope_side)) * mass_share, -grip_limit, grip_limit)
		side_limit += grip_limit
		side_point += points[i] / grounded_feet
		var arm := points[i] - com
		turn_limit += push * maxf((arm - up * arm.dot(up)).length(), 0.35)
	# Balancing on a few wheels: lean back towards the ground so ordinary driving never flips it.
	var lean := basis.y.cross(up)
	if basis.y.dot(up) > 0.3 and grounded_feet <= _foot_count / 2 and lean.length() > 0.08:
		var tip := spin - up * spin.dot(up)
		robot.apply_torque((lean.normalized() * 0.6 * GRAVITY - tip * 0.6) * robot.mass)
	if side_limit <= 0.0:
		return
	# Acting through the centre of mass keeps lateral grip from yawing uneven robots.
	robot.apply_force(right * side_total, com - up * (com - side_point).dot(up) * (1.0 - (1.0 if hovering else ANTI_ROLL)) - xform.origin)

	var rate := _turn_rate * lerpf(0.6, 1.0, load_factor)
	# Turning faster than the grip can bend the path only spins the robot out.
	var grip_rate := 1.15 * side_limit / robot.mass / maxf(Vector2(v_long, v_side).length(), 0.1)
	_steered = move_toward(_steered, -steer * minf(rate, maxf(grip_rate, 1.7 if hovering else 0.8)), 14.0 * delta)
	var local_up := basis.inverse() * up
	var inertia := (local_up * local_up).dot(robot.inertia)
	var torque := inertia * clampf((_steered - spin.dot(up)) * 20.0, -30.0, 30.0)
	robot.apply_torque(up * clampf(torque, -turn_limit, turn_limit))


func _cast(space: PhysicsDirectSpaceState3D, from: Vector3, direction: Vector3, reach: float) -> Dictionary:
	_query.from = from
	_query.to = from + direction * reach
	return space.intersect_ray(_query)


static func _ground_velocity(collider: Object, point: Vector3) -> Vector3:
	var rigid := collider as RigidBody3D
	if rigid != null:
		return rigid.linear_velocity + rigid.angular_velocity.cross(point - rigid.to_global(rigid.center_of_mass))
	var body := collider as StaticBody3D
	if body != null:
		return body.constant_linear_velocity + body.constant_angular_velocity.cross(point - body.global_position)
	return Vector3.ZERO


func _simulate_thrusters(delta: float, wanted: bool) -> void:
	boosting = false
	if not wanted:
		_boost_locked = false
	if not wanted or nozzles.is_empty() or _boost_locked:
		return
	var basis := robot.global_transform.basis.orthonormalized()
	var com := robot.global_transform * robot.center_of_mass
	for nozzle in nozzles:
		if not robot.use_energy(float(nozzle.part.def.stats.energy) * delta):
			# Without this an empty robot would flicker on and off every tick.
			_boost_locked = true
			break
		boosting = true
		var pose := nozzle.part.placement.transform()
		var direction := basis * -pose.basis.y
		var fade := clampf(1.0 - (robot.linear_velocity.dot(direction) - THRUST_SPEED) / 8.0, 0.0, 1.0)
		var arm := robot.global_transform * pose.origin - com
		robot.apply_force(direction * float(nozzle.part.def.stats.force) * fade,
			com + arm * 0.35 - robot.global_position)


## As if the energy had run out: no boost until the player lets go.
func stop_boost() -> void:
	_boost_locked = true


func _simulate_gyro(delta: float) -> void:
	if gyro_torque <= 0.0:
		return
	var up := robot.global_transform.basis.y.normalized()
	if up.y < 0.25:
		return
	var spin := robot.angular_velocity
	var tumble := spin - Vector3.UP * spin.dot(Vector3.UP)
	# Below about 20 degrees it only damps, so that robots still follow slopes.
	var lean := up.cross(Vector3.UP) * (30.0 if up.y < 0.94 else 0.0)
	var wanted := (lean - tumble * minf(8.0, 0.5 / delta)) * robot.inertia.length() * 0.58
	robot.apply_torque(wanted.limit_length(gyro_torque))


func _try_self_right() -> void:
	if righting > 0.0 or righting_cooldown > 0.0:
		return
	var up := robot.global_transform.basis.y.normalized()
	var stuck := _barely_grounded() and robot.linear_velocity.length() < 0.5
	if up.y > 0.6 and not stuck:
		return
	righting = RIGHTING_TIME
	righting_cooldown = RIGHTING_COOLDOWN * (0.55 if gyro_torque > 0.0 else 1.0)
	var hop := clampf(3.4 + robot.reach * 0.9, 4.0, 6.5) if up.y <= 0.6 else 3.0
	var lift := maxf(hop - maxf(robot.linear_velocity.y, 0.0), 0.0)
	robot.apply_central_impulse(Vector3.UP * lift * robot.mass)
	if robot.simulate:
		GameEvents.weapon_action.emit(robot.robot_id, robot.blueprint.core_index(), &"self_right")


func _barely_grounded() -> bool:
	return grounded_feet * 2 <= _foot_count


## Rocks, ledges and other robots can lift the wheels off the ground, and then no input does
## anything. A short hop the way the player steers gets the robot moving again.
func _free_when_hung(delta: float, throttle: float, steer: float) -> void:
	var up := robot.global_transform.basis.y.normalized()
	if maxf(absf(throttle), absf(steer)) < 0.3 or _foot_count == 0 or not _barely_grounded() or righting > 0.0 \
			or up.y < 0.3 or robot.linear_velocity.length() > 0.4 or robot.angular_velocity.length() > 0.4:
		_hung_for = 0.0
		return
	_hung_for += delta
	if _hung_for < HUNG_TIME:
		return
	_hung_for = 0.0
	var ahead := -robot.global_transform.basis.z * throttle
	ahead.y = 0.0
	robot.apply_central_impulse((Vector3.UP * 2.6 + ahead * 1.8) * robot.mass)
	robot.apply_torque_impulse(Vector3.UP * -steer * 1.5 * robot.inertia.y)


func _simulate_righting(delta: float) -> void:
	righting = maxf(righting - delta, 0.0)
	var basis := robot.global_transform.basis.orthonormalized()
	var angle := basis.y.angle_to(Vector3.UP)
	var axis := basis.y.cross(Vector3.UP)
	axis = axis.normalized() if axis.length_squared() > 0.002 else basis.z
	if angle < 0.2:
		righting = 0.0
	var wanted := axis * clampf(angle * 6.0, 0.0, 9.0 if gyro_torque > 0.0 else 6.5)
	var change := basis.inverse() * (wanted - robot.angular_velocity)
	robot.apply_torque(basis * (change * robot.inertia) * 0.3 / delta)


## Clients: measures the ground under each wheel so the suspension moves.
func puppet_tick() -> void:
	if units.is_empty():
		return
	var xform := robot.global_transform
	var basis := xform.basis.orthonormalized()
	var world_down := basis.inverse() * Vector3.DOWN
	var space := robot.get_world_3d().direct_space_state
	_query.exclude = [robot.get_rid()]
	grounded_feet = 0
	for unit in units:
		if unit.hover:
			continue
		var axis := _down_axis(unit, world_down)
		for foot in unit.feet:
			foot.ground_distance = INF
			if axis == Vector3.ZERO:
				continue
			var hub := xform * foot.hub
			var hit := _cast(space, hub, basis * axis, unit.radius + foot.sag)
			if not hit.is_empty():
				foot.ground_distance = hub.distance_to(hit.position)
				grounded_feet += 1


func visual_tick(delta: float, velocity: Vector3, spin: Vector3) -> void:
	for nozzle in nozzles:
		Fx.set_thruster(nozzle.part.visual, boosting)
	if units.is_empty():
		return
	var to_local := robot.global_transform.basis.orthonormalized().inverse()
	var world_down := to_local * Vector3.DOWN
	velocity = to_local * velocity
	spin = to_local * spin
	var throttle := robot.input.throttle if robot.controls_enabled or not robot.simulate else 0.0
	for unit in units:
		if unit.hover:
			continue
		var axis := _down_axis(unit, world_down)
		var distance := 0.0
		var touching := 0
		for foot in unit.feet:
			if foot.ground_distance < INF:
				distance += foot.ground_distance
				touching += 1
		var center := unit.part.placement.transform().origin
		var drop := unit.feet[0].sag
		var rate := 0.0
		if touching > 0:
			drop = clampf(distance / touching - unit.radius, -0.28 * unit.radius, drop)
			var speed := velocity + spin.cross(center - robot.center_of_mass)
			rate = (-axis).cross(speed).dot(unit.axle) / unit.radius
			unit.spin_speed = rate
		else:
			rate = (-axis).cross(Vector3.FORWARD * throttle * unit.speed).dot(unit.axle) / unit.radius
			unit.spin_speed = lerpf(unit.spin_speed, rate, 1.0 - exp(-4.0 * delta))
		unit.offset = lerpf(unit.offset, drop, 1.0 - exp(-25.0 * delta))
		var shift := axis * unit.offset
		if unit.spinners.is_empty():
			unit.part.visual.position = center + shift
			continue
		var part_shift := unit.part.placement.transform().basis.inverse() * shift
		for i in unit.spinners.size():
			var node := unit.spinners[i]
			if not is_instance_valid(node):
				continue
			node.rotate_object_local(Vector3.UP, unit.spin_speed * delta)
			if unit.feet.size() == 1:
				node.position = unit.spinner_rest[i] + part_shift
