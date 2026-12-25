extends Node
## Autoload `Fx`: turns GameEvents into particles, tracers, scorch marks and camera shake.
## Everything is pooled and lives under this node, so changing scenes cannot leak or
## leave dangling effects. Effects only listen; they never touch the simulation.

const MAX_LIGHTS := 5
const MAX_FLIGHTS := 48
const MAX_STREAMS := 8
const MAX_THRUSTERS := 24
const SIGHT := 140.0
const WARM_UP_PARTS := 5
const PLASMA := Color(0.9, 0.55, 1.8, 0.95)
const LASER := Color(1.0, 0.13, 0.3)
const SHIELD := Color(0.25, 0.65, 1.0)
const REPAIR := Color(0.3, 1.0, 0.45)

## Camera shake strength, 0..1. The match camera reads and decays it.
var shake := 0.0
## False in headless runs: only the shake and the robot lookup work there.
var enabled := DisplayServer.get_name() != "headless"


class Flight:
	extends RefCounted
	var fx: StringName
	var position := Vector3.ZERO
	var velocity := Vector3.ZERO
	var gravity := 0.0
	var age := 0.0
	var smoke: FxEmitters.Slot


class Stream:
	extends RefCounted
	var emitter: FxEmitters.Slot
	var node: Variant
	var until := 0.0
	var spot := Transform3D.IDENTITY


class Thruster:
	extends RefCounted
	var node: Variant
	var emitter: FxEmitters.Slot
	var power := 0.0


class Tracker:
	extends RefCounted
	var robot: Variant
	var muzzles: Dictionary[int, Node3D] = {}
	var dust: FxEmitters.Slot
	var smoke: FxEmitters.Slot
	var last_position := Vector3.INF
	var smoke_until := 0.0


class Flash:
	extends RefCounted
	var light: OmniLight3D
	var energy := 0.0
	var age := 1.0
	var life := 0.0


var _root: Node3D
var _particles: FxEmitters
var _beams: FxBatch
var _glows: FxBatch
var _rings: FxBatch
var _scorches: FxBatch
var _bubbles: FxBatch
var _flashes: Array[Flash] = []
var _flights: Dictionary[int, Flight] = {}
var _projectiles: Dictionary[int, Node3D] = {}
var _streams: Dictionary = {}
var _thrusters: Dictionary[int, Thruster] = {}
var _robots: Dictionary[int, Tracker] = {}
## Blasts still to come: [time, position, radius].
var _pending: Array[Array] = []
var _recent: Dictionary = {}
var _clock := 0.0
var _poll := 0.0
var _scene: Node
## Part of the warm-up to draw in this frame, or -1.
var _warm_part := -1
var _local_robot: Variant
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	GameEvents.explosion.connect(_on_explosion)
	GameEvents.robot_destroyed.connect(_on_robot_destroyed)
	GameEvents.hit.connect(_on_hit)
	GameEvents.local_robot_changed.connect(func(node: Node3D) -> void: _local_robot = node)
	if enabled:
		start()


## Builds the pools and starts listening. Runs by itself unless headless.
func start() -> void:
	enabled = true
	if _particles != null:
		return
	process_priority = 100
	_root = Node3D.new()
	_root.name = "Effects"
	_root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_root)
	_particles = FxEmitters.new()
	_root.add_child(_particles)
	_beams = _batch(FxBatch.beam_mesh(), FxBatch.BEAM_SHADER, 160)
	_glows = _batch(FxBatch.glow_mesh(), FxBatch.GLOW_SHADER, 96)
	_rings = _batch(FxBatch.flat_mesh(), FxBatch.RING_SHADER, 16)
	_scorches = _batch(FxBatch.flat_mesh(), FxBatch.SCORCH_SHADER, 56, 0.75)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.09
	(_scorches.material_override as ShaderMaterial).set_shader_parameter(&"soot", _noise_texture(noise))
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 40
	ball.rings = 20
	_bubbles = _batch(ball, FxBatch.BUBBLE_SHADER, 12)
	for i in MAX_LIGHTS:
		var flash := Flash.new()
		flash.light = OmniLight3D.new()
		flash.light.visible = false
		flash.light.shadow_enabled = false
		flash.light.omni_attenuation = 1.4
		_root.add_child(flash.light)
		_flashes.append(flash)
	GameEvents.shot.connect(_on_shot)
	GameEvents.projectile_spawned.connect(_on_projectile_spawned)
	GameEvents.projectile_ended.connect(_on_projectile_ended)
	GameEvents.weapon_action.connect(_on_weapon_action)
	GameEvents.parts_destroyed.connect(_on_parts_destroyed)
	GameEvents.arena_event.connect(_on_arena_event)
	Settings.changed.connect(_apply_quality)
	_apply_quality()


func _apply_quality() -> void:
	_particles.set_share(Quality.get_value("particles"))


func _batch(shape: Mesh, code: String, count: int, hold := 0.0) -> FxBatch:
	var batch := FxBatch.new(shape, code, count, hold)
	_root.add_child(batch)
	return batch


static func _noise_texture(noise: FastNoiseLite) -> ImageTexture:
	var image := noise.get_seamless_image(64, 64)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


# Lookup -----------------------------------------------------------------------

