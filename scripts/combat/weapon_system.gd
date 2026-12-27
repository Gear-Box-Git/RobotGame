class_name WeaponSystem
extends Node
## Fires a robot's weapons. Child of Robot, which calls both functions.
##
## weapon_action names emitted here, besides the documented "flip" and "swing":
## "spin_up" and "spin_down" when a drum starts and stops being driven, "drum_hit" when it lands.

## Saw and drum axles sit this far above their mount, as PartVisuals draws them.
const BLADE_HEIGHT := 0.3
## No single hit changes a robot's speed by more than this, in m/s.
const MAX_KICK := 8.0
const HIT_MASK := Layers.WORLD | Layers.ROBOTS
## Barrel to wanted direction, below which a gun may fire.
const ALIGNED := deg_to_rad(4.0)
const ALIGNED_CONE := deg_to_rad(10.0)
## A target this far outside the mount's reach is still fired at, along the barrel.
const LIMIT_SLACK := deg_to_rad(15.0)
const SELF_BLOCK_DISTANCE := 1.5
const RECOIL := 0.5
const ROCKET_RECOIL := 0.15
const MELEE_RECOIL := 0.3
## The flame deals the full damage to the nearest part and less to those behind it.
const FLAME_FALLOFF: Array[float] = [1.0, 0.7, 0.5, 0.35, 0.25]
## How far the teeth reach beyond the drawn disc, so that a robot bouncing off stays in contact.
const SAW_BITE := 0.22
const SAW_DAMAGE_STEP := 0.1
## A coil strikes the nearest part fully and those behind it less.
const ARC_FALLOFF: Array[float] = [1.0, 0.5, 0.35]
## Coils spark from this high above their mount.
const COIL_HEIGHT := 0.2
const DRUM_MIN_SPIN := 0.2
const DRUM_SPIN_AFTER_HIT := 0.4
const SMASH_PARTS := 5
const PIERCE_DEPTH := 6.0
const RAM_MIN_SPEED := 2.5
const RAM_MAX_SPEED := 25.0
const RAM_COOLDOWN := 0.5
## Something this much nearer than the aim point is in the way of the shot.
const COVER_MARGIN := 0.5
## Widest melee reach from the robot's own bounds, including the ram's look-ahead.
const MELEE_MARGIN := 2.6

## What pulling the trigger would do: hit the aim point, hit something else, or nothing at all.
enum Sight { ON_AIM, OFF_AIM, NO_SHOT }

## Weapon systems of every robot in the tree, on server and clients.
static var active: Array[WeaponSystem] = []

var robot: Robot
var rng := RandomNumberGenerator.new()

var _mounts: Array[WeaponMount] = []
## Robot-space bounds of each part, by part index.
var _boxes: Array[AABB] = []
var _bound := 0.0
var _has_melee := false
var _is_setup := false
var _was_held := {&"primary": false, &"secondary": false}
var _ray := PhysicsRayQueryParameters3D.new()
var _shape_query := PhysicsShapeQueryParameters3D.new()
var _shapes: Dictionary[StringName, Shape3D] = {}


func _enter_tree() -> void:
	active.append(self)


func _exit_tree() -> void:
	active.erase(self)


func _ready() -> void:
	rng.randomize()
	GameEvents.shot.connect(_on_shot)
	GameEvents.weapon_action.connect(_on_weapon_action)
	GameEvents.projectile_spawned.connect(_on_projectile_spawned)


## Seconds between the start of a swing and the blow.
static func strike_delay(kind: StringName) -> float:
	return 0.2 if kind == &"hammer" else 0.07


## True for the attacker's own robot and, in team matches, for its team.
static func same_side(source_id: int, source_team: int, target: Robot) -> bool:
	return target.robot_id == source_id or (Net.config.get("mode") == "teams" and target.team == source_team)


