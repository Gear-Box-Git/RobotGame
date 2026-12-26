class_name Robot
extends RigidBody3D
## A robot in the arena, built from a blueprint. The server creates it with
## simulate = true and owns all physics and damage. Clients create it with
## simulate = false: a kinematic puppet moved by apply_snapshot(). The one the client's own
## player drives also calls predict(), which simulates its driving ahead of the snapshots.

signal parts_lost(indices: PackedInt32Array)
signal died(killer_id: int)


class PartState:
	extends RefCounted
	var index: int
	var def: PartDef
	var placement: RobotBlueprint.Placement
	var hp: float
	var alive := true
	## Visual root from PartVisuals, child of the robot.
	var visual: Node3D
	var shape: CollisionShape3D
	## Space it fills, in robot space.
	var bounds: AABB


## One received snapshot waiting to be shown.
class Frame:
	extends RefCounted
	var time: float
	var position: Vector3
	var rotation: Quaternion
	var velocity: Vector3
	var spin: Vector3


## A blast deals at most this many times its damage to one robot.
const BLAST_PARTS := 1.6
## Damage from the arena counts for whoever hit this robot within this many seconds.
const ATTRIBUTION_TIME := 6.0
const INTERPOLATION_DELAY := 0.08
## Hits near the edge of a light robot could otherwise spin it like a top, radians per second.
const MAX_SPIN := 11.0
## A single hit adds at most this much spin.
const MAX_SPIN_KICK := 5.0
## Several launches in a row may not throw a robot over the arena walls, m/s.
const MAX_RISE := 13.0
## Seconds between looks for the worst part.
const REPAIR_SEARCH := 0.1
const MAX_EXTRAPOLATION := 0.1
const MAX_FRAMES := 12
const MAX_DEBRIS_PER_EVENT := 26
const SNAPSHOT_HEADER := 47

var robot_id := 0
var display_name := ""
var team := 0
var blueprint: RobotBlueprint
var simulate := false
var alive := true
## False during countdown: driving and weapons are ignored.
var controls_enabled := false
var input := RobotInput.new()
var parts: Array[PartState] = []
var energy := 0.0
var energy_max := 0.0
var energy_regen := 0.0
var shield := 0.0
var shield_max := 0.0
## Robot currently blamed for damage done by the arena.
var last_attacker_id := 0
var weapons: WeaponSystem
var drive: RobotDrive
## True while thrusters burn, on every machine.
var boosting: bool:
	get:
		return drive.boosting
## Distance from the centre of mass to the farthest corner.
var reach := 1.0
## Client only. Set for the robot this player drives; Match then feeds `input` locally.
var prediction: RobotPrediction
var _scorch_wait := 0.0

var _core := 0
var _links: Array[PackedInt32Array] = []
var _shape_to_part := PackedInt32Array()
var _attribution_left := 0.0
var _shield_wait := 0.0
var _shield_delay := 0.0
var _shield_recharge := 0.0
var _shield_down := false
var _repair_pulse := 0.0
var _repair_search := 0.0
var _repair_units: Array[PartState] = []
var _mending: PartState
var _frames: Array[Frame] = []
var _clock_offset := 0.0