func _on_node_added(node: Node) -> void:
	if node is Robot:
		var tracker := Tracker.new()
		tracker.robot = node
		_robots[(node as Robot).robot_id] = tracker
	elif node is Node3D and node.get_script() != null and &"proj_id" in node:
		# The id may be filled in just after the node is added.
		_register_projectile.call_deferred(node)


func _register_projectile(node: Variant) -> void:
	if is_instance_valid(node):
		_projectiles[node.get(&"proj_id")] = node


## The robot with this id, or null if it is unknown or gone.
func robot(id: int) -> Robot:
	var tracker: Tracker = _robots.get(id)
	if tracker == null:
		return null
	if not is_instance_valid(tracker.robot):
		_drop_tracker(id, tracker)
		return null
	var found: Robot = tracker.robot
	return found if found.is_inside_tree() else null


## Where a part is, or would be had it not broken off. Vector3.INF if unknown.
func part_position(robot_id: int, part_index: int) -> Vector3:
	var owner_robot := robot(robot_id)
	if owner_robot == null:
		return Vector3.INF
	var at := owner_robot.global_transform
	if part_index < 0 or part_index >= owner_robot.parts.size():
		return at.origin
	return at * owner_robot.parts[part_index].placement.transform().origin


func _muzzle(robot_id: int, part_index: int) -> Node3D:
	var owner_robot := robot(robot_id)
	if owner_robot == null or part_index < 0 or part_index >= owner_robot.parts.size():
		return null
	var tracker := _robots[robot_id]
	if not tracker.muzzles.has(part_index) or not is_instance_valid(tracker.muzzles[part_index]):
		var visual: Variant = owner_robot.parts[part_index].visual
		if not is_instance_valid(visual):
			return null
		var node := (visual as Node3D).find_child("Muzzle", true, false) as Node3D
		if node == null:
			return null
		tracker.muzzles[part_index] = node
	var found: Node3D = tracker.muzzles[part_index]
	return found if found.is_inside_tree() else null


func _eye() -> Vector3:
	var viewport := get_viewport()
	var camera := viewport.get_camera_3d() if viewport != null else null
	return camera.global_position if camera != null else Vector3.INF


func _seen(pos: Vector3) -> bool:
	if not pos.is_finite():
		return false
	var eye := _eye()
	return not eye.is_finite() or eye.distance_squared_to(pos) < SIGHT * SIGHT


## True at most once per `gap` seconds for each key.
func _spaced(key: Variant, gap: float) -> bool:
	if _clock - float(_recent.get(key, -INF)) < gap:
		return false
	if _recent.size() > 512:
		_recent.clear()
	_recent[key] = _clock
	return true


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var world := get_viewport().find_world_3d()
	if world == null or world.direct_space_state == null:
		return {}
	return world.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD))


# Building blocks --------------------------------------------------------------

## Adds camera shake, fading out with distance until `reach`.
func add_shake(pos: Vector3, strength: float, reach: float) -> void:
	var eye := _eye()
	if not eye.is_finite() or not pos.is_finite():
		return
	var near := clampf(1.0 - eye.distance_to(pos) / reach, 0.0, 1.0)
	shake = clampf(shake + strength * near * near, 0.0, 1.0)


func _glow(pos: Vector3, size: float, color: Color, life: float, star := 0.0, growth := 0.0) -> void:
	_glows.add(Transform3D(Basis.from_scale(Vector3.ONE * size), pos), color,
		Color(_rng.randf() * TAU, star, 0, 0), life, Vector3.ZERO, growth)


func _ring(pos: Vector3, normal: Vector3, radius: float, color: Color, life: float, thickness := 0.35) -> void:
	var basis := _upright(normal).scaled(Vector3.ONE * radius * 0.25)
	# Growth is per second and eases out, ending at `radius`.
	_rings.add(Transform3D(basis, pos), color, Color(thickness, 0, 0, 0), life, Vector3.ZERO, 3.0 / life)


func _light(pos: Vector3, color: Color, energy: float, reach: float, life: float) -> void:
	var weakest := _flashes[0]
	for flash: Flash in _flashes.slice(0, Quality.get_value("lights")):
		if flash.energy * (1.0 - flash.age / maxf(flash.life, 0.001)) < weakest.energy * (1.0 - weakest.age / maxf(weakest.life, 0.001)):
			weakest = flash
	if weakest.age < weakest.life and weakest.energy * (1.0 - weakest.age / weakest.life) > energy:
		return
	weakest.energy = energy
	weakest.age = 0.0
	weakest.life = life
	weakest.light.position = pos
	weakest.light.light_color = color
	weakest.light.light_energy = energy
	weakest.light.omni_range = reach
	weakest.light.visible = true


static func _upright(normal: Vector3) -> Basis:
	var y := normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	var x := (Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.BACK).cross(y).normalized()
	return Basis(x, y, x.cross(y))


