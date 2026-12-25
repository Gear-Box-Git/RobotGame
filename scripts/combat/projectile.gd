class_name Projectile
extends Node3D
## A shell or rocket in flight. The server's copy (simulate = true) sweeps its path and
## explodes; a client's copy only flies until GameEvents.projectile_ended arrives.
## Trails and particles belong to Fx: look a projectile up with Projectile.active.get(proj_id).
## On clients the node may appear just after projectile_spawned was emitted, so look it up
## a frame later or poll `active`. The node stays valid during projectile_ended.

const LIFETIME := 5.0
## A direct hit takes this share of the catalog damage, the blast deals the rest.
const DIRECT_SHARE := 0.5
const LOCK_ANGLE := deg_to_rad(28.0)
const LOSE_ANGLE := deg_to_rad(75.0)
const LOCK_RANGE := 70.0

## Between looks of a mine for visitors, seconds.
const SENSE_STEP := 0.1

## Every projectile in flight on this machine.
static var active: Dictionary[int, Projectile] = {}
static var _next_id := 1
## Meshes and materials, shared by all projectiles.
static var _shared: Dictionary[String, Resource] = {}

var proj_id := 0
var owner_id := 0
var owner_team := 0
var fx: StringName
var velocity := Vector3.ZERO
var simulate := false
var gravity := 0.0
## Radians per second.
var homing := 0.0
var damage := 0.0
var blast_radius := 1.0
var impulse := 0.0

## Mines only, see PartCatalog. `landed` is true while one lies in wait.
var sense := 0.0
var arming := 0.0
var lasts := 0.0
var limit := 0
var landed := false
var launcher := -1

var _target: Robot
var _age := 0.0
var _done := false
var _query: PhysicsRayQueryParameters3D


## Server only: creates, registers and announces a projectile. `from` is the inner end of
## the barrel, so that something touching the muzzle is hit instead of skipped.
static func launch(shooter: Robot, stats: Dictionary, from: Vector3, muzzle: Vector3, vel: Vector3, part := -1) -> Projectile:
	var shell := _create(shooter, stats, _next_id, vel)
	_next_id += 1
	shell.simulate = true
	shell.launcher = part
	if shell.sense > 0.0:
		shell._make_room()
	shell._enter(shooter, muzzle)
	GameEvents.projectile_spawned.emit(shell.proj_id, shell.owner_id, shell.fx, muzzle, vel)
	shell._sweep(from, muzzle)
	return shell


## Client only: the visual copy.
static func fly_copy(shooter: Robot, stats: Dictionary, id: int, pos: Vector3, vel: Vector3) -> Projectile:
	if active.has(id):
		return active[id]
	var shell := _create(shooter, stats, id, vel)
	GameEvents.projectile_ended.connect(shell._on_ended)
	shell._enter(shooter, pos)
	return shell


## Removes everything in flight without explosions, for the start of a round.
static func clear_all() -> void:
	for shell: Projectile in active.values():
		shell._done = true
		shell.set_physics_process(false)
		shell.queue_free()
	active.clear()


static func _create(shooter: Robot, stats: Dictionary, id: int, vel: Vector3) -> Projectile:
	var shell := Projectile.new()
	shell.name = "Projectile_%d" % id
	shell.proj_id = id
	shell.owner_id = shooter.robot_id
	shell.owner_team = shooter.team
	shell.fx = stats.fx
	shell.velocity = vel
	shell.gravity = stats.get("gravity", 0.0)
	shell.homing = stats.get("homing", 0.0)
	shell.damage = stats.damage
	shell.blast_radius = stats.radius
	shell.impulse = stats.get("impulse", 0.0)
	shell.sense = stats.get("sense", 0.0)
	shell.arming = stats.get("arming", 0.0)
	shell.lasts = stats.get("lasts", 0.0)
	shell.limit = stats.get("limit", 0)
	shell.add_child(_model(shell.fx))
	return shell


## Seconds a shell needs to cover a flat distance.
static func flight_time(stats: Dictionary, distance: float) -> float:
	var speed: float = stats.speed
	if not stats.get("lob", false):
		return distance / speed
	var gravity: float = stats.gravity
	var angle := (PI - asin(clampf(gravity * distance / (speed * speed), 0.0, 1.0))) * 0.5
	return 2.0 * speed * sin(angle) / gravity


func _enter(shooter: Robot, pos: Vector3) -> void:
	_query = PhysicsRayQueryParameters3D.new()
	_query.collision_mask = Layers.WORLD | Layers.ROBOTS if simulate else Layers.WORLD
	_query.exclude = [shooter.get_rid()]
	# Something can drive over the shell between two ticks; that must count as a hit too.
	_query.hit_from_inside = true
	active[proj_id] = self
	shooter.get_parent().add_child(self)
	global_transform = Transform3D(_facing(), pos)
	reset_physics_interpolation()
	if homing > 0.0:
		_target = _find_target(shooter, pos)