## The origin of the body is the blueprint origin (cell 0,0,0), not the core.
static func create(bp: RobotBlueprint, id: int, robot_name: String, simulated: bool) -> Robot:
	var robot := Robot.new()
	robot.name = "Robot_%d" % id if id >= 0 else "Bot_%d" % -id
	robot.blueprint = bp
	robot.robot_id = id
	robot.display_name = robot_name
	robot.simulate = simulated
	robot.collision_layer = Layers.ROBOTS
	robot.collision_mask = Layers.WORLD | Layers.ROBOTS
	robot.freeze = not simulated
	robot.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	robot.can_sleep = false
	robot.angular_damp = 0.3
	var material := PhysicsMaterial.new()
	material.friction = 0.35
	material.bounce = 0.05
	robot.physics_material_override = material
	if not simulated:
		# Puppets are placed every rendered frame, already interpolated.
		robot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	robot._core = bp.core_index()
	robot._links = bp.neighbours()
	for i in bp.parts.size():
		var state := PartState.new()
		state.index = i
		state.placement = bp.parts[i]
		state.def = state.placement.def()
		state.hp = state.def.hp
		state.visual = PartVisuals.build(state.placement.id, bp.colors, state.placement.paint)
		state.visual.transform = state.placement.transform()
		robot.add_child(state.visual)
		# Wheels and turrets are animated per rendered frame, on top of the body's own smoothing.
		state.visual.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		state.bounds = state.visual.transform * state.def.local_aabb()
		state.shape = _build_shape(state.def)
		state.shape.transform = state.visual.transform * state.shape.transform
		robot.add_child(state.shape)
		robot.parts.append(state)
	robot.weapons = WeaponSystem.new()
	robot.weapons.name = "Weapons"
	robot.weapons.robot = robot
	robot.add_child(robot.weapons)
	robot.drive = RobotDrive.new(robot)
	robot._refresh()
	robot.energy = robot.energy_max
	robot.shield = robot.shield_max
	return robot


static func _build_shape(def: PartDef) -> CollisionShape3D:
	var node := CollisionShape3D.new()
	var bounds := def.local_aabb()
	node.position = bounds.get_center()
	match def.kind():
		&"wheel":
			# Smaller than the tyre, which leaves room for the suspension to move.
			var cylinder := CylinderShape3D.new()
			cylinder.radius = float(def.stats.radius) * 0.64
			cylinder.height = bounds.size.y * 0.9
			node.shape = cylinder
			return node
		&"track":
			var track := BoxShape3D.new()
			track.size = Vector3(float(def.stats.radius) * 1.4, bounds.size.y * 0.96, bounds.size.z * 0.94)
			node.shape = track
			return node
	if def.stats.get("sloped", false):
		# Full underside and back, sloping down towards the front.
		var hull := ConvexPolygonShape3D.new()
		var half := bounds.size * 0.48
		hull.points = PackedVector3Array([
			Vector3(-half.x, -half.y, -half.z), Vector3(half.x, -half.y, -half.z),
			Vector3(-half.x, -half.y, half.z), Vector3(half.x, -half.y, half.z),
			Vector3(-half.x, half.y, half.z), Vector3(half.x, half.y, half.z)])
		node.shape = hull
		return node
	var box := BoxShape3D.new()
	box.size = bounds.size * 0.96
	node.shape = box
	return node


## Client only, for the robot this player drives.
func predict() -> void:
	if not simulate:
		prediction = RobotPrediction.new(self)


## Recomputes everything that depends on which parts are left.
func _refresh() -> void:
	var total := 0.0
	var center := Vector3.ZERO
	energy_max = 0.0
	energy_regen = 0.0
	shield_max = 0.0
	_shield_recharge = 0.0
	_shield_delay = 0.0
	_repair_units.clear()
	for part in parts:
		if not part.alive:
			continue
		total += part.def.mass
		center += part.bounds.get_center() * part.def.mass
		var stats := part.def.stats
		energy_max += float(stats.get("energy_max", 0.0))
		energy_regen += float(stats.get("energy_regen", 0.0))
		if part.def.kind() == &"shield":
			shield_max += float(stats.capacity)
			_shield_recharge += float(stats.recharge)
			_shield_delay = maxf(_shield_delay, float(stats.delay))
		elif part.def.kind() == &"repair":
			_repair_units.append(part)
	energy = minf(energy, energy_max)
	shield = minf(shield, shield_max)
	if total <= 0.0:
		drive.rebuild()
		return
	center /= total
	var moments := Vector3.ZERO
	reach = 0.0
	for part in parts:
		if not part.alive:
			continue
		var d := part.bounds.get_center() - center
		var d2 := d * d
		var s2 := part.bounds.size * part.bounds.size / 12.0
		moments += part.def.mass * Vector3(d2.y + d2.z + s2.y + s2.z, d2.x + d2.z + s2.x + s2.z, d2.x + d2.y + s2.x + s2.y)
		reach = maxf(reach, (d.abs() + part.bounds.size * 0.5).length())
	mass = total
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = center
	inertia = moments
	drive.rebuild()