## Burns the static surface below or beside `pos`. Moving platforms are left alone.
func _scorch(pos: Vector3, normal: Vector3, size: float, reach: float) -> bool:
	var into := -normal.normalized() if normal.length_squared() > 0.01 else Vector3.DOWN
	var found := _ray(pos - into * 0.3, pos + into * reach)
	if found.is_empty() and into != Vector3.DOWN:
		found = _ray(pos + Vector3.UP * 0.3, pos + Vector3.DOWN * reach)
	if found.is_empty() or not found.collider is StaticBody3D or found.collider is AnimatableBody3D:
		return false
	var up: Vector3 = found.normal
	var basis := _upright(up).rotated(up, _rng.randf() * TAU).scaled(Vector3.ONE * size)
	# Small differing heights keep overlapping marks from flickering.
	var spot: Vector3 = found.position + up * _rng.randf_range(0.012, 0.03)
	_scorches.add(Transform3D(basis, spot), Color(0, 0, 0, 1), Color(_rng.randf(), 0, 0, 0), 26.0)
	if size > 0.6:
		# The same shape once more, only glowing, cooling within two seconds.
		_glows.add(Transform3D(Basis.from_scale(Vector3.ONE * size * 0.7), spot), Color(1.0, 0.3, 0.05, 0.5), Color(0, 0, 0, 0), 1.2)
	return true


# Frame ------------------------------------------------------------------------

func _process(delta: float) -> void:
	_clock += delta
	if not enabled:
		return
	var scene := get_tree().current_scene
	if scene != _scene:
		_scene = scene
		clear()
	_particles.step(delta)
	for batch: FxBatch in [_beams, _glows, _rings, _scorches, _bubbles]:
		batch.step(delta)
	if _warm_part >= 0 and get_viewport().get_camera_3d() != null:
		_warm_up(_warm_part)
	_warm_part = -1
	_update_flashes(delta)
	_update_flights(delta)
	_update_streams()
	_update_thrusters(delta)
	while not _pending.is_empty() and float(_pending[0][0]) <= _clock:
		var blast: Array = _pending.pop_front()
		_blast(blast[1], blast[2])
	_poll += delta
	if _poll >= 0.1:
		_update_robots(_poll)
		_poll = 0.0
	for batch: FxBatch in [_beams, _glows, _rings, _scorches, _bubbles]:
		batch.show_live()


## Drops every running effect. Runs by itself when the scene changes.
func clear() -> void:
	shake = 0.0
	_pending.clear()
	_recent.clear()
	_streams.clear()
	_thrusters.clear()
	_flights.clear()
	for id: int in _projectiles.keys():
		if not is_instance_valid(_projectiles[id]):
			_projectiles.erase(id)
	for id: int in _robots.keys():
		var tracker := _robots[id]
		tracker.dust = null
		tracker.smoke = null
		if not is_instance_valid(tracker.robot):
			_robots.erase(id)
	if _particles == null:
		return
	_particles.clear()
	for batch: FxBatch in [_beams, _glows, _rings, _scorches, _bubbles]:
		batch.clear()
	for flash in _flashes:
		flash.age = flash.life
		flash.light.visible = false


## Draws invisible-sized copies of everything before the fight, because compiling a shader at the
## first explosion would show as a hitch. Call once a frame for each `part` of WARM_UP_PARTS, since
## everything at once takes seconds.
func warm_up(part: int) -> void:
	_warm_part = part


func _warm_up(part: int) -> void:
	var camera := get_viewport().get_camera_3d()
	var pos := camera.global_position - camera.global_basis.z * 4.0
	for kind in range(part, FxEmitters.CAPS.size(), WARM_UP_PARTS):
		if kind < FxEmitters.FLAME:
			_particles.burst(kind, pos, Vector3.UP, 0.002, Color.WHITE, 0.0)
		else:
			_particles.release(_particles.hold(kind, Transform3D(Basis.IDENTITY, pos), 0.002))
	var tiny := Transform3D(Basis.from_scale(Vector3.ONE * 0.002), pos)
	var batches: Array[FxBatch] = [_beams, _glows, _rings, _scorches, _bubbles]
	for i in range(part, batches.size(), WARM_UP_PARTS):
		batches[i].add(tiny, Color(1, 1, 1, 0.02), Color(0.001, 0, 0, 0), 0.0)
	if part == WARM_UP_PARTS - 1:
		_light(pos, Color.WHITE, 0.01, 0.1, 0.05)


func _update_flashes(delta: float) -> void:
	for flash in _flashes:
		if not flash.light.visible:
			continue
		flash.age += delta
		if flash.age >= flash.life:
			flash.light.visible = false
			continue
		var left := 1.0 - flash.age / flash.life
		flash.light.light_energy = flash.energy * left * left


func _update_flights(delta: float) -> void:
	for id: int in _flights.keys():
		var flight := _flights[id]
		flight.age += delta
		var node: Variant = _projectiles.get(id)
		if is_instance_valid(node) and (node as Node3D).is_inside_tree() and not (node as Node3D).is_queued_for_deletion():
			var body: Node3D = node
			var pos := body.get_global_transform_interpolated().origin
			var velocity: Variant = body.get(&"velocity")
			if velocity is Vector3:
				flight.velocity = velocity
			flight.position = pos
			if body.get(&"landed"):
				_end_flight_keep_node(id) # A mine lying in wait has no trail.
				continue
		else:
			flight.velocity.y -= flight.gravity * delta
			flight.position += flight.velocity * delta
		if flight.age > 8.0 or not flight.position.is_finite():
			_end_flight(id)
			continue
		Sfx.move_projectile(id, flight.position)
		var heading := flight.velocity.normalized()
		if flight.smoke != null:
			flight.smoke.node.position = flight.position - heading * 0.25
		if flight.fx == &"rocket":
			_beams.add_beam(flight.position - heading * 1.7, flight.position - heading * 0.1, 0.17, Color(1.6, 0.7, 0.2, 1.0), 0.0, 1.0)
			_glow(flight.position - heading * 0.3, _rng.randf_range(0.42, 0.62), Color(1.5, 0.75, 0.25, 0.9), 0.0)
		elif flight.fx == &"plasma":
			_beams.add_beam(flight.position - heading * minf(1.3, flight.age * 40.0), flight.position, 0.16, PLASMA, 0.0, 1.0)
			_glow(flight.position, 0.5, PLASMA, 0.0)
		else:
			_beams.add_beam(flight.position - heading * minf(3.2, flight.age * 55.0), flight.position, 0.12, Color(1.6, 0.95, 0.35, 0.95), 0.0, 1.0)
			_glow(flight.position, 0.42, Color(1.5, 1.0, 0.45, 0.9), 0.0)