func _exit_tree() -> void:
	if active.get(proj_id) == self:
		active.erase(proj_id)


func _physics_process(delta: float) -> void:
	if _done:
		return
	_age += delta
	if landed:
		_wait_for_visitors()
		return
	if homing > 0.0:
		_steer(delta)
	var from := global_position
	var to := from + velocity * delta + Vector3.DOWN * (0.5 * gravity * delta * delta)
	velocity.y -= gravity * delta
	if _sweep(from, to):
		return
	global_transform = Transform3D(_facing(), to)
	if _age > LIFETIME:
		if simulate:
			_explode(to, Vector3.UP)
		else:
			_done = true
			queue_free()


func _sweep(from: Vector3, to: Vector3) -> bool:
	_query.from = from
	_query.to = to
	var hit := get_world_3d().direct_space_state.intersect_ray(_query)
	if hit.is_empty():
		return false
	var normal: Vector3 = hit.normal
	if normal.is_zero_approx():
		normal = -velocity.normalized()
	var target := hit.collider as Robot
	if sense > 0.0 and target == null:
		_land(hit.position, normal)
		return true
	if not simulate:
		# Wait at the wall for the server's word; it normally arrives within a few frames.
		global_position = hit.position
		set_physics_process(false)
		get_tree().create_timer(0.5).timeout.connect(queue_free)
		return true
	if target and target.alive and not WeaponSystem.same_side(owner_id, owner_team, target):
		var index := target.part_from_shape(hit.shape)
		if index >= 0:
			target.apply_damage(index, damage * DIRECT_SHARE, owner_id, hit.position)
	_explode(hit.position, normal)
	return true


func _land(pos: Vector3, normal: Vector3) -> void:
	landed = true
	velocity = Vector3.ZERO
	_age = 0.0
	# A mine flies and lies with its top forward, so it now looks away from the ground.
	global_transform = Transform3D(Basis.looking_at(normal, Vector3.RIGHT if absf(normal.x) < 0.9 else Vector3.UP), pos + normal * 0.06)
	reset_physics_interpolation()


func _wait_for_visitors() -> void:
	if not simulate:
		if _age > lasts + 2.0:
			_on_ended(proj_id, global_position, Vector3.ZERO) # The server's word got lost.
		return
	if _age < arming or fmod(_age, SENSE_STEP) >= get_physics_process_delta_time():
		return
	var up := -global_basis.z
	if _age > lasts:
		_explode(global_position, up)
		return
	for system in WeaponSystem.active:
		var visitor := system.robot
		if visitor.simulate and visitor.alive and visitor.get_world_3d() == get_world_3d() \
				and not WeaponSystem.same_side(owner_id, owner_team, visitor) and system.is_near(global_position, sense):
			_explode(global_position, up)
			return


## The oldest mine of the same launcher goes off when there would be too many.
func _make_room() -> void:
	var mine: Projectile = null
	var count := 0
	for other: Projectile in active.values():
		if other.sense > 0.0 and other.owner_id == owner_id and other.launcher == launcher and not other._done:
			count += 1
			if mine == null or other.proj_id < mine.proj_id:
				mine = other
	if count >= limit and mine != null:
		mine._explode(mine.global_position, -mine.global_basis.z)


func _explode(pos: Vector3, normal: Vector3) -> void:
	_done = true
	global_position = pos
	# Blast from just outside the surface, or the surface itself would shadow everything.
	WeaponSystem.blast(get_world_3d(), pos + normal * 0.1, blast_radius, damage * (1.0 if landed else 1.0 - DIRECT_SHARE),
		impulse, owner_id, owner_team)
	GameEvents.projectile_ended.emit(proj_id, pos, normal)
	GameEvents.explosion.emit(pos, blast_radius, fx)
	queue_free()


func _on_ended(id: int, pos: Vector3, _normal: Vector3) -> void:
	if id == proj_id and not _done:
		_done = true
		global_position = pos
		queue_free()


## Enemy nearest to the line of flight. Clients run the same search, so their copies curve alike.
func _find_target(shooter: Robot, pos: Vector3) -> Robot:
	var best: Robot = null
	var best_angle := LOCK_ANGLE
	for other in WeaponSystem.active:
		var candidate := other.robot
		if candidate == shooter or not candidate.alive or candidate.get_world_3d() != get_world_3d() \
				or WeaponSystem.same_side(owner_id, owner_team, candidate):
			continue
		var offset := candidate.core_position() - pos
		var angle := offset.angle_to(velocity)
		if angle < best_angle and offset.length() < LOCK_RANGE:
			best = candidate
			best_angle = angle
	return best