## Puts the robot on the ground at a spawn point (origin on the floor, facing -Z), wheels touching.
func place_on_ground(at: Transform3D) -> void:
	var lowest := INF
	for part in parts:
		if part.alive:
			lowest = minf(lowest, part.bounds.position.y)
	for unit in drive.units:
		if RobotDrive._can_carry(unit):
			for foot in unit.feet:
				lowest = minf(lowest, foot.hub.y - unit.radius)
	transform = at.orthonormalized().translated_local(Vector3.UP * (0.03 - lowest))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	if not alive:
		return
	if prediction != null:
		prediction.step(delta)
		return
	if not simulate:
		drive.puppet_tick()
		return
	if _attribution_left > 0.0:
		_attribution_left -= delta
		if _attribution_left <= 0.0:
			last_attacker_id = 0
	limit_speed()
	energy = minf(energy + energy_regen * delta, energy_max)
	_simulate_shield(delta)
	_simulate_repair(delta)
	drive.simulate(delta)
	if controls_enabled:
		weapons.simulate_tick(delta)


func limit_speed() -> void:
	if angular_velocity.length_squared() > MAX_SPIN * MAX_SPIN:
		angular_velocity = angular_velocity.limit_length(MAX_SPIN)
	if linear_velocity.y > MAX_RISE:
		linear_velocity.y = MAX_RISE


func _is_predicted() -> bool:
	return prediction != null and prediction.active


func _process(delta: float) -> void:
	if not alive:
		return
	if not simulate and not _is_predicted() and not _frames.is_empty():
		_show_time(_now() + _clock_offset - INTERPOLATION_DELAY)
	drive.visual_tick(delta, linear_velocity, angular_velocity)
	_scorch_wait -= delta
	if _scorch_wait <= 0.0:
		_scorch_wait = 0.15
		for part in parts:
			if part.alive:
				PartVisuals.set_damage(part.visual, part.hp / part.def.hp)
	weapons.visual_tick(delta)


func _simulate_shield(delta: float) -> void:
	if shield_max <= 0.0:
		return
	_shield_wait = maxf(_shield_wait - delta, 0.0)
	if _shield_wait > 0.0 or shield >= shield_max:
		return
	shield = minf(shield + _shield_recharge * delta, shield_max)
	if _shield_down:
		_shield_down = false
		GameEvents.weapon_action.emit(robot_id, _part_of_kind(&"shield"), &"shield_on")


## All units mend the living part that is worst off.
func _simulate_repair(delta: float) -> void:
	if _repair_units.is_empty():
		return
	_repair_pulse = maxf(_repair_pulse - delta, 0.0)
	_repair_search -= delta
	if _repair_search <= 0.0:
		_repair_search = REPAIR_SEARCH
		_mending = null
		var worst_fraction := 0.999
		for part in parts:
			if part.alive and part.hp / part.def.hp < worst_fraction:
				worst_fraction = part.hp / part.def.hp
				_mending = part
	if _mending == null or not _mending.alive:
		return
	for unit in _repair_units:
		if not use_energy(float(unit.def.stats.energy) * delta):
			return
		_mending.hp = minf(_mending.hp + float(unit.def.stats.rate) * delta, _mending.def.hp)
		if _repair_pulse <= 0.0:
			_repair_pulse = 1.0
			GameEvents.weapon_action.emit(robot_id, unit.index, &"repair")


func _part_of_kind(kind: StringName) -> int:
	for part in parts:
		if part.alive and part.def.kind() == kind:
			return part.index
	return -1


## World position of the core.
func core_position() -> Vector3:
	return global_transform * (Vector3(blueprint.parts[_core].cell) * RobotBlueprint.CELL)


## Part index for the `shape` value of a ray, shape or contact query. -1 if none.
func part_from_shape(shape_index: int) -> int:
	if shape_index < 0:
		return -1
	if shape_index >= _shape_to_part.size():
		_map_shapes()
		if shape_index >= _shape_to_part.size():
			return -1
	return _shape_to_part[shape_index]