## Server only. Hurts and pushes every robot near `pos` that is not behind a wall. The attacker's
## own side is only pushed, at half strength.
static func blast(world: World3D, pos: Vector3, radius: float, damage: float, impulse: float,
		source_id: int, source_team: int) -> void:
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = Layers.WORLD
	ray.from = pos
	for system: WeaponSystem in active.duplicate():
		var target := system.robot
		if not target.simulate or not target.alive or target.get_world_3d() != world:
			continue
		system._setup()
		if target.global_position.distance_to(pos) > radius + system._bound:
			continue
		var near := system._nearest_part(pos)
		if near.is_empty() or near.distance > radius:
			continue
		ray.to = near.point
		if not world.direct_space_state.intersect_ray(ray).is_empty():
			ray.to = target.core_position()
			if not world.direct_space_state.intersect_ray(ray).is_empty():
				continue
		if same_side(source_id, source_team, target):
			target.apply_blast(pos, radius, 0.0, impulse * 0.5, source_id)
		else:
			target.apply_blast(pos, radius, damage, impulse, source_id)


## Server only, once per physics tick while the robot is alive with controls enabled.
func simulate_tick(delta: float) -> void:
	_setup()
	if _mounts.is_empty():
		return
	var input := robot.input
	var held := {&"primary": input.primary, &"secondary": input.secondary, &"passive": true}
	var body := robot.global_transform
	var near: Array[WeaponSystem] = []
	if _has_melee:
		near = _enemies_within(MELEE_MARGIN)
	for mount in _mounts:
		if not mount.part.alive:
			_set_spinning(mount, false)
			continue
		mount.cooldown -= delta
		var pose := body * mount.rest
		var is_held: bool = held[mount.trigger]
		if mount.is_turret:
			if is_held and mount.phase > 0.0 and not _was_held[mount.trigger]:
				mount.cooldown = maxf(mount.cooldown, mount.phase * mount.interval)
			_tick_gun(mount, pose, is_held, delta)
			continue
		match mount.kind:
			&"arc":
				_tick_arc(mount, pose, is_held)
			&"saw":
				_tick_saw(mount, pose.translated_local(Vector3.UP * BLADE_HEIGHT), near, delta)
			&"drum":
				var axle := 0.0 if mount.stats.get("flat", false) else BLADE_HEIGHT
				_tick_drum(mount, pose.translated_local(Vector3.UP * axle), near, is_held, delta)
			&"hammer", &"flipper":
				_tick_swing(mount, pose, near, is_held, delta)
			&"ram":
				_tick_ram(mount, pose, near, delta)
	_was_held.primary = input.primary
	_was_held.secondary = input.secondary


## Every machine, once per rendered frame: turrets follow robot.input.aim, saws spin.
func visual_tick(delta: float) -> void:
	if not robot.is_inside_tree() or not robot.alive:
		return
	_setup()
	if _mounts.is_empty():
		return
	var body := robot.get_global_transform_interpolated()
	for mount in _mounts:
		if not mount.part.alive:
			continue
		if not robot.simulate:
			mount.cooldown -= delta
		elif not robot.controls_enabled:
			_set_spinning(mount, false) # simulate_tick has stopped, so run the drum down here.
		if mount.kind == &"drum" and not (robot.simulate and robot.controls_enabled):
			_drive_drum(mount, delta)
		var aim := Vector3.FORWARD
		if mount.is_turret:
			var pose := body * mount.rest
			aim = (_wanted_direction(mount, pose * mount.pivot()) * pose.basis).normalized()
		mount.animate(aim, delta)


## True when a living part is within `distance` of a world position.
func is_near(pos: Vector3, distance: float) -> bool:
	_setup()
	if robot.global_position.distance_to(pos) > distance + _bound:
		return false
	var near := _nearest_part(pos)
	return not near.is_empty() and near.distance <= distance


## 0..1 readiness per weapon part index, for the HUD. A drum reports its speed. Destroyed weapons are left out.
func readiness() -> Dictionary[int, float]:
	_setup()
	var out: Dictionary[int, float] = {}
	for mount in _mounts:
		if mount.part.alive:
			out[mount.index] = mount.readiness(robot.energy)
	return out


## True while every weapon the robot has left has a scope, which frees the secondary trigger for zooming.
static func can_zoom(owner_robot: Robot) -> bool:
	var scopes := 0
	for part in owner_robot.parts:
		if part.alive and part.def.category == PartDef.Category.WEAPON:
			if not part.def.stats.get("scope", false):
				return false
			scopes += 1
	return scopes > 0


## Where every living gun with a scope points now, as opposed to where the player aims:
## [{pos: Vector3, state: Sight}]. Works on every machine.
func sights() -> Array[Dictionary]:
	_setup()
	var out: Array[Dictionary] = []
	for mount in _mounts:
		if mount.part.alive and mount.stats.get("scope", false):
			out.append(_sight(mount))
	return out


