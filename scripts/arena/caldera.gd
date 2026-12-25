extends Arena
## Inside a volcano. A high terrace rings a low basin with an island in the middle, joined by two
## causeways. Every now and then lava floods the basin, so everyone has to share the high ground.

const GRID := 67
const RADIUS := 39.0
const HIGH := 3.0
const BENCH := 8.0
const ISLAND := 9.0
const TERRACE := 27.0
const CAUSEWAY := 7.4
const FLOOD := 1.6
const REST := -0.7
const POOL := 4.2
const SUN := Vector3(-0.5, 0.85, 0.6)

const IRON := Color(0.20, 0.19, 0.20)
const ORANGE := Color(1.0, 0.36, 0.05)
const LIME := Color(0.35, 1.0, 0.18)
const ASH := Color(0.30, 0.27, 0.27)

var _noise := FastNoiseLite.new()
var _terrain: ArenaTerrain


## Point on the basin or terrace floor, `degrees` round from +X.
static func _polar(degrees: float, distance: float) -> Vector2:
	return Vector2.from_angle(deg_to_rad(degrees)) * distance


static func _pools() -> Array[Vector2]:
	return [_polar(23.0, 19.5), _polar(203.0, 19.5)]


static func _pads() -> Array[Vector2]:
	return [_polar(157.5, 18.5), _polar(337.5, 18.5)]


static func _spawns() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i in 8:
		out.append(_polar(22.5 + 45.0 * i, 32.5))
	return out


func spawn_points() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for at in _spawns():
		out.append(spawn(_on_ground(at)))
	return out


func preview_camera() -> Transform3D:
	var from := Vector3(12, 25, 40)
	return Transform3D(Basis.looking_at(Vector3(-0.5, 0, -3) - from), from)


func bounds() -> AABB:
	return AABB(Vector3(-RADIUS, -0.5, -RADIUS), Vector3(RADIUS * 2, 16, RADIUS * 2))


## Ground height of the drawn surface.
func height_at(x: float, z: float) -> float:
	return _terrain.height_at(x, z)


func _on_ground(at: Vector2) -> Vector3:
	return Vector3(at.x, height_at(at.x, at.y), at.y)


## Distance from the middle at which the cliffs begin to rise.
func _cliff_foot(dir: Vector2) -> float:
	return RADIUS + 3.5 * _noise.get_noise_2d(dir.x * 45.0, dir.y * 45.0)


func _raw_height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var r := p.length()
	var rough := _noise.get_noise_2d(x * 3.0, z * 3.0)
	var h := 0.4 * (_noise.get_noise_2d(x * 1.2 + 300.0, z * 1.2) + 0.1)
	for at in _pools():
		h = lerpf(REST - 0.45, h, smoothstep(0.8, POOL + 0.8, p.distance_to(at)))
	for at in _pads():
		h *= smoothstep(3.0, 6.0, p.distance_to(at))
	var edge := rough * 0.6
	var rise := 0.0
	rise = maxf(rise, HIGH * (1.0 - smoothstep(0.0, 1.5, TERRACE - r + edge)))
	rise = maxf(rise, HIGH * (1.0 - smoothstep(0.0, 1.5, r - ISLAND + edge)))
	rise = maxf(rise, HIGH * (1.0 - smoothstep(0.0, 1.5, maxf(absf(z) - CAUSEWAY * 0.5, r - TERRACE - 1.0))))
	for side: float in [-1.0, 1.0]:
		rise = maxf(rise, ArenaTerrain.slope(p, Vector2(0, side * 8.3), Vector2(0, side * 20.5), 7.0, HIGH, 2.2))
	for i in 4:
		rise = maxf(rise, ArenaTerrain.slope(p, _polar(45.0 + 90.0 * i, 27.8), _polar(45.0 + 90.0 * i, 15.0), 7.4, HIGH, 2.2))
	h = rise + h * (1.0 - rise / HIGH)
	var out := r - _cliff_foot(p / maxf(r, 0.001)) - rough * 1.4
	if out > 0.0:
		var step := floorf(out / 11.0)
		var part := out - step * 11.0
		var cliff := HIGH + BENCH * (minf(step, 3.0) + (smoothstep(0.0, 3.0, part) if step < 3.0 else 0.0))
		h = maxf(h, cliff + rough * minf(out, 1.0) * 1.2)
	return h