## Lost parts only have their shape disabled, so the numbering never changes.
func _map_shapes() -> void:
	var by_owner: Dictionary[Object, int] = {}
	for part in parts:
		by_owner[part.shape] = part.index
	_shape_to_part.clear()
	for owner_id in get_shape_owners():
		for i in shape_owner_get_shape_count(owner_id):
			var at := shape_owner_get_shape_index(owner_id, i)
			while _shape_to_part.size() <= at:
				_shape_to_part.append(-1)
			_shape_to_part[at] = by_owner.get(shape_owner_get_owner(owner_id), -1)


## Server only. Damages one part; shields absorb first. source_id 0 is the arena.
func apply_damage(part_index: int, amount: float, source_id: int, pos: Vector3) -> void:
	if not simulate or not alive or part_index < 0 or part_index >= parts.size() \
			or not parts[part_index].alive or not is_finite(amount) or amount <= 0.0:
		return
	_blame(source_id)
	var part := parts[part_index]
	var dealt := _absorb(amount)
	var rest := minf(amount - dealt, part.hp)
	part.hp -= rest
	GameEvents.hit.emit(robot_id, part_index, dealt + rest, pos, source_id)
	if part.hp <= 0.0 and part.alive:
		_destroy(PackedInt32Array([part_index]), source_id)


## Server only. Damages every living part within radius, falling off with distance, and pushes.
## Emits one hit event with the total, on the nearest part.
func apply_blast(pos: Vector3, radius: float, damage: float, impulse: float, source_id: int) -> void:
	if not simulate or not alive or radius <= 0.0:
		return
	var local := global_transform.affine_inverse() * pos
	var nearest := -1
	var nearest_distance := radius
	var reached: Array[PartState] = []
	var strength := PackedFloat32Array()
	for part in parts:
		if not part.alive:
			continue
		var distance := local.distance_to(local.clamp(part.bounds.position, part.bounds.end))
		if distance >= radius:
			continue
		reached.append(part)
		strength.append(1.0 - distance / radius)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = part.index
	if nearest < 0:
		return
	_blame(source_id)
	if impulse > 0.0:
		var com := to_global(center_of_mass)
		var point := global_transform * local.clamp(parts[nearest].bounds.position, parts[nearest].bounds.end)
		var direction := (com - pos).normalized() + Vector3.UP * 0.35
		# Pushing partly through the middle keeps blasts from spinning small robots like tops.
		kick(direction.normalized() * impulse * (1.0 - nearest_distance / radius), (point - com) * 0.4)
	if damage <= 0.0:
		return
	var total := 0.0
	var lost := PackedInt32Array()
	# A blast spreads over what it reaches; big robots do not take it many times over.
	var reach_sum := 0.0
	for share in strength:
		reach_sum += share
	var spread := minf(1.0, BLAST_PARTS / maxf(reach_sum, 0.001))
	for i in reached.size():
		var part := reached[i]
		var amount := damage * strength[i] * spread
		var absorbed := _absorb(amount)
		var rest := minf(amount - absorbed, part.hp)
		part.hp -= rest
		total += absorbed + rest
		if part.hp <= 0.0:
			lost.append(part.index)
	GameEvents.hit.emit(robot_id, nearest, total, pos, source_id)
	if not lost.is_empty():
		_destroy(lost, source_id)


## Server only. Pushes the robot at `arm` from its centre of mass, without spinning it too fast.
func kick(impulse: Vector3, arm: Vector3) -> void:
	apply_central_impulse(impulse)
	var basis_now := global_transform.basis.orthonormalized()
	var turn := arm.cross(impulse)
	var spin := basis_now * ((turn * basis_now) / inertia.max(Vector3.ONE))
	apply_torque_impulse(turn * minf(1.0, MAX_SPIN_KICK / maxf(spin.length(), 0.001)))


## Server only. Destroys the robot outright, for example after falling out of the arena.
func kill(source_id := 0) -> void:
	if simulate and alive:
		_blame(source_id)
		_destroy(PackedInt32Array([_core]), source_id)


