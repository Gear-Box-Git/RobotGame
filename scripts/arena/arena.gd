class_name Arena
extends Node3D
## A battle arena built from code. Moving hazards must depend only on `clock`, so that
## server and clients agree. Hazards deal damage only when `simulate` is true.
##
## Subclasses fill in _build() and the numbers below it. They are loaded by path because a
## base class that names its own subclasses would be a cyclic reference.

const ARENAS: Array[Dictionary] = [
	{id = &"foundry", name = "Foundry", description = "A steel pit under the furnaces. Mind the floor saws and the wall crushers.",
		script = "res://scripts/arena/foundry.gd"},
	{id = &"skydeck", name = "Skydeck", description = "A platform above the clouds with a sweeping arm. Do not fall off.",
		script = "res://scripts/arena/skydeck.gd"},
	{id = &"quarry", name = "Quarry", description = "A two-level desert canyon full of cover and blasting charges.",
		script = "res://scripts/arena/quarry.gd"},
	{id = &"neon", name = "Neon Circuit", description = "Boost pads, jump ramps and charge pads under the city lights.",
		script = "res://scripts/arena/neon.gd"},
	{id = &"caldera", name = "Caldera", description = "A volcano crater. When the cracks glow, get to high ground before the lava rises.",
		script = "res://scripts/arena/caldera.gd"},
	{id = &"thin_ice", name = "Thin Ice", description = "A frozen lake that breaks up under you. Leave a slab when its cracks turn red.",
		script = "res://scripts/arena/thin_ice.gd"},
	{id = &"scrapyard", name = "Scrapyard", description = "Conveyor belts feed a shredder, and the crane magnet picks up whoever stands below it.",
		script = "res://scripts/arena/scrapyard.gd"},
	{id = &"pinball", name = "Tilt Table", description = "A giant pinball table. Bumpers throw you about, and two flippers guard the bottom end.",
		script = "res://scripts/arena/pinball.gd"},
	{id = &"temple", name = "Lost Temple", description = "A jungle pyramid with ramps to the top. When the track lights up, the stone balls roll.",
		script = "res://scripts/arena/temple.gd"},
	{id = &"spillway", name = "Spillway", description = "Big. A canal below a dam. When the sirens howl, get up the banks before the flood comes.",
		script = "res://scripts/arena/spillway.gd"},
	{id = &"downtown", name = "Downtown", description = "Big. City blocks with a parking deck and a building site. Watch for the trams on the avenues.",
		script = "res://scripts/arena/downtown.gd"},
	{id = &"highlands", name = "Highlands", description = "Huge. Hills, a castle, a village and a wood in a thunderstorm. Lightning strikes inside the rings.",
		script = "res://scripts/arena/highlands.gd"},
]

## Seconds since the round began. Match advances it on every machine.
var clock := 0.0
var simulate := false
## Falling below this height destroys a robot.
var kill_height := -15.0
var id: StringName
var hazards: Array[ArenaHazard] = []
## Bots find their way with this. Made when the first bot asks.
var routes: RouteMap:
	get:
		if routes == null:
			routes = RouteMap.new(self)
		return routes


## [{id: StringName, name: String, description: String}]
static func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry in ARENAS:
		out.append({id = entry.id, name = entry.name, description = entry.description})
	return out


## The entry in ARENAS. Unknown ids fall back to the first arena.
static func describe(arena_id: StringName) -> Dictionary:
	for entry in ARENAS:
		if entry.id == arena_id:
			return entry
	return ARENAS[0]


static func create(arena_id: StringName) -> Arena:
	var entry := describe(arena_id)
	var arena: Arena = (load(entry.script as String) as GDScript).new()
	arena.id = entry.id
	arena.name = "Arena"
	arena._build()
	arena.sync_to_clock()
	return arena


## At least 8, on the floor, facing the middle (-Z forward).
func spawn_points() -> Array[Transform3D]:
	return []


## Flattering overview for menus and the moment before a round.
func preview_camera() -> Transform3D:
	return Transform3D(Basis.looking_at(Vector3(0, -0.6, -1)), Vector3(0, 25, 40))


## The space robots can be in.
func bounds() -> AABB:
	return AABB(Vector3(-30, 0, -30), Vector3(60, 12, 60))


## 0 is safe, 1 is where a robot gets hurt or falls. Hazards count from their warning on and
## keep a small value while idle, so that bots prefer not to park there.
func danger_at(pos: Vector3, with_hazards := true) -> float:
	var worst := _edge_danger(pos)
	if with_hazards:
		for hazard in hazards:
			worst = maxf(worst, hazard.danger(pos, clock))
	return clampf(worst, 0.0, 1.0)


## Direction that leads out of danger at `pos`, or zero when looking around is good enough.
func way_out(pos: Vector3) -> Vector3:
	for hazard in hazards:
		var way := hazard.way_out(pos, clock)
		if way != Vector3.ZERO:
			return way
	return Vector3.ZERO


## Moves every hazard to where it belongs at `clock`. Runs each physics tick by itself.
func sync_to_clock() -> void:
	for hazard in hazards:
		hazard.apply_clock(clock)


func _build() -> void:
	pass


func _edge_danger(_pos: Vector3) -> float:
	return 0.0