func _build() -> void:
	_noise.seed = 77
	_noise.frequency = 0.03
	_noise.fractal_octaves = 3
	var kit := ArenaKit.new(self, 505)
	var ground := ArenaKit.basalt({glow_below = FLOOD})
	var stone := ArenaKit.basalt()
	var iron := ArenaKit.surface({panel = Vector2(2.4, 2.4), bolts = 0.8, metallic = 0.5, roughness = 0.6, wear = 0.5, wear_color = Color(0.45, 0.26, 0.16), grime = 0.6, ground_shade = -100.0})
	_terrain = ArenaTerrain.new(GRID, _raw_height)
	_terrain.build(kit, ground)
	ArenaTerrain.fence(kit, func(dir: Vector2) -> float: return _cliff_foot(dir) + 2.0)
	_build_lava(kit, ground)
	_build_rocks(kit, stone)
	_build_works(kit, iron)
	_build_pads(kit, iron)
	_build_sky(kit)
	kit.finish()


func _build_lava(kit: ArenaKit, ground: ShaderMaterial) -> void:
	var tide := LavaTide.create(_terrain, RADIUS, REST, FLOOD, 14.0, 38.0)
	tide.ground = ground
	var melt := ArenaKit.shader(preload("res://scripts/arena/shaders/lava.gdshader"), {clouds = ArenaKit.noise(&"clouds"), grain = ArenaKit.noise(&"grain")})
	tide.add_child(ArenaKit.model(func(sub: ArenaKit) -> void:
		sub.patch(sub.shadowless(melt), Transform3D.IDENTITY, Vector2(TERRACE * 2.0 + 4.0, TERRACE * 2.0 + 4.0))))
	add_hazard(tide)

	# Streams running down the crater wall, outside the fence.
	var stream := kit.shadowless(ArenaKit.shader(preload("res://scripts/arena/shaders/lava.gdshader"),
		{clouds = ArenaKit.noise(&"clouds"), grain = ArenaKit.noise(&"grain"), fall = 1.0}))
	for degrees: float in [47.0, 118.0, 205.0, 262.0, 330.0]:
		var dir := _polar(degrees, 1.0)
		var side := Vector3(-dir.y, 0, dir.x)
		var out := kit.batch(stream)
		var run := 0.0
		var before := Vector3.ZERO
		var first := out.verts.size()
		var from := _cliff_foot(dir) + 2.2
		const STEPS := 60
		for i in STEPS + 1:
			var at := _on_ground(dir * (66.0 - (66.0 - from) * i / STEPS)) + Vector3(-dir.x * 0.7, 0.35, -dir.y * 0.7)
			run += at.distance_to(before) if i > 0 else 0.0
			before = at
			var width := 1.5 + 0.6 * sin(i * 0.45 + degrees)
			for s: float in [-1.0, 1.0]:
				out.verts.append(at + side * s * width)
				out.normals.append(Vector3.UP)
				out.tangents.append_array([1.0, 0.0, 0.0, 1.0])
				out.colors.append(Color.WHITE)
				out.uvs.append(Vector2(s * width, run))
				out.uv2s.append(Vector2.ONE)
			if i < STEPS:
				var k := first + i * 2
				out.indices.append_array([k, k + 1, k + 2, k + 2, k + 1, k + 3])
		kit.omni(before + Vector3.UP * 3.0 - Vector3(dir.x, 0, dir.y) * 2.0, Color(1.0, 0.38, 0.10), 3.0, 15.0)