func _sight(mount: WeaponMount) -> Dictionary:
	var barrel := mount.drawn_turret()
	var pose := robot.get_global_transform_interpolated() * mount.rest
	var from := pose * mount.pivot(barrel)
	var reach: float = mount.stats.range
	var distance := from.distance_to(robot.input.aim)
	var wanted := _wanted_direction(mount, from)
	var direction := (pose.basis * barrel.forward()).normalized()
	# The same rules as in _tick_gun. A step of 0 only asks what the mount can reach.
	var local := (wanted * pose.basis).normalized()
	var reachable := barrel.track(local, 0.0)
	var limited := local.angle_to(reachable)
	var state := Sight.OFF_AIM
	if limited > LIMIT_SLACK or _is_self_blocked(mount, barrel):
		state = Sight.NO_SHOT
	elif limited < 0.01 and barrel.forward().angle_to(reachable) <= ALIGNED and distance <= reach:
		state = Sight.ON_AIM
	_ray.from = from
	_ray.to = from + (wanted * distance if state == Sight.ON_AIM else direction * reach)
	var hit := robot.get_world_3d().direct_space_state.intersect_ray(_ray)
	if state != Sight.ON_AIM:
		return {pos = hit.position if hit else _ray.to, state = state}
	if hit and from.distance_to(hit.position) < distance - COVER_MARGIN:
		return {pos = hit.position, state = Sight.OFF_AIM}
	return {pos = from + direction * distance, state = state}


# The parts exist only after Robot.create() has finished, hence the late start.
func _setup() -> void:
	if _is_setup:
		return
	_is_setup = true
	var same: Dictionary[StringName, Array] = {}
	for part in robot.parts:
		var box := part.placement.transform() * part.def.local_aabb()
		_boxes.append(box)
		for corner in 8:
			_bound = maxf(_bound, box.get_endpoint(corner).length())
		if part.def.category != PartDef.Category.WEAPON:
			continue
		var mount := WeaponMount.new(part)
		_mounts.append(mount)
		_has_melee = _has_melee or not (mount.is_turret or mount.kind == &"arc")
		same.get_or_add(part.def.id, []).append(mount)
	for group: Array in same.values():
		for i in group.size():
			var mount: WeaponMount = group[i]
			if mount.is_turret and mount.interval <= 0.2:
				mount.phase = float(i) / group.size()
	_ray.collision_mask = HIT_MASK
	_ray.exclude = [robot.get_rid()]
	_ray.hit_from_inside = true
	_shape_query.collision_mask = Layers.ROBOTS
	_shape_query.exclude = [robot.get_rid()]


# ---- Guns

func _tick_gun(mount: WeaponMount, pose: Transform3D, held: bool, delta: float) -> void:
	var wanted := _wanted_direction(mount, pose * mount.pivot())
	var local := (wanted * pose.basis).normalized()
	var reachable := mount.turret.track(local, mount.turn_rate * delta)
	if not held or mount.cooldown > 0.0:
		return
	var tolerance := ALIGNED_CONE if mount.kind == &"cone" else ALIGNED
	if mount.turret.forward().angle_to(reachable) > tolerance:
		return
	var limited := local.angle_to(reachable)
	if limited > LIMIT_SLACK or robot.energy < mount.energy or _is_self_blocked(mount):
		return
	robot.use_energy(mount.energy)
	mount.cooldown = maxf(mount.cooldown, -delta) + mount.interval
	var from := pose * mount.pivot()
	var muzzle := pose * mount.muzzle()
	var direction := (pose.basis * mount.turret.forward()).normalized()
	# Close enough counts as on target: shots go where the player points, not where a
	# still-moving barrel does.
	if limited < 0.01:
		direction = wanted
		if mount.kind == &"projectile" and muzzle.distance_to(robot.input.aim) > 2.0:
			direction = _wanted_direction(mount, muzzle)
	match mount.kind:
		&"hitscan":
			_fire_hitscan(mount, from, muzzle, direction)
		&"projectile":
			_fire_projectile(mount, from, muzzle, direction)
		&"cone":
			_fire_cone(mount, from, muzzle, direction)