func _end_flight(id: int) -> void:
	var flight: Flight = _flights.get(id)
	if flight != null:
		_particles.release(flight.smoke)
		_flights.erase(id)
	_projectiles.erase(id)


func _update_streams() -> void:
	for key: Variant in _streams.keys():
		var stream: Stream = _streams[key]
		if _clock > stream.until:
			_particles.release(stream.emitter)
			_streams.erase(key)
			continue
		if is_instance_valid(stream.node) and (stream.node as Node3D).is_inside_tree():
			stream.spot = (stream.node as Node3D).get_global_transform_interpolated().orthonormalized()
		stream.emitter.node.transform = stream.spot
		var forward := -stream.spot.basis.z
		_glow(stream.spot.origin + forward * 0.15, _rng.randf_range(0.25, 0.38), Color(0.6, 0.8, 1.6, 0.8), 0.0)
		_glow(stream.spot.origin + forward * 3.2, _rng.randf_range(1.8, 2.5), Color(1.0, 0.4, 0.08, 0.28), 0.0)


## Shows or hides the exhaust of a thruster part (its PartVisuals node, whose +Y is the
## nozzle). Cheap to call every frame; stops by itself when the node is freed.
func set_thruster(robot_part: Node3D, active: bool) -> void:
	if not is_instance_valid(robot_part):
		return
	var key := robot_part.get_instance_id()
	var thruster: Thruster = _thrusters.get(key)
	if thruster == null:
		if not active or not robot_part.is_visible_in_tree() or _thrusters.size() >= MAX_THRUSTERS:
			return
		thruster = Thruster.new()
		thruster.node = robot_part
		_thrusters[key] = thruster
		if enabled:
			thruster.emitter = _particles.hold(FxEmitters.EXHAUST, _nozzle(robot_part))
	elif not active:
		_stop_thruster(key)
		return
	else:
		return
	Sfx.set_thruster(key, robot_part, true)


func _stop_thruster(key: int) -> void:
	var thruster := _thrusters[key]
	if _particles != null:
		_particles.release(thruster.emitter)
	_thrusters.erase(key)
	Sfx.stop_loop([key, &"thruster"])


static func _nozzle(part: Node3D) -> Transform3D:
	var at := part.get_global_transform_interpolated().orthonormalized()
	return Transform3D(FxEmitters.aim(at.basis.y), at.origin + at.basis.y * 0.26)


func _update_thrusters(delta: float) -> void:
	for key: int in _thrusters.keys():
		var thruster := _thrusters[key]
		if not is_instance_valid(thruster.node) or not (thruster.node as Node3D).is_visible_in_tree():
			_stop_thruster(key)
			continue
		var at := _nozzle(thruster.node)
		thruster.power = minf(thruster.power + delta * 9.0, 1.0)
		if thruster.emitter != null:
			thruster.emitter.node.transform = at
		var out := -at.basis.z
		var length := thruster.power * _rng.randf_range(1.1, 1.5)
		# Tapers toward the tip, so the beam is laid from the tip back to the nozzle.
		_beams.add_beam(at.origin + out * length, at.origin - out * 0.05, 0.24, Color(0.5, 0.75, 1.8, 0.95), 0.0, 1.0)
		_glow(at.origin + out * 0.12, _rng.randf_range(0.4, 0.52), Color(0.7, 0.85, 1.6, 0.8), 0.0)


func _drop_tracker(id: int, tracker: Tracker) -> void:
	if _particles != null:
		_particles.release(tracker.dust)
		_particles.release(tracker.smoke)
	_robots.erase(id)


## Dust from fast wheels and smoke from badly damaged robots.
func _update_robots(delta: float) -> void:
	for id: int in _robots.keys():
		var tracker := _robots[id]
		if not is_instance_valid(tracker.robot):
			_drop_tracker(id, tracker)
			continue
		var body: Robot = tracker.robot
		if not body.is_inside_tree():
			continue
		var pos := body.global_position
		var velocity := (pos - tracker.last_position) / delta if tracker.last_position.is_finite() else Vector3.ZERO
		tracker.last_position = pos
		var pace := Vector2(velocity.x, velocity.z).length()
		var ground := {}
		if body.alive and pace > 4.5 and pace < 60.0 and absf(velocity.y) < 4.0 and _seen(pos):
			ground = _ray(pos + Vector3.UP * 0.2, pos + Vector3.DOWN * 1.2)
		if ground.is_empty():
			_particles.release(tracker.dust)
			tracker.dust = null
		else:
			var at := Transform3D(FxEmitters.aim(Vector3.UP * 0.8 - velocity.normalized()), ground.position as Vector3 + Vector3.UP * 0.1)
			if tracker.dust == null:
				tracker.dust = _particles.hold(FxEmitters.WHEEL_DUST, at)
			else:
				tracker.dust.node.transform = at
		var burning := body.alive and (body.health_fraction() < 0.4 or body.core_fraction() < 0.4)
		if burning or tracker.smoke_until > _clock:
			var top := Transform3D(FxEmitters.aim(Vector3.UP), body.core_position() + Vector3.UP * 0.3)
			if tracker.smoke == null:
				tracker.smoke = _particles.hold(FxEmitters.PLUME, top)
			else:
				tracker.smoke.node.transform = top
		elif tracker.smoke != null:
			_particles.release(tracker.smoke)
			tracker.smoke = null