func _steer(delta: float) -> void:
	if not is_instance_valid(_target) or not _target.is_inside_tree() or not _target.alive:
		_target = null
		return
	var wanted := _target.core_position() - global_position
	var angle := velocity.angle_to(wanted)
	if angle > LOSE_ANGLE:
		_target = null
	elif angle > 0.001:
		var axis := velocity.cross(wanted).normalized()
		velocity = velocity.rotated(axis, minf(angle, homing * delta))


func _facing() -> Basis:
	if velocity.length_squared() < 0.001:
		return Basis.IDENTITY
	var direction := velocity.normalized()
	return Basis.looking_at(direction, Vector3.RIGHT if absf(direction.y) > 0.99 else Vector3.UP)


static func _model(kind: StringName) -> Node3D:
	var root := Node3D.new()
	if kind == &"plasma":
		_piece(root, _cylinder(0.07, 0.07, 0.3), Color("9a6bff"), Vector3.ZERO, 6.0)
		_piece(root, _cylinder(0.0, 0.07, 0.12), Color("e0d0ff"), Vector3(0, 0, -0.21), 6.0)
	elif kind == &"mortar":
		_piece(root, _cylinder(0.15, 0.15, 0.2), Color("3d4238"), Vector3.ZERO)
		_piece(root, _cylinder(0.05, 0.15, 0.14), Color("5b6350"), Vector3(0, 0, -0.17))
		_piece(root, _cylinder(0.155, 0.155, 0.04), Color("f2b632"), Vector3(0, 0, -0.02))
		_piece(root, _cylinder(0.15, 0.06, 0.12), Color("2b2f36"), Vector3(0, 0, 0.16))
		_piece(root, _cylinder(0.05, 0.05, 0.04), Color("ff8a3a"), Vector3(0, 0, 0.24), 4.0)
	elif kind == &"mine":
		_piece(root, _cylinder(0.17, 0.24, 0.1), Color("3a3f47"), Vector3.ZERO)
		_piece(root, _cylinder(0.245, 0.245, 0.03), Color("f2b632"), Vector3(0, 0, 0.03))
		_piece(root, _cylinder(0.05, 0.07, 0.06), Color("ff1808"), Vector3(0, 0, -0.07), 1.5)
	elif kind == &"rocket":
		_piece(root, _cylinder(0.075, 0.075, 0.42), Color("d8dade"), Vector3.ZERO)
		_piece(root, _cylinder(0.0, 0.075, 0.18), Color("d9472b"), Vector3(0, 0, -0.3))
		_piece(root, _cylinder(0.078, 0.078, 0.05), Color("f2b632"), Vector3(0, 0, -0.12))
		for i in 4:
			var fin := _piece(root, _box(Vector3(0.012, 0.13, 0.14)), Color("2b2f36"), Vector3.ZERO)
			var turn := Basis(Vector3.BACK, PI / 4.0 + i * PI / 2.0)
			fin.transform = Transform3D(turn, turn.y * 0.12 + Vector3(0, 0, 0.16))
		_piece(root, _cylinder(0.06, 0.03, 0.12), Color("ffb050"), Vector3(0, 0, 0.27), 5.0)
	else:
		_piece(root, _cylinder(0.1, 0.1, 0.2), Color("b98a3c"), Vector3(0, 0, 0.06))
		_piece(root, _cylinder(0.03, 0.1, 0.2), Color("4a4e57"), Vector3(0, 0, -0.14))
		_piece(root, _cylinder(0.085, 0.085, 0.03), Color("ff8a3a"), Vector3(0, 0, 0.17), 4.0)
	return root


static func _piece(root: Node3D, mesh: Mesh, color: Color, pos: Vector3, glow := 0.0) -> MeshInstance3D:
	var key := "%s%s" % [color.to_html(), glow]
	if not _shared.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.metallic = 0.5
		material.roughness = 0.4
		if glow > 0.0:
			material.emission_enabled = true
			material.emission = color
			material.emission_energy_multiplier = glow
		_shared[key] = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _shared[key]
	if mesh is CylinderMesh:
		node.rotation.x = -PI / 2.0 # The mesh's top end points forward.
	node.position = pos
	if glow > 0.0:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)
	return node


static func _cylinder(top: float, bottom: float, height: float) -> CylinderMesh:
	var key := "c%s,%s,%s" % [top, bottom, height]
	if not _shared.has(key):
		var mesh := CylinderMesh.new()
		mesh.top_radius = top
		mesh.bottom_radius = bottom
		mesh.height = height
		mesh.radial_segments = 16
		mesh.rings = 1
		_shared[key] = mesh
	return _shared[key]


static func _box(size: Vector3) -> BoxMesh:
	var key := "b%s" % size
	if not _shared.has(key):
		var mesh := BoxMesh.new()
		mesh.size = size
		_shared[key] = mesh
	return _shared[key]