## World direction from `from` that hits the aim point, raised for shells that drop.
func _wanted_direction(mount: WeaponMount, from: Vector3) -> Vector3:
	var offset := robot.input.aim - from
	if offset.length_squared() < 0.25:
		return -robot.global_basis.z
	var gravity: float = mount.stats.get("gravity", 0.0)
	var flat := Vector3(offset.x, 0, offset.z)
	var distance := flat.length()
	if gravity <= 0.0 or distance < 0.5:
		return offset.normalized()
	var v2: float = mount.stats.speed * mount.stats.speed
	var root := v2 * v2 - gravity * (gravity * distance * distance + 2.0 * offset.y * v2)
	# Two arcs reach the point, a flat one and a high one. Out of range: 45 degrees gets closest.
	var side := 1.0 if mount.stats.get("lob", false) else -1.0
	var slope := (v2 + side * sqrt(root)) / (gravity * distance) if root >= 0.0 else 1.0
	return (flat / distance + Vector3.UP * slope).normalized()


## True when one of the robot's own living parts is in front of the barrel.
func _is_self_blocked(mount: WeaponMount, barrel := mount.turret) -> bool:
	var from := mount.rest * mount.pivot(barrel)
	var to := mount.rest * (mount.muzzle(barrel) + barrel.forward() * SELF_BLOCK_DISTANCE)
	for part in robot.parts:
		if part.alive and part.index != mount.index \
				and _boxes[part.index].grow(-0.04).intersects_segment(from, to) != null:
			return true
	return false


func _fire_hitscan(mount: WeaponMount, from: Vector3, muzzle: Vector3, direction: Vector3) -> void:
	var stats := mount.stats
	var space := robot.get_world_3d().direct_space_state
	var pellets: int = stats.pellets
	# Pellets that strike the same part are dealt as one hit.
	var hits: Dictionary[Robot, Dictionary] = {}
	var pushes: Dictionary[Robot, Vector3] = {}
	for i in pellets:
		var aim := _spread(direction, stats.spread)
		_ray.from = from
		_ray.to = from + aim * float(stats.range)
		var hit := space.intersect_ray(_ray)
		var end: Vector3 = hit.position if hit else _ray.to
		var start := muzzle if from.distance_squared_to(end) > from.distance_squared_to(muzzle) else from
		GameEvents.shot.emit(robot.robot_id, mount.index, mount.fx, start, end)
		var target := hit.get("collider") as Robot
		if target == null or not _can_hurt(target):
			continue
		var index := target.part_from_shape(hit.shape)
		if index < 0:
			continue
		if stats.has("pierce"):
			_pierce(target, end, aim, stats)
			_push(target, aim * float(stats.impulse), end)
			continue
		var by_part: Dictionary = hits.get_or_add(target, {})
		var entry: Array = by_part.get_or_add(index, [0, end])
		entry[0] += 1
		pushes[target] = pushes.get(target, Vector3.ZERO) + aim * float(stats.impulse)
	for target in hits:
		var at := Vector3.ZERO
		for index: int in hits[target]:
			var entry: Array = hits[target][index]
			at = entry[1]
			target.apply_damage(index, float(stats.damage) * entry[0], robot.robot_id, at)
		_push(target, pushes[target], at)
	_recoil(direction * float(stats.impulse) * pellets * RECOIL, muzzle)


## A slug spends its damage on one part after another along its path.
func _pierce(target: Robot, from: Vector3, direction: Vector3, stats: Dictionary) -> void:
	var to_local := target.global_transform.affine_inverse()
	var start := to_local * (from - direction * 0.05)
	var end := to_local * (from + direction * PIERCE_DEPTH)
	target.weapons._setup()
	var line: Array[Array] = []
	for part in target.parts:
		if part.alive:
			var entry: Variant = target.weapons._boxes[part.index].intersects_segment(start, end)
			if entry != null:
				line.append([start.distance_to(entry), part.index, entry])
	line.sort()
	var damage: float = stats.damage
	for i in mini(line.size(), stats.pierce):
		var part := target.parts[line[i][1]]
		if not part.alive:
			continue # It fell off with the one before.
		var takes := minf(damage, part.hp + target.shield)
		target.apply_damage(part.index, takes, robot.robot_id, target.global_transform * (line[i][2] as Vector3))
		damage -= takes
		if damage < 1.0 or not target.alive:
			return