# Events -----------------------------------------------------------------------

func _on_shot(robot_id: int, part_index: int, fx: StringName, from: Vector3, to: Vector3) -> void:
	if not (_seen(from) or _seen(to)) or not from.is_finite() or not to.is_finite():
		return
	var muzzle := _muzzle(robot_id, part_index)
	if muzzle != null:
		# Clients draw robots slightly in the past; start where the barrel is on screen.
		var tip := muzzle.get_global_transform_interpolated().origin
		if tip.distance_squared_to(from) < 9.0:
			from = tip
	var aim := (to - from).normalized()
	var first := _spaced([robot_id, part_index, fx], 0.03)
	match fx:
		&"flame":
			_flame(robot_id, part_index, muzzle, from, aim)
			return
		&"arc":
			_arc(from, to)
			if first:
				_glow(from, 0.8, Color(0.6, 0.85, 1.8, 1.0), 0.12, 1.0)
				_light(from, Color(0.55, 0.75, 1.0), 3.0, 7.0, 0.14)
			return
		&"rail":
			_beams.add_beam(from, to, 0.2, Color(0.5, 1.1, 1.7, 1.0), 0.16)
			_beams.add_beam(from, to, 0.07, Color(1.6, 1.8, 2.0, 1.0), 0.45)
			_glow(from + aim * 0.2, 1.5, Color(0.7, 1.2, 1.8, 1.0), 0.12, 1.0)
			_glow(to, 1.3, Color(0.7, 1.2, 1.8, 1.0), 0.2, 0.6)
			_light(from + aim * 0.5, Color(0.5, 0.8, 1.0), 6.0, 10.0, 0.16)
			_particles.burst(FxEmitters.SPARK_BIG, to, -aim, 1.0, Color(0.6, 0.9, 1.4), 1.0)
			add_shake(from, 0.14, 14.0)
			_scorch_line(from, to, aim, 0.3)
			return
		&"laser":
			_beams.add_beam(from, to, 0.13, Color(LASER, 1.0) * 1.6, 0.2)
			_glow(from, 0.5, Color(LASER * 1.6, 1.0), 0.09, 0.6)
			_glow(to, 0.7, Color(LASER * 1.8, 1.0), 0.16, 0.4)
			_light(to, LASER, 2.5, 5.0, 0.14)
			_particles.burst(FxEmitters.SPARK, to, -aim, 0.8, Color(1.0, 0.45, 0.6), 0.8)
			_scorch_line(from, to, aim, 0.16)
			return
		&"pellet":
			if first:
				_glow(from + aim * 0.25, 1.15, Color(1.7, 1.1, 0.4, 1.0), 0.07, 1.0)
				_glow(from + aim * 0.5, 0.75, Color(1.6, 0.7, 0.2, 0.9), 0.1)
				_light(from + aim * 0.5, Color(1.0, 0.7, 0.35), 4.0, 8.0, 0.09)
				_particles.burst(FxEmitters.SPARK, from, aim, 0.8, Color(1, 0.9, 0.7), 1.2)
			_tracer(from, to, aim, 0.06, Color(1.5, 0.85, 0.35, 0.9), 150.0, 2.5)
		_:
			if first:
				_glow(from + aim * 0.2, _rng.randf_range(0.5, 0.72), Color(1.7, 1.15, 0.45, 1.0), 0.05, 1.0)
				_light(from + aim * 0.3, Color(1.0, 0.75, 0.4), 1.6, 5.0, 0.05)
			_tracer(from, to, aim, 0.075, Color(1.6, 1.05, 0.4, 1.0), 190.0, 5.0)
	if _spaced([robot_id, part_index, &"dust"], 0.07):
		_scorch_line(from, to, aim, 0.13)


## A crooked spark from one point to another.
func _arc(from: Vector3, to: Vector3) -> void:
	var steps := clampi(int(from.distance_to(to) / 0.6), 2, 9)
	var last := from
	for i in range(1, steps + 1):
		var next := from.lerp(to, float(i) / steps)
		if i < steps:
			next += Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 0.22
		_beams.add_beam(last, next, 0.1, Color(0.6, 0.95, 1.9, 1.0), 0.13)
		last = next
	_glow(to, 0.6, Color(0.6, 0.85, 1.8, 1.0), 0.12, 0.8)
	_particles.burst(FxEmitters.SPARK, to, Vector3.UP, 0.6, Color(0.6, 0.8, 1.6), 0.6)


## A bright streak that flies from the muzzle and stops at the target.
func _tracer(from: Vector3, to: Vector3, aim: Vector3, width: float, color: Color, speed: float, length: float) -> void:
	var distance := from.distance_to(to)
	var streak := minf(length, distance * 0.7)
	if distance > 0.3:
		_beams.add_beam(from, from + aim * streak, width, color, maxf((distance - streak) / speed, 0.03), 1.0, aim * speed)