func _blame(source_id: int) -> void:
	if source_id != 0 and source_id != robot_id:
		last_attacker_id = source_id
		_attribution_left = ATTRIBUTION_TIME


## Takes damage off the shield and returns how much it swallowed.
func _absorb(amount: float) -> float:
	_shield_wait = _shield_delay
	if shield <= 0.0:
		return 0.0
	var absorbed := minf(shield, amount)
	shield -= absorbed
	if shield <= 0.0:
		_shield_down = true
		GameEvents.weapon_action.emit(robot_id, _part_of_kind(&"shield"), &"shield_off")
	return absorbed


## Takes energy if there is enough and returns whether it did. Clients only look: what is left
## arrives with the snapshots.
func use_energy(amount: float) -> bool:
	if energy < amount:
		return false
	if simulate:
		energy -= amount
	return true


## Runs on every machine: removes the parts and throws debris. Safe to repeat.
## The server also removes what is no longer joined to the core and announces the full list;
## clients remove exactly what they are told.
func destroy_parts(indices: PackedInt32Array) -> void:
	if simulate:
		_destroy(indices, last_attacker_id)
	else:
		_remove(indices, true)


func _destroy(indices: PackedInt32Array, source_id: int) -> void:
	if not alive:
		return
	var left := PackedByteArray()
	left.resize(parts.size())
	for part in parts:
		left[part.index] = int(part.alive)
	for index in indices:
		if index >= 0 and index < parts.size():
			left[index] = 0
	var kept := PackedByteArray()
	kept.resize(parts.size())
	for index in blueprint.connected_to_core(left, _links):
		kept[index] = 1
	# Without its last means to move or attack a robot is out: the core goes up with the rest.
	if can_fight() and not _any_useful(kept):
		kept.fill(0)
	var lost := PackedInt32Array()
	for part in parts:
		if part.alive and kept[part.index] == 0:
			lost.append(part.index)
	if lost.is_empty():
		return
	var pos := core_position()
	var killer := source_id if source_id != robot_id and source_id != 0 else last_attacker_id
	var emitter := _part_of_kind(&"shield") if shield > 0.0 else -1
	_remove(lost, true)
	if emitter >= 0 and shield_max <= 0.0:
		GameEvents.weapon_action.emit(robot_id, emitter, &"shield_off")
	GameEvents.parts_destroyed.emit(robot_id, lost, source_id)
	if not alive:
		GameEvents.explosion.emit(pos, 3.0, &"robot")
		GameEvents.robot_destroyed.emit(robot_id, killer, pos)
		died.emit(killer)


## True while something is left to drive, boost or attack with.
func can_fight() -> bool:
	return parts.any(func(part: PartState) -> bool: return part.alive and _is_useful(part))


func _any_useful(kept: PackedByteArray) -> bool:
	return parts.any(func(part: PartState) -> bool: return kept[part.index] == 1 and _is_useful(part))


static func _is_useful(part: PartState) -> bool:
	return part.def.category == PartDef.Category.MOBILITY or part.def.category == PartDef.Category.WEAPON


func _remove(indices: PackedInt32Array, with_debris: bool) -> void:
	var lost := PackedInt32Array()
	for index in indices:
		if index < 0 or index >= parts.size() or not parts[index].alive:
			continue
		var part := parts[index]
		part.alive = false
		part.hp = 0.0
		part.visual.visible = false
		# Damage can arrive from physics callbacks, where shapes must not change at once.
		part.shape.set_deferred(&"disabled", true)
		lost.append(index)
	if lost.is_empty():
		return
	if with_debris and is_inside_tree():
		_throw_debris(lost)
	if parts[_core].alive:
		_refresh()
	else:
		alive = false
		energy = 0.0
		shield = 0.0
		drive.boosting = false
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		set_deferred(&"freeze", true)
		set_deferred(&"collision_layer", 0)
		set_deferred(&"collision_mask", 0)
		for part in parts:
			part.visual.visible = false
	parts_lost.emit(lost)