func _fire_projectile(mount: WeaponMount, from: Vector3, muzzle: Vector3, direction: Vector3) -> void:
	var stats := mount.stats
	var aim := _spread(direction, stats.spread)
	Projectile.launch(robot, stats, from, muzzle, aim * float(stats.speed), mount.index)
	mount.show_shot()
	# Rockets push themselves, and what a thrown mine does later is no kick now.
	var share := ROCKET_RECOIL if stats.homing > 0.0 or stats.has("sense") else RECOIL
	_recoil(aim * float(stats.impulse) * share, muzzle)


func _fire_cone(mount: WeaponMount, from: Vector3, muzzle: Vector3, direction: Vector3) -> void:
	var stats := mount.stats
	var reach: float = stats.range
	var space := robot.get_world_3d().direct_space_state
	_ray.collision_mask = Layers.WORLD
	_ray.from = from
	_ray.to = from + direction * reach
	var wall := space.intersect_ray(_ray)
	GameEvents.shot.emit(robot.robot_id, mount.index, mount.fx, muzzle, wall.position if wall else _ray.to)
	for enemy in _enemies_within(reach):
		var target := enemy.robot
		var to_local := target.global_transform.affine_inverse()
		var burned := enemy._parts_in_cone(to_local * from, to_local.basis * direction,
			deg_to_rad(stats.angle), reach)
		for i in mini(burned.size(), FLAME_FALLOFF.size()):
			var pos: Vector3 = target.global_transform * (burned[i][2] as Vector3)
			if i == 0:
				_ray.to = pos
				if not space.intersect_ray(_ray).is_empty():
					break
			target.apply_damage(burned[i][1], float(stats.damage) * FLAME_FALLOFF[i], robot.robot_id, pos)
	_ray.collision_mask = HIT_MASK


## Sparks to the nearest part of every enemy in reach, wherever the player points.
func _tick_arc(mount: WeaponMount, pose: Transform3D, held: bool) -> void:
	if not held or mount.cooldown > 0.0 or robot.energy < mount.energy:
		return
	var stats := mount.stats
	var from := pose * Vector3(0, COIL_HEIGHT, 0)
	var space := robot.get_world_3d().direct_space_state
	var struck := false
	_ray.collision_mask = Layers.WORLD
	_ray.from = from
	for enemy in _enemies_within(stats.range):
		var target := enemy.robot
		var found := enemy._parts_in_cone(target.global_transform.affine_inverse() * from, Vector3.UP, PI, stats.range)
		if found.is_empty():
			continue
		_ray.to = target.global_transform * (found[0][2] as Vector3)
		if not space.intersect_ray(_ray).is_empty():
			continue
		struck = true
		for i in mini(found.size(), ARC_FALLOFF.size()):
			var at: Vector3 = target.global_transform * (found[i][2] as Vector3)
			GameEvents.shot.emit(robot.robot_id, mount.index, mount.fx, from, at)
			target.apply_damage(found[i][1], float(stats.damage) * ARC_FALLOFF[i], robot.robot_id, at)
		target.energy = maxf(target.energy - float(stats.drain), 0.0)
	_ray.collision_mask = HIT_MASK
	# Without anything to jump to it costs nothing.
	if struck:
		robot.use_energy(mount.energy)
		mount.cooldown = mount.interval


## [distance, part index, nearest point] of living parts in the cone, nearest first, in robot space.
func _parts_in_cone(from: Vector3, direction: Vector3, angle: float, reach: float) -> Array[Array]:
	var out: Array[Array] = []
	for part in robot.parts:
		if not part.alive:
			continue
		var box := _boxes[part.index]
		var point := from.clamp(box.position, box.end)
		var distance := from.distance_to(point)
		if distance > reach:
			continue
		var center := box.get_center() - from
		var width := atan2(0.25, center.length())
		if distance > 0.05 and direction.angle_to(center) > angle + width \
				and direction.angle_to(point - from) > angle:
			continue
		out.append([distance, part.index, point])
	out.sort()
	return out


func _spread(direction: Vector3, degrees: float) -> Vector3:
	if degrees <= 0.0:
		return direction
	var side := direction.cross(Vector3.UP if absf(direction.y) < 0.9 else Vector3.RIGHT).normalized()
	var offset := side.rotated(direction, rng.randf() * TAU) * sqrt(rng.randf()) * tan(deg_to_rad(degrees))
	return (direction + offset).normalized()