## Dust and a small mark where a shot ends on the arena rather than on a robot.
func _scorch_line(from: Vector3, to: Vector3, aim: Vector3, size: float) -> void:
	if from.distance_squared_to(to) < 0.25:
		return
	var found := _ray(to - aim * 0.4, to + aim * 0.4)
	if found.is_empty():
		return
	var normal: Vector3 = found.normal
	_particles.burst(FxEmitters.SPARK, found.position, normal + aim.bounce(normal) * 0.7, 0.7, Color(1, 0.85, 0.65))
	if _spaced(&"shot dust", 0.05):
		_particles.burst(FxEmitters.DUST, found.position, normal, 0.45, Color.WHITE, 0.7)
	_scorch(found.position, normal, size, 0.4)


func _flame(robot_id: int, part_index: int, muzzle: Node3D, from: Vector3, aim: Vector3) -> void:
	var key := [robot_id, part_index]
	var stream: Stream = _streams.get(key)
	if stream == null:
		if _streams.size() >= MAX_STREAMS:
			return
		var emitter := _particles.hold(FxEmitters.FLAME, Transform3D(FxEmitters.aim(aim), from))
		if emitter == null:
			return
		stream = Stream.new()
		stream.emitter = emitter
		_streams[key] = stream
	stream.node = muzzle
	stream.until = _clock + 0.2
	stream.spot = Transform3D(FxEmitters.aim(aim), from)
	if _spaced([robot_id, part_index, &"light"], 0.12):
		_light(from + aim * 2.5, Color(1.0, 0.5, 0.15), _rng.randf_range(1.6, 2.4), 7.0, 0.3)


func _on_projectile_spawned(proj_id: int, _owner_id: int, fx: StringName, pos: Vector3, vel: Vector3) -> void:
	if not pos.is_finite() or not vel.is_finite():
		return
	_end_flight_keep_node(proj_id)
	if _flights.size() >= MAX_FLIGHTS:
		return
	var flight := Flight.new()
	flight.fx = fx
	flight.position = pos
	flight.velocity = vel
	for def in PartCatalog.all():
		if def.stats.get("fx") == fx:
			flight.gravity = def.stats.get("gravity", 0.0)
	_flights[proj_id] = flight
	var aim := vel.normalized()
	if fx == &"rocket":
		flight.smoke = _particles.hold(FxEmitters.TRAIL, Transform3D(Basis.IDENTITY, pos))
		_particles.burst(FxEmitters.STEAM, pos, -aim, 0.8, Color(0.75, 0.72, 0.7), 0.6)
		_glow(pos, 0.9, Color(1.6, 0.8, 0.3, 1.0), 0.1, 0.7)
		_light(pos, Color(1.0, 0.65, 0.3), 3.0, 7.0, 0.14)
	elif fx == &"plasma":
		_glow(pos + aim * 0.2, 0.9, PLASMA, 0.08, 1.0)
		_light(pos + aim * 0.3, Color(0.7, 0.5, 1.0), 2.0, 6.0, 0.08)
	elif fx == &"mine":
		_particles.burst(FxEmitters.STEAM, pos, aim, 0.6, Color(0.75, 0.72, 0.7), 0.5)
	else:
		_glow(pos + aim * 0.3, 1.9, Color(1.8, 1.1, 0.4, 1.0), 0.09, 1.0)
		_glow(pos + aim * 0.6, 1.3, Color(1.7, 0.7, 0.2, 0.9), 0.14)
		_light(pos + aim * 0.5, Color(1.0, 0.7, 0.35), 6.0, 11.0, 0.14)
		_particles.burst(FxEmitters.STEAM, pos, aim, 1.1, Color(0.55, 0.5, 0.46), 0.9)
		_particles.burst(FxEmitters.SPARK, pos, aim, 1.0, Color.WHITE, 1.4)
		add_shake(pos, 0.12, 14.0)


## A reused id must not disturb the node that already carries it.
func _end_flight_keep_node(id: int) -> void:
	var node: Variant = _projectiles.get(id)
	_end_flight(id)
	if is_instance_valid(node):
		_projectiles[id] = node


func _on_projectile_ended(proj_id: int, pos: Vector3, normal: Vector3) -> void:
	_end_flight(proj_id)
	if _seen(pos) and normal.length_squared() > 0.01:
		_scorch(pos, normal, 1.1, 0.8)


func _on_explosion(pos: Vector3, radius: float, _fx: StringName) -> void:
	add_shake(pos, clampf(radius * 0.2, 0.15, 0.8), 16.0 + radius * 7.0)
	if enabled:
		_blast(pos, radius)