func _throw_debris(lost: PackedInt32Array) -> void:
	var com := to_global(center_of_mass)
	var burst := 5.0 if not parts[_core].alive else 2.2
	# On a big break-up evenly spread pieces stand in for the rest.
	var step := maxf(1.0, float(lost.size()) / MAX_DEBRIS_PER_EVENT)
	var at := 0.0
	while int(at) < lost.size():
		var part := parts[lost[int(at)]]
		at += step
		var arm := global_transform * part.bounds.get_center() - com
		var out := (arm.normalized() + Vector3.UP * 0.8 + _random_vector() * 0.6) * burst * randf_range(0.6, 1.3)
		RobotDebris.spawn(self, part, linear_velocity + angular_velocity.cross(arm) + out,
			angular_velocity + _random_vector() * 9.0)


static func _random_vector() -> Vector3:
	return Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))


## 0..1 share of starting hit points left, and the core's own share.
func health_fraction() -> float:
	var left := 0.0
	var full := 0.0
	for part in parts:
		full += part.def.hp
		left += part.hp
	return left / full if full > 0.0 else 0.0


func core_fraction() -> float:
	return parts[_core].hp / parts[_core].def.hp


## Compact state for the network: transform, velocities, energy, shield, aim, part health.
## A single byte array: 47 bytes plus one per part, whose value is 0 only for a lost part.
func get_snapshot() -> Array:
	var data := PackedByteArray()
	data.resize(SNAPSHOT_HEADER + parts.size())
	var pos := global_position
	var rotation_now := global_transform.basis.get_rotation_quaternion()
	for i in 3:
		data.encode_float(i * 4, pos[i])
		data.encode_half(20 + i * 2, linear_velocity[i])
		data.encode_half(26 + i * 2, angular_velocity[i])
		data.encode_half(36 + i * 2, clampf(input.aim[i], -2000.0, 2000.0))
	var q := [rotation_now.x, rotation_now.y, rotation_now.z, rotation_now.w]
	for i in 4:
		data.encode_s16(12 + i * 2, roundi(clampf(q[i], -1.0, 1.0) * 32767.0))
	data.encode_half(32, energy)
	data.encode_half(34, shield)
	data.encode_s8(42, roundi(clampf(input.throttle, -1.0, 1.0) * 127.0))
	data.encode_s8(43, roundi(clampf(input.steer, -1.0, 1.0) * 127.0))
	data[44] = int(input.primary) | int(input.secondary) << 1 | int(input.boost) << 2 | int(boosting) << 3
	data.encode_u16(45, parts.size())
	for part in parts:
		if part.alive:
			data[SNAPSHOT_HEADER + part.index] = clampi(ceili(part.hp / part.def.hp * 255.0), 1, 255)
	return [data]