# ---- Melee

func _tick_saw(mount: WeaponMount, pose: Transform3D, near: Array[WeaponSystem], delta: float) -> void:
	var target: Robot = null
	var contact := {}
	if not near.is_empty():
		var touching := _touching(_sphere(&"saw", float(mount.stats.radius) + SAW_BITE), pose)
		var best := INF
		for other in touching:
			var found := other.weapons._nearest_part(pose.origin, touching[other])
			if found and found.distance < best:
				best = found.distance
				contact = found
				target = other
	if mount.pending > 0.0 and (target != mount.pending_target or contact.part != mount.pending_part \
			or mount.pending_time >= SAW_DAMAGE_STEP - 0.001):
		if is_instance_valid(mount.pending_target):
			mount.pending_target.apply_damage(mount.pending_part, mount.pending, robot.robot_id, mount.pending_pos)
		mount.pending = 0.0
		mount.pending_time = 0.0
	mount.pending_target = target
	if target and target.alive:
		mount.pending_part = contact.part
		mount.pending_pos = contact.point
		mount.pending += float(mount.stats.damage) * delta
		mount.pending_time += delta


func _tick_drum(mount: WeaponMount, pose: Transform3D, near: Array[WeaponSystem], held: bool, delta: float) -> void:
	var driven := held and robot.use_energy(mount.energy * delta)
	_set_spinning(mount, driven)
	_drive_drum(mount, delta)
	if near.is_empty() or mount.cooldown > 0.0 or mount.spin < DRUM_MIN_SPIN:
		return
	var width := 2.0 * (float(mount.stats.radius) + 0.15)
	var size := Vector3(width, 0.5, width) if mount.stats.get("flat", false) else Vector3(1.6, width, width)
	var touching := _touching(_box(mount.fx, size), pose)
	for target in touching:
		var power := mount.spin
		# A drum throws upwards, a lying bar slaps aside.
		var lift := 0.25 if mount.stats.get("flat", false) else 0.8
		if _strike(mount, target, touching[target], pose.origin, power, Vector3.UP * lift):
			mount.cooldown = mount.stats.cooldown
			mount.spin *= DRUM_SPIN_AFTER_HIT
			GameEvents.weapon_action.emit(robot.robot_id, mount.index, &"drum_hit")
			break


func _set_spinning(mount: WeaponMount, driven: bool) -> void:
	if driven != mount.spinning:
		mount.spinning = driven
		GameEvents.weapon_action.emit(robot.robot_id, mount.index, &"spin_up" if driven else &"spin_down")


func _drive_drum(mount: WeaponMount, delta: float) -> void:
	mount.spin = move_toward(mount.spin, 1.0 if mount.spinning else 0.0, delta / float(mount.stats.spinup))


func _tick_swing(mount: WeaponMount, pose: Transform3D, near: Array[WeaponSystem], held: bool, delta: float) -> void:
	if mount.strike_in >= 0.0:
		mount.strike_in -= delta
		if mount.strike_in < 0.0 and not near.is_empty():
			_land_swing(mount, pose)
	elif held and mount.cooldown <= 0.0 and robot.use_energy(mount.energy):
		mount.cooldown = mount.interval
		mount.strike_in = strike_delay(mount.kind)
		GameEvents.weapon_action.emit(robot.robot_id, mount.index, &"swing" if mount.kind == &"hammer" else &"flip")


func _land_swing(mount: WeaponMount, pose: Transform3D) -> void:
	var reach: float = mount.stats.reach
	var hammer := mount.kind == &"hammer"
	# The arm sweeps the quarter circle between local forward and local up, so the same
	# zone serves a weapon on the deck and one on the bumper. A hammer also comes down on what is
	# lower than its mount.
	var below := 1.1 if hammer else 0.45
	var size := Vector3(0.8 if hammer else 0.95, reach + below, reach + 0.3)
	var zone := pose * Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.5 - below, -size.z * 0.5 + 0.1))
	var push := (-pose.basis.y * 0.8 - pose.basis.z * 0.6) if hammer else (Vector3.UP + pose.basis.y * 0.15 - pose.basis.z * 0.15)
	var head := pose * (Vector3(0, 0.1, -0.75) * reach if hammer else Vector3(0, 0, -0.5) * reach)
	var touching := _touching(_box(mount.kind, size), zone)
	for target in touching:
		_strike(mount, target, touching[target], head, 1.0, push.normalized(), hammer)