func _blast(pos: Vector3, radius: float) -> void:
	if not _seen(pos):
		return
	var size := clampf(radius / 2.4, 0.4, 3.0)
	_glow(pos, 2.3 * size, Color(1.8, 1.25, 0.6, 1.0), 0.13, 0.35)
	_glow(pos, 1.5 * size, Color(1.6, 0.6, 0.15, 0.85), 0.38, 0.0, 1.2)
	_light(pos + Vector3.UP * 0.6, Color(1.0, 0.62, 0.28), 8.0 * sqrt(size), 9.0 * size + 5.0, 0.42)
	_particles.burst(FxEmitters.FIRE, pos, Vector3.UP, size, Color.WHITE, size)
	_particles.burst(FxEmitters.SMOKE, pos, Vector3.UP, size, Color.WHITE, size)
	_particles.burst(FxEmitters.SPARK_BIG, pos, Vector3.UP, sqrt(size), Color.WHITE, sqrt(size))
	if size > 0.7:
		_particles.burst(FxEmitters.DEBRIS, pos, Vector3.UP, sqrt(size), Color(0.13, 0.12, 0.12), sqrt(size))
	var ground := _ray(pos + Vector3.UP * 0.2, pos + Vector3.DOWN * radius)
	if ground.is_empty():
		_ring(pos, Vector3.UP, radius * 1.35, Color(1.3, 0.85, 0.5, 0.45), 0.32)
		return
	var normal: Vector3 = ground.normal
	_ring(ground.position + normal * 0.08, normal, radius * 1.7, Color(1.4, 0.9, 0.55, 0.5), 0.34, 0.24)
	_particles.burst(FxEmitters.DUST, ground.position, normal, 1.1 * size, Color.WHITE, 2.2 * size)
	_scorch(pos, Vector3.UP, minf(radius * 0.62, 1.9), radius)


func _on_robot_destroyed(robot_id: int, _killer_id: int, pos: Vector3) -> void:
	add_shake(pos, 0.7, 45.0)
	if not enabled or not pos.is_finite():
		return
	_blast(pos, 4.2)
	_glow(pos, 5.0, Color(1.7, 1.4, 1.0, 1.0), 0.16, 0.3)
	_ring(pos + Vector3.UP * 0.4, Vector3.UP, 9.0, Color(1.2, 0.9, 0.7, 0.5), 0.6, 0.18)
	for i in 3:
		var offset := Vector3(_rng.randf_range(-1.2, 1.2), _rng.randf_range(0.2, 1.1), _rng.randf_range(-1.2, 1.2))
		_pending.append([_clock + 0.16 + 0.17 * i, pos + offset, _rng.randf_range(1.5, 2.3)])
	_pending.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	if _pending.size() > 16:
		_pending.resize(16)
	if _robots.has(robot_id):
		_robots[robot_id].smoke_until = _clock + 4.0


func _on_hit(target_id: int, _part_index: int, amount: float, pos: Vector3, _source_id: int) -> void:
	var target := robot(target_id)
	if target != null and target == _local_robot:
		shake = clampf(shake + minf(amount * 0.004, 0.3), 0.0, 1.0)
	if not enabled or not _seen(pos):
		return
	var out := Vector3.UP
	if target != null:
		out = (pos - target.core_position()).normalized() + Vector3.UP * 0.35
		if target.shield > 0.0:
			if _spaced([target_id, &"bubble"], 0.06):
				_bubble(target, SHIELD * 1.3, 0.28, pos)
				_particles.burst(FxEmitters.SPARK, pos, out, 0.8, Color(0.35, 0.7, 1.4))
			return
	if amount < 3.0:
		if _spaced([target_id, &"grind"], 0.07):
			_particles.burst(FxEmitters.SPARK, pos, out, 0.9, Color(1, 0.9, 0.7), 1.3)
			_glow(pos, 0.35, Color(1.5, 0.8, 0.3, 0.8), 0.06)
	elif amount < 24.0:
		if _spaced([target_id, &"spark"], 0.035):
			_particles.burst(FxEmitters.SPARK, pos, out, 0.75 + amount * 0.025, Color.WHITE, 0.8 + amount * 0.03)
			_glow(pos, 0.3 + amount * 0.02, Color(1.6, 1.0, 0.45, 0.95), 0.07, 0.8)
	elif _spaced([target_id, &"slam"], 0.05):
		var size := clampf(amount / 70.0, 0.6, 1.6)
		_particles.burst(FxEmitters.SPARK_BIG, pos, out, size, Color.WHITE, size)
		_glow(pos, 1.2 * size, Color(1.7, 1.1, 0.5, 1.0), 0.11, 1.0)
		_light(pos + out * 0.4, Color(1.0, 0.75, 0.4), 4.0 * size, 7.0, 0.13)
		add_shake(pos, 0.2 * size, 16.0)


func _bubble(target: Robot, color: Color, life: float, struck := Vector3.INF, growth := 0.0) -> void:
	var bounds := AABB(target.core_position(), Vector3.ZERO)
	for part in target.parts:
		if part.alive:
			bounds = bounds.expand(target.global_transform * part.placement.transform().origin)
	var centre := bounds.get_center()
	var radius := bounds.size.length() * 0.5 + 0.55
	var side := (struck - centre).normalized() if struck.is_finite() else Vector3.ZERO
	_bubbles.add(Transform3D(Basis.from_scale(Vector3.ONE * radius), centre), color, Color(side.x, side.y, side.z, 0), life,
		target.linear_velocity if target.simulate else Vector3.ZERO, growth)