## Client only. `time` is the server time in seconds the snapshot was taken, `answered_tick` the
## tick of this player's prediction it belongs to. Malformed or outdated data is ignored.
func apply_snapshot(snapshot: Array, time: float, answered_tick := 0) -> void:
	if simulate or not is_finite(time) or snapshot.size() != 1 or not snapshot[0] is PackedByteArray:
		return
	var data: PackedByteArray = snapshot[0]
	if data.size() != SNAPSHOT_HEADER + parts.size() or data.decode_u16(45) != parts.size():
		return
	var frame := Frame.new()
	frame.time = time
	var aim := Vector3.ZERO
	for i in 3:
		frame.position[i] = data.decode_float(i * 4)
		frame.velocity[i] = data.decode_half(20 + i * 2)
		frame.spin[i] = data.decode_half(26 + i * 2)
		aim[i] = data.decode_half(36 + i * 2)
	var q := Quaternion(data.decode_s16(12), data.decode_s16(14), data.decode_s16(16), data.decode_s16(18))
	var new_energy := data.decode_half(32)
	var new_shield := data.decode_half(34)
	if not frame.position.is_finite() or frame.position.length() > 1e5 or not frame.velocity.is_finite() \
			or not frame.spin.is_finite() or not aim.is_finite() or q.length() < 1000.0 \
			or not is_finite(new_energy) or not is_finite(new_shield):
		return
	frame.rotation = q.normalized()

	var first := _frames.is_empty()
	var sample := time - _now()
	if not first:
		var behind := _frames[-1].time - time
		if behind >= 0.0 and behind < 1.0:
			return
		if behind >= 1.0 or absf(sample - _clock_offset) > 0.5:
			_frames.clear()
	if _frames.is_empty():
		_clock_offset = sample
	else:
		# Lean towards the fastest packets; late ones say little about the server clock.
		_clock_offset = lerpf(_clock_offset, sample, 0.5 if sample > _clock_offset else 0.02)
	_frames.append(frame)
	if _frames.size() > MAX_FRAMES:
		_frames.pop_front()

	var lost := PackedInt32Array()
	for part in parts:
		var level := data[SNAPSHOT_HEADER + part.index]
		if level == 0:
			lost.append(part.index)
		elif part.alive:
			part.hp = part.def.hp * level / 255.0
	if _frames.size() == 1 and not _is_predicted():
		_show_frame(frame.position, frame.rotation, frame.velocity, frame.spin)
	# Someone joining late should not see old losses fly off.
	_remove(lost, not first)
	if not alive:
		return
	energy = clampf(new_energy, 0.0, energy_max)
	shield = clampf(new_shield, 0.0, shield_max)
	if prediction != null:
		prediction.correct(frame, data[44] & 8, time * Engine.physics_ticks_per_second, answered_tick)
	if not _is_predicted():
		drive.boosting = data[44] & 8
	if prediction == null:
		input.throttle = clampf(data.decode_s8(42) / 127.0, -1.0, 1.0)
		input.steer = clampf(data.decode_s8(43) / 127.0, -1.0, 1.0)
		input.primary = data[44] & 1
		input.secondary = data[44] & 2
		input.boost = data[44] & 4
		input.aim = aim


static func _now() -> float:
	return Time.get_ticks_usec() / 1e6


## Places the puppet where it was at server time `time`.
func _show_time(time: float) -> void:
	while _frames.size() > 2 and _frames[1].time <= time:
		_frames.pop_front()
	var a := _frames[0]
	if _frames.size() == 1 or time <= a.time:
		_show_extrapolated(a, clampf(time - a.time, 0.0, MAX_EXTRAPOLATION))
		return
	var b := _frames[1]
	if time >= b.time:
		_show_extrapolated(b, minf(time - b.time, MAX_EXTRAPOLATION))
		return
	var span := b.time - a.time
	var t := (time - a.time) / span
	if a.position.distance_to(b.position) > 4.0 + 60.0 * span:
		_show_frame(b.position, b.rotation, b.velocity, b.spin)
		return
	var pos := a.position.lerp(b.position, t)
	if span < 0.25:
		var third := span / 3.0
		pos = a.position.bezier_interpolate(a.position + _origin_velocity(a) * third,
			b.position - _origin_velocity(b) * third, b.position, t)
	_show_frame(pos, a.rotation.slerp(b.rotation, t), a.velocity.lerp(b.velocity, t), a.spin.lerp(b.spin, t))


## Snapshots carry the speed of the centre of mass, but the position of the body's origin.
func _origin_velocity(frame: Frame) -> Vector3:
	return frame.velocity - frame.spin.cross(frame.rotation * center_of_mass)


func _show_extrapolated(frame: Frame, ahead: float) -> void:
	var turned := frame.rotation
	if ahead > 0.0 and frame.spin.length() > 0.01:
		turned = Quaternion(frame.spin.normalized(), frame.spin.length() * ahead) * turned
	_show_frame(frame.position + _origin_velocity(frame) * ahead, turned, frame.velocity, frame.spin)


func _show_frame(pos: Vector3, turned: Quaternion, velocity: Vector3, spin: Vector3) -> void:
	var pose := Transform3D(Basis(turned.normalized()), pos)
	if is_inside_tree():
		global_transform = pose
	else:
		transform = pose
	linear_velocity = velocity
	angular_velocity = spin