func _build_rocks(kit: ArenaKit, stone: Material) -> void:
	# The spire on the island is the only cover there.
	kit.boulder(stone, Transform3D(Basis(Vector3.UP, 0.4), Vector3(0, HIGH + 1.4, 0)), Vector3(1.9, 4.2, 1.7))
	kit.boulder(stone, Transform3D(Basis(Vector3.UP, 1.9), Vector3(1.2, HIGH + 0.4, 1.0)), Vector3(1.3, 1.8, 1.3))
	for i in 4:
		# Blocks fallen from the terrace, and lumps on it.
		for degrees: float in [66.0, 114.0]:
			var at := _polar(degrees + (180.0 if i % 2 else 0.0), 25.6)
			if i < 2:
				var s := kit.rng.randf_range(1.7, 2.2)
				kit.boulder(stone, Transform3D(Basis(Vector3.UP, kit.rng.randf() * TAU), Vector3(at.x, s * 0.4, at.y)), Vector3(s, s * 1.1, s))
		var on_top := _polar(90.0 * i, 36.6)
		var size := kit.rng.randf_range(2.0, 2.6)
		kit.boulder(stone, Transform3D(Basis(Vector3.UP, kit.rng.randf() * TAU), Vector3(on_top.x, HIGH + size * 0.4, on_top.y)), Vector3(size, size * 1.1, size))
	# Rubble on the benches, out of reach.
	for i in 55:
		var at := Vector2.from_angle(kit.rng.randf() * TAU) * kit.rng.randf_range(45, 64)
		var s := kit.rng.randf_range(0.6, 2.4)
		kit.boulder(stone, Transform3D(Basis(Vector3.UP, kit.rng.randf() * TAU), _on_ground(at) + Vector3.UP * s * 0.2), Vector3(s, s * 1.2, s), Color.WHITE, false)
	# Neighbouring cones.
	var hot := kit.shadowless(ArenaKit.glow(1.6))
	for i in 9:
		var a := (i + kit.rng.randf_range(-0.3, 0.3)) * TAU / 9
		var reach := kit.rng.randf_range(190, 380)
		var high := kit.rng.randf_range(60, 125)
		var wide := high * kit.rng.randf_range(1.1, 1.5)
		var at := Vector3(sin(a) * reach, high * 0.5, cos(a) * reach)
		kit.cylinder(stone, Transform3D(Basis(Vector3.UP, a), at), wide, wide * 0.16, high, Color(0.8, 0.7, 0.75), 14, false)
		if i % 3 == 0:
			kit.cylinder(hot, Transform3D(Basis.IDENTITY, at + Vector3.UP * (high * 0.5 - 0.6)), wide * 0.165, wide * 0.15, 1.6, ORANGE, 14)
	kit.arc(stone, Vector3(0, HIGH + BENCH * 3.0 - 1.0, 0), 65.0, 700.0, 0.0, TAU, Color.WHITE, 40)
	var places: Array[Transform3D] = []
	while places.size() < 260:
		var at := Vector2(kit.rng.randf_range(-38, 38), kit.rng.randf_range(-38, 38))
		var s := kit.rng.randf_range(0.05, 0.16)
		if at.length() < 40.0:
			places.append(Transform3D(Basis(Vector3.UP, kit.rng.randf() * TAU).scaled(Vector3(s, s * 0.7, s * 1.2)), _on_ground(at) + Vector3.UP * s * 0.1))
	kit.scatter(stone, places, func(sub: ArenaKit) -> void: sub.boulder(stone, Transform3D.IDENTITY, Vector3.ONE, Color.WHITE, false, 1), "Pebbles")


