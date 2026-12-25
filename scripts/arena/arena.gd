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
]

## Seconds since the round began. Match advances it on every machine.
var clock := 0.0
var simulate := false
## Falling below this height destroys a robot.
var kill_height := -15.0
var id: StringName
var hazards: Array[ArenaHazard] = []


## [{id: StringName, name: String, description: String}]
static func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry in ARENAS:
		out.append({id = entry.id, name = entry.name, description = entry.description})
	return out


## Unknown ids fall back to the first arena.
static func create(arena_id: StringName) -> Arena:
	var entry := ARENAS[0]
	for candidate in ARENAS:
		if candidate.id == arena_id:
			entry = candidate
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


## Everything the four moods have in common.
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