func _tick_ram(mount: WeaponMount, pose: Transform3D, near: Array[WeaponSystem], delta: float) -> void:
	for id: int in mount.recent.keys():
		mount.recent[id] -= delta
		if mount.recent[id] <= 0.0:
			mount.recent.erase(id)
	if near.is_empty():
		return
	var axis := pose.basis.y
	var touching := _touching(_box(&"ram", Vector3(0.45, 0.9, 0.45)), pose.translated(axis * 0.5))
	for target in touching:
		if mount.recent.has(target.robot_id):
			continue
		var found := target.weapons._nearest_part(pose.origin + axis * 0.25, touching[target])
		if found.is_empty():
			continue
		var closing := (_velocity_at(robot, pose.origin) - _velocity_at(target, found.point)).dot(axis)
		# Strike just before the bodies meet: once they have, the solver has eaten the speed.
		if closing < RAM_MIN_SPEED or found.distance > 0.1 + closing * delta * 1.5:
			continue
		mount.recent[target.robot_id] = RAM_COOLDOWN
		target.apply_damage(found.part, float(mount.stats.damage) * minf(closing, RAM_MAX_SPEED), robot.robot_id, found.point)


## One blow of a drum, hammer or flipper. `push` is the main direction of the impulse; unless
## `exact`, the target is also thrown away from the attacker.
func _strike(mount: WeaponMount, target: Robot, indices: PackedInt32Array, from: Vector3, power: float,
		push: Vector3, exact := false) -> bool:
	var found := target.weapons._nearest_part(from, indices)
	if found.is_empty():
		return false
	var damage := float(mount.stats.damage) * power
	if mount.kind == &"hammer":
		_smash(target, indices, from, damage)
	else:
		target.apply_damage(found.part, damage, robot.robot_id, found.point)
	var direction := push
	if not exact:
		var away := target.core_position() - robot.core_position()
		away.y = 0.0
		direction += away.normalized() * (0.6 if mount.kind == &"drum" else 0.25)
	var impulse := direction.normalized() * float(mount.stats.impulse) * power
	_push(target, impulse, found.point)
	_recoil(impulse * MELEE_RECOIL, found.point)
	return true


## A hammer breaks through: what the nearest part cannot take goes on to the ones behind it.
func _smash(target: Robot, indices: PackedInt32Array, from: Vector3, damage: float) -> void:
	for i in SMASH_PARTS:
		var found := target.weapons._nearest_part(from, indices)
		if found.is_empty() or not target.alive:
			return
		var part: Robot.PartState = target.parts[found.part]
		var takes := minf(damage, part.hp + target.shield)
		target.apply_damage(found.part, takes, robot.robot_id, found.point)
		damage -= takes
		if damage < 1.0:
			return


## Enemies whose bounds come within `margin` of this robot's bounds.
func _enemies_within(margin: float) -> Array[WeaponSystem]:
	var out: Array[WeaponSystem] = []
	var world := robot.get_world_3d()
	for other in active:
		if other == self or not other.robot.simulate or not _can_hurt(other.robot):
			continue
		other._setup()
		if robot.global_position.distance_to(other.robot.global_position) < margin + _bound + other._bound \
				and other.robot.get_world_3d() == world:
			out.append(other)
	return out


## Enemy robots overlapping a shape, with the indices of the living parts that do.
func _touching(shape: Shape3D, pose: Transform3D) -> Dictionary[Robot, PackedInt32Array]:
	_shape_query.shape = shape
	_shape_query.transform = pose
	var out: Dictionary[Robot, PackedInt32Array] = {}
	for hit in robot.get_world_3d().direct_space_state.intersect_shape(_shape_query, 64):
		var target := hit.collider as Robot
		if target == null or not _can_hurt(target):
			continue
		var index := target.part_from_shape(hit.shape)
		if index < 0 or not target.parts[index].alive:
			continue
		var indices: PackedInt32Array = out.get(target, PackedInt32Array())
		indices.append(index)
		out[target] = indices
	return out