func _build_works(kit: ArenaKit, iron: Material) -> void:
	var lamps := kit.shadowless(ArenaKit.glow(1.6))
	# Heat-proof boxes for the spectators on the first bench.
	var people: Array[Transform3D] = []
	for degrees: float in [80.0, 160.0, 235.0, 300.0]:
		var turn := Basis(Vector3.UP, deg_to_rad(90.0 - degrees))
		var at := Transform3D(turn, turn * Vector3(0, HIGH + BENCH + 1.4, 44.5))
		kit.stand(iron, at, 15.0, 5, people, IRON * 1.3)
		kit.box(iron, at.translated_local(Vector3(0, -0.25, 3.2)), Vector3(16.4, 0.5, 7.6), IRON)
		kit.box(iron, at.translated_local(Vector3(0, 7.2, 3.4)), Vector3(16.8, 0.35, 8.4), IRON * 1.5)
		kit.box(lamps, at.translated_local(Vector3(0, 7.0, -0.7)), Vector3(16.0, 0.12, 0.12), ORANGE)
		for x: float in [-8.0, 8.0]:
			for z: float in [-0.4, 7.0]:
				kit.bar(iron, at * Vector3(x, -9, z), at * Vector3(x, 7.2, z), 0.3, IRON * 1.3)
	kit.crowd(people, [Color(0.75, 0.68, 0.60), Color(0.85, 0.35, 0.10), Color(0.35, 0.34, 0.40), Color(0.85, 0.62, 0.20), Color(0.45, 0.12, 0.08)], 0.12)
	# Lamp posts mark the ramps, the ways out of the basin.
	for i in 4:
		for s: float in [-1.0, 1.0]:
			var foot := _on_ground(_polar(45.0 + 90.0 * i, 28.6) + _polar(135.0 + 90.0 * i, s * 5.2))
			_lamp_post(kit, iron, lamps, foot)
	for z: float in [-1.0, 1.0]:
		for s: float in [-1.0, 1.0]:
			_lamp_post(kit, iron, lamps, Vector3(s * 4.6, HIGH, z * 6.9))


func _lamp_post(kit: ArenaKit, iron: Material, lamps: Material, foot: Vector3) -> void:
	kit.box(iron, Transform3D(Basis.IDENTITY, foot + Vector3.UP * 0.9), Vector3(0.3, 2.2, 0.3), IRON * 1.5, true)
	kit.box(lamps, Transform3D(Basis.IDENTITY, foot + Vector3.UP * 2.15), Vector3(0.38, 0.34, 0.38), Color(0.45, 0.85, 1.0))


func _build_pads(kit: ArenaKit, iron: Material) -> void:
	var spots := _pads()
	for i in spots.size():
		add_charge_pad(kit, iron, IRON * 2.0, _on_ground(spots[i]) + Vector3.UP * 0.02, 2.0, LIME, 3.0 + i * 19.0, 38.0, 9.0)


func _build_sky(kit: ArenaKit) -> void:
	var sun := add_sun(Vector3.ZERO, Color(1.0, 0.86, 0.72), 2.6, 110.0)
	sun.basis = Basis.looking_at(-SUN)
	kit.omni(Vector3(0, 1.5, 21), ORANGE, 1.6, 14.0).light_specular = 0.0
	kit.omni(Vector3(0, 1.5, -21), ORANGE, 1.6, 14.0).light_specular = 0.0
	var env := base_environment(1.0)
	env.background_mode = Environment.BG_SKY
	env.sky = sky_from(preload("res://scripts/arena/shaders/sky_ash.gdshader"), {clouds = ArenaKit.noise(&"clouds")})
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.56, 0.56, 0.68)
	env.ambient_light_energy = 1.1
	env.fog_light_color = Color(0.30, 0.17, 0.14)
	env.fog_density = 0.002
	env.ssao_enabled = true
	env.ssao_radius = 1.8
	env.glow_intensity = 0.7
	add_environment(env)
	add_motes("Embers", 90, Vector3(36, 3, 36), Vector3(0, 3, 0), Vector3(0.4, 1.6, 0.2), Vector2(0.05, 0.13), Color(3.0, 1.0, 0.2), 7.0)
	add_motes("Ash", 120, Vector3(38, 8, 38), Vector3(0, 9, 0), Vector3(0.7, -0.8, 0.3), Vector2(0.05, 0.12), Color(0.45, 0.42, 0.42, 0.8), 14.0)