func add_hazard(hazard: ArenaHazard) -> void:
	hazard.arena = self
	hazards.append(hazard)
	add_child(hazard)


## Painted disc whose light column refills energy for `burn` seconds of every `cycle`.
## `mirrored` is for arenas whose floor shows reflections.
func add_charge_pad(kit: ArenaKit, plate: Material, plate_color: Color, at: Vector3, radius: float, color: Color,
		start: float, cycle: float, burn: float, mirrored := false) -> ChargePad:
	var lamp := kit.shadowless(ArenaKit.glow(1.25)) as ShaderMaterial
	if mirrored:
		kit.mirrored(lamp)
	kit.arc(plate, at + Vector3.UP * 0.02, 0.0, radius, 0, TAU, plate_color, 28)
	kit.arc(lamp, at + Vector3.UP * 0.04, radius - 0.2, radius, 0, TAU, color, 32)
	kit.arc(lamp, at + Vector3.UP * 0.04, radius * 0.5, radius * 0.56, 0, TAU, color, 24)
	# Lightning bolt.
	var bolt := func(x: float, z: float) -> Vector3: return at + Vector3(x, 0.04, z) * Vector3(radius * 0.4, 1, radius * 0.4)
	kit.quad(lamp, bolt.call(-0.55, 0.15), bolt.call(0.05, 0.15), bolt.call(0.45, -1.0), bolt.call(-0.05, -1.0), color)
	kit.quad(lamp, bolt.call(-0.35, 1.0), bolt.call(0.6, -0.2), bolt.call(0.0, -0.2), bolt.call(-0.35, 1.0), color)
	var pad := ChargePad.create(at, radius, start, cycle)
	pad.burn = burn
	pad.lamp = lamp
	pad.column = ArenaKit.model(func(sub: ArenaKit) -> void:
		var shine := sub.shadowless(ArenaKit.beam(color, 0.55, 0.5, 2.0))
		sub.light_shaft(Vector3(0, 0.05, 0), Vector3.UP, 4.0, radius * 0.95, shine, 1.0))
	pad.add_child(pad.column)
	add_hazard(pad)
	return pad


## Small specks drifting through the air: snow, ash, embers. `extents` is half the box they start in.
func add_motes(node_name: String, amount: int, extents: Vector3, center: Vector3, drift: Vector3, size: Vector2,
		color: Color, lifetime: float) -> void:
	var motes := GPUParticles3D.new()
	motes.name = node_name
	motes.amount = amount
	motes.lifetime = lifetime
	motes.preprocess = lifetime
	motes.position = center
	motes.visibility_aabb = AABB(-extents, extents * 2.0).grow(drift.length() * lifetime)
	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = extents
	motion.direction = drift.normalized()
	motion.spread = 25.0
	motion.gravity = Vector3.ZERO
	motion.initial_velocity_min = drift.length() * 0.6
	motion.initial_velocity_max = drift.length() * 1.4
	motion.scale_min = size.x
	motion.scale_max = size.y
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	fade.offsets = PackedFloat32Array([0.0, 0.15, 0.8, 1.0])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	motion.color_ramp = ramp
	motes.process_material = motion
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.billboard_keep_scale = true
	look.vertex_color_use_as_albedo = true
	look.albedo_color = color
	var quad := QuadMesh.new()
	quad.material = look
	motes.draw_pass_1 = quad
	add_child(motes)


func _physics_process(delta: float) -> void:
	sync_to_clock()
	if simulate:
		for hazard in hazards:
			hazard.tick(delta)


## Main light with the shadow settings all arenas share.
func add_sun(rotation_deg: Vector3, color: Color, energy: float, shadow_distance := 90.0) -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = rotation_deg
	sun.light_color = color
	sun.light_energy = energy
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = shadow_distance
	sun.directional_shadow_split_1 = 0.25
	sun.shadow_blur = 1.2
	sun.shadow_opacity = 0.92
	add_child(sun)
	var update := func() -> void: sun.shadow_enabled = Settings.value("shadows")
	update.call()
	# Disconnects itself: a lambda would otherwise outlive the arena on the autoload.
	sun.tree_entered.connect(func() -> void:
		update.call()
		if not Settings.changed.is_connected(update):
			Settings.changed.connect(update))
	sun.tree_exiting.connect(func() -> void:
		if Settings.changed.is_connected(update):
			Settings.changed.disconnect(update))
	return sun


func add_environment(env: Environment) -> void:
	var node := WorldEnvironment.new()
	node.name = "Environment"
	node.environment = env
	add_child(node)


## What the moods of all arenas have in common.
static func base_environment(exposure := 1.0) -> Environment:
	var env := Environment.new()
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = exposure
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.0
	env.fog_enabled = true
	env.fog_sky_affect = 0.0
	return env


static func sky_from(shader: Shader, params: Dictionary = {}) -> Sky:
	var sky := Sky.new()
	sky.sky_material = ArenaKit.shader(shader, params)
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	# The skies stand still, so their light is worked out once.
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	return sky


## Spawn transform on the floor at `pos`, turned toward `target`.
static func spawn(pos: Vector3, target := Vector3.ZERO) -> Transform3D:
	var dir := Vector3(target.x - pos.x, 0, target.z - pos.z)
	return Transform3D(Basis.looking_at(dir), pos)