## {part, point (world), distance} of this robot's living part nearest to a world position.
## Empty `indices` means any part.
func _nearest_part(pos: Vector3, indices := PackedInt32Array()) -> Dictionary:
	_setup()
	var local := robot.global_transform.affine_inverse() * pos
	var best := INF
	var best_part := -1
	var best_point := Vector3.ZERO
	for part in robot.parts:
		if not part.alive or not (indices.is_empty() or indices.has(part.index)):
			continue
		var box := _boxes[part.index]
		var point := local.clamp(box.position, box.end)
		var distance := local.distance_squared_to(point)
		if distance < best:
			best = distance
			best_part = part.index
			best_point = point
	if best_part < 0:
		return {}
	return {part = best_part, point = robot.global_transform * best_point, distance = sqrt(best)}


func _can_hurt(target: Robot) -> bool:
	return target.alive and not same_side(robot.robot_id, robot.team, target)


func _sphere(key: StringName, radius: float) -> Shape3D:
	if not _shapes.has(key):
		var shape := SphereShape3D.new()
		shape.radius = radius
		_shapes[key] = shape
	return _shapes[key]


func _box(key: StringName, size: Vector3) -> Shape3D:
	if not _shapes.has(key):
		var shape := BoxShape3D.new()
		shape.size = size
		_shapes[key] = shape
	return _shapes[key]


# ---- Forces

static func _velocity_at(body: Robot, pos: Vector3) -> Vector3:
	return body.linear_velocity + body.angular_velocity.cross(pos - body.core_position())


func _push(target: Robot, impulse: Vector3, at: Vector3) -> void:
	if impulse.is_zero_approx():
		return
	target.last_attacker_id = robot.robot_id
	_impulse_at(target, impulse, at, 0.6)


func _recoil(impulse: Vector3, at: Vector3) -> void:
	if not impulse.is_zero_approx():
		_impulse_at(robot, -impulse, at, 0.3)


## `lever` below 1 moves the push toward the centre of mass, so that robots are shoved more than spun.
static func _impulse_at(body: Robot, impulse: Vector3, at: Vector3, lever: float) -> void:
	if body.freeze:
		return
	var center := PhysicsServer3D.body_get_direct_state(body.get_rid()).center_of_mass
	impulse = impulse.limit_length(body.mass * MAX_KICK)
	body.kick(impulse, (at - body.global_position - center) * lever)


# ---- Events, for visuals on every machine and for reload bars on clients

func _on_shot(id: int, part_index: int, _fx: StringName, _from: Vector3, _to: Vector3) -> void:
	if id == robot.robot_id:
		_show_shot(_mount_for(part_index))


func _on_weapon_action(id: int, part_index: int, action: StringName) -> void:
	if id != robot.robot_id:
		return
	var mount := _mount_for(part_index)
	if mount == null:
		return
	match action:
		&"swing", &"flip":
			mount.show_swing()
			if not robot.simulate:
				mount.cooldown = mount.interval
		&"spin_up":
			mount.spinning = true
		&"spin_down":
			mount.spinning = false
		&"drum_hit":
			if not robot.simulate:
				mount.spin *= DRUM_SPIN_AFTER_HIT


func _on_projectile_spawned(id: int, owner_id: int, fx: StringName, pos: Vector3, vel: Vector3) -> void:
	if owner_id != robot.robot_id or robot.simulate or not robot.is_inside_tree():
		return
	_setup()
	# The event does not say which part fired: take the loaded launcher nearest to the muzzle position.
	var best: WeaponMount = null
	var best_score := INF
	for mount in _mounts:
		if mount.fx != fx or mount.kind != &"projectile":
			continue
		var score := (robot.global_transform * mount.rest.origin).distance_to(pos) + maxf(mount.cooldown, 0.0) * 5.0
		if score < best_score:
			best = mount
			best_score = score
	if best:
		_show_shot(best)
		Projectile.fly_copy(robot, best.stats, id, pos, vel)


func _show_shot(mount: WeaponMount) -> void:
	if mount == null:
		return
	mount.show_shot()
	if not robot.simulate:
		mount.cooldown = mount.interval


func _mount_for(part_index: int) -> WeaponMount:
	_setup()
	for mount in _mounts:
		if mount.index == part_index:
			return mount
	return null