func _on_weapon_action(robot_id: int, part_index: int, action: StringName) -> void:
	var body := robot(robot_id)
	var pos := part_position(robot_id, part_index)
	if body == null or not _seen(pos):
		return
	var up := body.global_basis.y.normalized()
	if part_index >= 0 and part_index < body.parts.size():
		up = (body.global_basis * body.parts[part_index].placement.transform().basis.y).normalized()
	match action:
		&"flip":
			_particles.burst(FxEmitters.STEAM, pos, up, 1.0, Color.WHITE, 1.1)
			_particles.burst(FxEmitters.STEAM, pos, up + body.global_basis.x, 0.7, Color.WHITE, 0.7)
			_ring(pos + up * 0.2, up, 1.5, Color(0.9, 0.95, 1.0, 0.4), 0.22)
		&"swing":
			_particles.burst(FxEmitters.STEAM, pos, -up, 0.5, Color(0.8, 0.8, 0.8), 0.4)
		&"shield_on":
			_bubble(body, SHIELD * 1.6, 0.75)
			_ring(body.global_position, Vector3.UP, 2.4, Color(SHIELD * 1.4, 0.8), 0.45, 0.25)
		&"shield_off":
			_bubble(body, SHIELD * 1.8, 0.3, Vector3.INF, 1.6)
			_particles.burst(FxEmitters.SPARK_BIG, body.core_position(), Vector3.UP, 1.0, Color(0.3, 0.65, 1.5), 0.8)
			_light(body.core_position(), SHIELD, 4.0, 8.0, 0.25)
		&"repair":
			if _spaced([robot_id, &"repair"], 0.5):
				_particles.burst(FxEmitters.MOTES, body.core_position(), Vector3.UP, 1.0, REPAIR)
				_ring(body.core_position(), Vector3.UP, 1.5, Color(REPAIR, 0.45), 0.6, 0.3)
				_glow(pos, 0.5, Color(REPAIR, 0.8), 0.35)
		&"self_right":
			_particles.burst(FxEmitters.STEAM, body.core_position(), Vector3.DOWN, 1.1, Color.WHITE, 0.9)
			_particles.burst(FxEmitters.DUST, body.global_position, Vector3.UP, 1.2, Color.WHITE, 1.6)


func _on_parts_destroyed(robot_id: int, indices: PackedInt32Array, _source_id: int) -> void:
	var body := robot(robot_id)
	if body == null:
		return
	# Spread a few bursts over the lost parts instead of one for each.
	var shown := mini(indices.size(), 4)
	for i in shown:
		@warning_ignore("integer_division")
		var index := indices[i * indices.size() / shown]
		var pos := part_position(robot_id, index)
		if index < 0 or index >= body.parts.size() or not _seen(pos):
			continue
		var out := (pos - body.core_position()).normalized() + Vector3.UP * 0.6
		var paint := body.blueprint.colors[clampi(body.parts[index].placement.paint, 0, body.blueprint.colors.size() - 1)]
		_particles.burst(FxEmitters.SPARK_BIG, pos, out, 0.9)
		_particles.burst(FxEmitters.DEBRIS, pos, out, 0.85, paint.darkened(0.25), 0.8)
		if i == 0:
			_particles.burst(FxEmitters.SMOKE, pos, out, 0.5, Color.WHITE, 0.6)
			_glow(pos, 1.3, Color(1.7, 1.0, 0.4, 1.0), 0.12, 0.9)
			_light(pos, Color(1.0, 0.7, 0.35), 3.5, 7.0, 0.18)
			add_shake(pos, 0.12, 15.0)


func _on_arena_event(event_name: StringName, pos: Vector3) -> void:
	if not _seen(pos) or not _spaced([event_name, pos.snappedf(1.0)], 0.1):
		return
	var text := String(event_name).to_lower()
	if text.contains("explo") or text.contains("mine") or text.contains("barrel"):
		_blast(pos, 2.5)
	elif text.contains("zap") or text.contains("electr") or text.contains("shock") or text.contains("tesla"):
		_particles.burst(FxEmitters.SPARK_BIG, pos, Vector3.UP, 0.9, Color(0.5, 0.75, 1.6), 0.8)
		_glow(pos, 1.6, Color(0.6, 0.85, 1.8, 1.0), 0.15, 1.0)
		_light(pos + Vector3.UP * 0.5, Color(0.55, 0.75, 1.0), 4.0, 8.0, 0.16)
	elif text.contains("fire") or text.contains("flame") or text.contains("lava") or text.contains("burn"):
		_particles.burst(FxEmitters.FIRE, pos, Vector3.UP, 0.9, Color.WHITE, 0.8)
		_particles.burst(FxEmitters.SPARK_BIG, pos, Vector3.UP, 0.7, Color.WHITE, 0.7)
	elif text.begins_with("ice_break"):
		_particles.burst(FxEmitters.STEAM, pos, Vector3.UP, 1.8, Color.WHITE, 1.2)
		add_shake(pos, 0.12, 14.0)
	elif text.contains("steam") or text.contains("vent") or text.contains("launch") or text.contains("jump"):
		_particles.burst(FxEmitters.STEAM, pos, Vector3.UP, 1.5, Color.WHITE, 1.4)
	elif text.contains("heal") or text.contains("repair") or text.contains("pickup"):
		_particles.burst(FxEmitters.MOTES, pos, Vector3.UP, 1.2, REPAIR)
	elif not (text.contains("warn") or text.contains("alarm")):
		_particles.burst(FxEmitters.DUST, pos, Vector3.UP, 1.4, Color.WHITE, 1.8)
		_particles.burst(FxEmitters.SPARK, pos, Vector3.UP, 1.0)
		add_shake(pos, 0.15, 16.0)
