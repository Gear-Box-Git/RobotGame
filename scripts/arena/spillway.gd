extends Arena
## Long concrete canal below a dam, with a promenade on each side and two bridges across. When the sirens
## howl the gates open, and the water sweeps whoever is still down there into the grating at the far end.

const HALF := Vector2(62, 39)
const HIGH := 4.0
const BED := 10.0
const BANK := 10.0
const BRIDGE_X := 26.0
const BRIDGE_W := 9.0
const THICK := 0.6
const ISLAND := Vector3(9, 2.2, 8)
const RAMP := 7.0
const GRATE := 7.0
const FLOOD := 1.5
const SUN := Vector3(-0.45, 0.7, 0.75)

const CONCRETE := Color(0.40, 0.39, 0.36)
const PALE := Color(0.50, 0.485, 0.445)
const STEEL := Color(0.26, 0.29, 0.31)
const YELLOW := Color(0.92, 0.62, 0.06)
const BLUE := Color(0.10, 0.30, 0.46)
const RED := Color(1.0, 0.08, 0.04)
const LIME := Color(0.35, 1.0, 0.18)


func spawn_points() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for x: float in [-49.0, -14.0, 14.0, 49.0]:
		for z: float in [-29.0, 29.0]:
			out.append(spawn(Vector3(x, HIGH, z)))
	return out


func preview_camera() -> Transform3D:
	var from := Vector3(42, 33, 58)
	return Transform3D(Basis.looking_at(Vector3(-4, 0, -2) - from), from)


func bounds() -> AABB:
	return AABB(Vector3(-HALF.x, 0, -HALF.y), Vector3(HALF.x * 2, 16, HALF.y * 2))


func _build() -> void:
	var kit := ArenaKit.new(self, 1010)
	var concrete := ArenaKit.surface({panel = Vector2(5.0, 5.0), seam = 0.03, metallic = 0.0, roughness = 0.9, wear = 0.2, wear_color = Color(0.7, 0.7, 0.66), grime = 0.8, grime_color = Color(0.12, 0.13, 0.10), ground_shade = -100.0})
	var trim := ArenaKit.surface({metallic = 0.3, roughness = 0.6, wear = 0.5, grime = 0.5, bevel = 0.05, ground_shade = -100.0})
	var stripes := ArenaKit.surface({metallic = 0.1, roughness = 0.6, wear = 0.7, grime = 0.5, stripe = 1.2, ground_shade = -100.0})
	var lamps := kit.shadowless(ArenaKit.glow(1.6))
	_build_ground(kit, concrete, trim, stripes)
	_build_bridges(kit, concrete, trim, stripes, lamps)
	_build_island(kit, concrete, trim, stripes)
	_build_cover(kit, concrete, trim, stripes, lamps)
	_build_flood(kit, trim, stripes)
	_build_dam(kit, concrete, trim, stripes, lamps)
	_build_surroundings(kit, concrete, trim)
	_build_sky()
	kit.finish()


func _build_ground(kit: ArenaKit, concrete: Material, trim: Material, stripes: Material) -> void:
	var length := HALF.x * 2
	var edge := BED + BANK
	kit.patch(concrete, Transform3D.IDENTITY, Vector2(length, BED * 2), CONCRETE * 0.8)
	kit.solid_box(Transform3D(Basis.IDENTITY, Vector3(0, -1, 0)), Vector3(length + 6, 2, HALF.y * 2 + 6))
	# Damp streak where the last flood ran off.
	kit.patch(trim, Transform3D(Basis.IDENTITY, Vector3(0, 0.012, 0)), Vector2(length, 5.0), CONCRETE * 0.36)
	for s: float in [-1.0, 1.0]:
		var turn := Basis(Vector3.UP, 0.0 if s < 0.0 else PI)
		kit.ramp(concrete, concrete, Transform3D(turn, Vector3(0, 0, s * (BED + BANK * 0.5))), Vector3(length, HIGH, BANK), CONCRETE, CONCRETE)
		var width := HALF.y - edge
		kit.patch(concrete, Transform3D(Basis.IDENTITY, Vector3(0, HIGH, s * (edge + width * 0.5))), Vector2(length, width), PALE)
		kit.solid_box(Transform3D(Basis.IDENTITY, Vector3(0, HIGH * 0.5, s * (edge + width * 0.5 + 1.5))), Vector3(length + 6, HIGH, width + 3.0))
		kit.patch(stripes, Transform3D(Basis.IDENTITY, Vector3(0, HIGH + 0.02, s * (edge + 0.5))), Vector2(length, 0.6), YELLOW)
		# High-water marks on the bank.
		var slope := atan2(HIGH, BANK)
		for level: float in [FLOOD, FLOOD * 0.5]:
			var at := Vector3(0, level + 0.02, s * (BED + BANK * level / HIGH))
			kit.patch(trim, Transform3D(Basis(Vector3.RIGHT, -s * slope), at), Vector2(length, 0.28), BLUE if level == FLOOD else CONCRETE * 0.55)


func _build_bridges(kit: ArenaKit, concrete: Material, trim: Material, stripes: Material, lamps: Material) -> void:
	var length := (BED + BANK) * 2
	for x: float in [-BRIDGE_X, BRIDGE_X]:
		kit.box(concrete, Transform3D(Basis.IDENTITY, Vector3(x, HIGH - THICK * 0.5, 0)), Vector3(BRIDGE_W, THICK, length), PALE * 0.9, true)
		for s: float in [-1.0, 1.0]:
			var side := x + s * (BRIDGE_W * 0.5 - 0.2)
			kit.box(concrete, Transform3D(Basis.IDENTITY, Vector3(side, HIGH + 0.4, 0)), Vector3(0.4, 0.8, length - 1.0), CONCRETE, true)
			kit.box(lamps, Transform3D(Basis.IDENTITY, Vector3(side, HIGH + 0.84, 0)), Vector3(0.14, 0.08, length - 1.6), Color(1.0, 0.80, 0.5) * 0.7)
			kit.box(trim, Transform3D(Basis.IDENTITY, Vector3(x + s * 3.2, HIGH - THICK - 0.2, 0)), Vector3(0.5, 0.4, length - 6.0), STEEL)
			kit.patch(stripes, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x + s * (BRIDGE_W * 0.5 - 0.65), HIGH + 0.02, 0)), Vector2(length, 0.4), YELLOW)
			# Piers with a pointed bow against the current.
			var foot := Vector2(x, s * 7.0)
			kit.prism(concrete, concrete, PackedVector2Array([foot + Vector2(-2.6, 0), foot + Vector2(-1.4, 0.9), foot + Vector2(2.0, 0.9), foot + Vector2(2.0, -0.9), foot + Vector2(-1.4, -0.9)]),
				0.0, HIGH - THICK, CONCRETE, CONCRETE * 0.9)


func _build_island(kit: ArenaKit, concrete: Material, trim: Material, stripes: Material) -> void:
	kit.box(concrete, Transform3D(Basis.IDENTITY, Vector3(0, ISLAND.y * 0.5, 0)), ISLAND, PALE * 0.9, true, false)
	kit.frame(stripes, Transform3D(Basis.IDENTITY, Vector3(0, ISLAND.y + 0.02, 0)), Vector2(ISLAND.x, ISLAND.z), 0.5, YELLOW)
	for s: float in [-1.0, 1.0]:
		kit.ramp(concrete, concrete, Transform3D(Basis(Vector3.UP, s * PI * 0.5), Vector3(s * (ISLAND.x + RAMP) * 0.5, 0, 0)), Vector3(7.4, ISLAND.y, RAMP), PALE * 0.9, CONCRETE)
	add_charge_pad(kit, trim, STEEL, Vector3(0, ISLAND.y, 0), 2.3, LIME, 5.0, 20.0, 8.0)
	for s: float in [-1.0, 1.0]:
		add_charge_pad(kit, trim, STEEL, Vector3(s * 38.0, HIGH, -s * 30.0), 1.9, LIME, 12.0, 20.0, 6.0)


## Container standing on `at`, long side along local X.
func _container(kit: ArenaKit, trim: Material, at: Transform3D, paint: Color) -> void:
	kit.box(trim, at.translated_local(Vector3(0, 1.3, 0)), Vector3(6.0, 2.6, 2.5), paint, true)
	for i in 11:
		for s: float in [-1.0, 1.0]:
			kit.box(trim, at.translated_local(Vector3(i * 0.54 - 2.7, 1.3, s * 1.27)), Vector3(0.2, 2.2, 0.07), paint * 0.8)


func _build_cover(kit: ArenaKit, concrete: Material, trim: Material, stripes: Material, lamps: Material) -> void:
	for s: float in [-1.0, 1.0]:
		# Pump house in the middle of each promenade.
		var house := Transform3D(Basis(Vector3.UP, 0.0 if s < 0.0 else PI), Vector3(0, HIGH, s * 33.5))
		kit.box(concrete, house.translated_local(Vector3(0, 2.4, 0)), Vector3(10, 4.8, 6), PALE, true)
		kit.box(trim, house.translated_local(Vector3(0, 5.0, 0)), Vector3(10.8, 0.4, 6.8), STEEL)
		kit.box(trim, house.translated_local(Vector3(0, 1.5, 3.02)), Vector3(2.6, 3.0, 0.1), BLUE)
		for x: float in [-3.4, 3.4]:
			kit.box(lamps, house.translated_local(Vector3(x, 3.2, 3.02)), Vector3(1.6, 0.9, 0.08), Color(1.0, 0.82, 0.55) * 0.8)
			kit.cylinder(trim, house.translated_local(Vector3(x, 6.2, 0)), 0.6, 0.6, 2.2, STEEL * 1.3, 12)
		# Pipes lying along the outer wall.
		for t: float in [-1.0, 1.0]:
			var x := t * 31.0
			for k in 2:
				kit.cylinder(trim, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x, HIGH + 1.0, s * (37.6 - k * 2.05))), 1.0, 1.0, 9.0, BLUE * 1.3, 16)
			kit.cylinder(trim, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x, HIGH + 2.75, s * 36.6)), 1.0, 1.0, 8.4, BLUE * 1.5, 16)
			kit.solid_box(Transform3D(Basis.IDENTITY, Vector3(x, HIGH + 1.8, s * 36.6)), Vector3(9.0, 3.6, 4.1))
			_container(kit, trim, Transform3D(Basis(Vector3.UP, 0.25 * t * s), Vector3(t * 39.5, HIGH, s * 24.6)), YELLOW * 0.8 if t * s > 0.0 else Color(0.50, 0.14, 0.08))
			# Barriers near the edge.
			for k in 2:
				_barrier(kit, concrete, stripes, Transform3D(Basis(Vector3.UP, 0.12 * t), Vector3(t * (8.0 + k * 3.4), HIGH, s * 22.4)))
			# Blocks that break the current.
			for p: Vector2 in [Vector2(45.0, 4.6), Vector2(14.5, 7.0)]:
				var at := Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(t * p.x, 0.95, s * p.y))
				kit.box(concrete, at, Vector3(2.2, 1.9, 2.2), CONCRETE * 0.95, true)
				kit.box(stripes, at.translated_local(Vector3(0, 0.7, 0)), Vector3(2.26, 0.3, 2.26), YELLOW)


func _barrier(kit: ArenaKit, concrete: Material, stripes: Material, at: Transform3D) -> void:
	kit.box(concrete, at.translated_local(Vector3(0, 0.2, 0)), Vector3(3.2, 0.4, 0.9), CONCRETE)
	kit.box(concrete, at.translated_local(Vector3(0, 0.75, 0)), Vector3(3.2, 0.8, 0.42), CONCRETE * 1.1)
	kit.box(stripes, at.translated_local(Vector3(0, 0.85, 0)), Vector3(3.0, 0.26, 0.46), RED * 0.6)
	kit.solid_box(at.translated_local(Vector3(0, 0.58, 0)), Vector3(3.2, 1.16, 0.7))


func _build_flood(kit: ArenaKit, trim: Material, stripes: Material) -> void:
	var water := ArenaKit.shader(preload("res://scripts/arena/shaders/flood.gdshader"), {clouds = ArenaKit.noise(&"clouds"), grain = ArenaKit.noise(&"grain")})
	var width := BED + BANK * FLOOD / HIGH
	var model := ArenaKit.model(func(sub: ArenaKit) -> void:
		sub.patch(sub.shadowless(water), Transform3D.IDENTITY, Vector2(HALF.x * 2, width * 2)))
	var flood := FlashFlood.create(HALF.x, width, GRATE, 15.0, 36.0, model)
	var lamp := kit.shadowless(ArenaKit.glow(1.9)) as ShaderMaterial
	flood.lamp = lamp
	# Water shooting out of the three gates.
	var jet := ArenaKit.shader(preload("res://scripts/arena/shaders/flood.gdshader"), {clouds = ArenaKit.noise(&"clouds"), grain = ArenaKit.noise(&"grain"), speed = 20.0, deep = Color(0.45, 0.55, 0.54), shallow = Color(0.70, 0.77, 0.75)})
	flood.spray = ArenaKit.model(func(sub: ArenaKit) -> void:
		for z: float in [-6.6, 0.0, 6.6]:
			var before := Vector3(-HALF.x - 0.4, 3.4 - FLOOD, z)
			for i in range(1, 9):
				var t := i / 8.0
				var next := Vector3(-HALF.x - 0.4 + t * 7.0, (3.4 - FLOOD) * (1.0 - t * t), z)
				var w := 1.9 + t * 0.9
				sub.quad(sub.shadowless(jet), before + Vector3(0, 0, w), next + Vector3(0, 0, w), next - Vector3(0, 0, w), before - Vector3(0, 0, w), Color.WHITE)
				before = next)
	flood.add_child(flood.spray)
	add_hazard(flood)
	# Warning lamps along both edges of the canal and on the gates.
	for s: float in [-1.0, 1.0]:
		for i in 11:
			var x := (i - 5) * 11.6
			kit.box(lamp, Transform3D(Basis.IDENTITY, Vector3(x, HIGH + 0.03, s * (BED + BANK + 1.3))), Vector3(1.6, 0.06, 0.4), RED)
	for z: float in [-6.6, 0.0, 6.6]:
		kit.box(lamp, Transform3D(Basis.IDENTITY, Vector3(-HALF.x + 0.12, 5.1, z)), Vector3(0.16, 0.5, 4.0), RED)
	# The grating at the far end, with teeth pointing upstream.
	for i in 13:
		var z := (i - 6) * 1.9
		kit.bar(trim, Vector3(HALF.x - 0.5, 0, z), Vector3(HALF.x - 0.5, 5.5, z), 0.3, STEEL * 1.4)
		for y: float in [0.6, 1.5]:
			var tip := Vector3(HALF.x - 2.6, y, z)
			kit.cylinder(trim, Transform3D(Basis(Vector3.BACK, PI * 0.5), tip + Vector3(1.0, 0, 0)), 0.22, 0.02, 2.0, PALE, 8, false)
	for y: float in [1.0, 3.0, 5.3]:
		kit.bar(trim, Vector3(HALF.x - 0.5, y, -12.5), Vector3(HALF.x - 0.5, y, 12.5), 0.26, STEEL * 1.2)
	kit.patch(stripes, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(HALF.x - GRATE, 0.03, 0)), Vector2(BED * 2, 0.9), RED * 0.7)


func _build_dam(kit: ArenaKit, concrete: Material, trim: Material, stripes: Material, lamps: Material) -> void:
	var people: Array[Transform3D] = []
	for i in 4:
		# Invisible walls to the sky.
		var along_x := i % 2 == 0
		var s := 1.0 if i < 2 else -1.0
		if along_x:
			kit.solid_box(Transform3D(Basis.IDENTITY, Vector3(0, 16, s * (HALF.y + 1.5))), Vector3(HALF.x * 2 + 6, 36, 3))
		else:
			kit.solid_box(Transform3D(Basis.IDENTITY, Vector3(s * (HALF.x + 1.5), 16, 0)), Vector3(3, 36, HALF.y * 2 + 6))
	# The dam: a stepped wall with three gates.
	var x := -HALF.x
	kit.box(concrete, Transform3D(Basis.IDENTITY, Vector3(x - 3.0, 15, 0)), Vector3(6, 30, 96), CONCRETE * 1.05)
	kit.box(concrete, Transform3D(Basis.IDENTITY, Vector3(x - 5.0, 30.6, 0)), Vector3(12, 1.6, 98), PALE)
	for i in 9:
		kit.box(concrete, Transform3D(Basis.IDENTITY, Vector3(x - 0.7, 18, (i - 4) * 11.0)), Vector3(1.4, 24, 1.8), PALE * 0.95)
		kit.box(lamps, Transform3D(Basis.IDENTITY, Vector3(x + 0.4, 32.2, (i - 4) * 11.0)), Vector3(0.5, 0.5, 0.5), Color(1.0, 0.85, 0.6))
	for z: float in [-6.6, 0.0, 6.6]:
		kit.box(trim, Transform3D(Basis.IDENTITY, Vector3(x + 0.02, 2.2, z)), Vector3(0.2, 4.4, 5.0), STEEL * 0.35)
		kit.box(stripes, Transform3D(Basis.IDENTITY, Vector3(x + 0.1, 3.9, z)), Vector3(0.3, 0.6, 5.0), YELLOW)
		for t: float in [-2.7, 2.7]:
			kit.box(trim, Transform3D(Basis.IDENTITY, Vector3(x + 0.15, 3.2, z + t)), Vector3(0.6, 6.4, 0.5), STEEL * 1.3)
	# Outlet end: a road bridge above the grating, with a stand on it.
	kit.box(concrete, Transform3D(Basis.IDENTITY, Vector3(HALF.x + 5.0, 6.6, 0)), Vector3(10.4, 2.0, 96), CONCRETE)
	kit.box(trim, Transform3D(Basis.IDENTITY, Vector3(HALF.x + 0.4, 2.8, 0)), Vector3(0.3, 5.6, 28), STEEL * 0.3)
	for s: float in [-1.0, 1.0]:
		kit.box(concrete, Transform3D(Basis.IDENTITY, Vector3(HALF.x + 1.0, 5.0, s * 26.5)), Vector3(2.0, 5.0, 26), CONCRETE)
	kit.stand(concrete, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(HALF.x + 1.4, 7.6, 0)), 60.0, 6, people, PALE * 0.8)
	# Side walls with stands on top.
	for s: float in [-1.0, 1.0]:
		var turn := Basis(Vector3.UP, 0.0 if s > 0.0 else PI)
		kit.box(concrete, Transform3D(turn, Vector3(0, HIGH + 1.6, s * (HALF.y + 1.0))), Vector3(HALF.x * 2, 3.2, 2.0), CONCRETE * 1.05)
		kit.box(trim, Transform3D(turn, Vector3(0, HIGH + 3.3, s * (HALF.y + 0.9))), Vector3(HALF.x * 2, 0.2, 2.2), STEEL)
		for x_at: float in [-38.0, 0.0, 38.0]:
			var at := Transform3D(turn, Vector3(x_at, HIGH + 3.0, s * (HALF.y + 2.0)))
			kit.stand(concrete, at, 30.0, 6, people, PALE * 0.8)
			kit.box(trim, at.translated_local(Vector3(0, 8.6, 5.0)), Vector3(31, 0.3, 8.0), BLUE)
			for px: float in [-14.6, 14.6]:
				kit.bar(trim, at * Vector3(px, 0, 8.4), at * Vector3(px, 8.5, 8.4), 0.4, STEEL)
		for x_at: float in [-57.0, -19.0, 19.0, 57.0]:
			var foot := Vector3(x_at, HIGH + 3.0, s * (HALF.y + 4.5))
			kit.truss(trim, foot, foot + Vector3.UP * 15.0, 1.1, STEEL * 1.5)
			kit.box(lamps, Transform3D(Basis.IDENTITY, foot + Vector3(0, 15.4, -s * 0.5)), Vector3(3.4, 1.2, 0.4), Color(1.0, 0.95, 0.85))
	kit.crowd(people, [Color(0.75, 0.55, 0.15), Color(0.20, 0.38, 0.55), Color(0.75, 0.74, 0.70), Color(0.62, 0.18, 0.12), Color(0.22, 0.32, 0.26)], 0.04)


func _build_surroundings(kit: ArenaKit, concrete: Material, trim: Material) -> void:
	var land := ArenaKit.rock({sand = Color(0.30, 0.34, 0.17), sand_dark = Color(0.20, 0.25, 0.11), rock_a = Color(0.26, 0.25, 0.20), rock_b = Color(0.33, 0.31, 0.25), rock_c = Color(0.16, 0.16, 0.12)})
	for s: float in [-1.0, 1.0]:
		kit.block(land, Vector3(-68, -2, s * 41.0), Vector3(330, HIGH + 2.4, s * 420.0))
	kit.patch(concrete, Transform3D(Basis.IDENTITY, Vector3(200, -1.0, 0)), Vector2(260, 104), CONCRETE * 0.7)
	# Valley sides, higher towards the dam.
	for i in 34:
		var s := 1.0 if i % 2 else -1.0
		var x := -130.0 + (i / 2) * 25.0 + kit.rng.randf_range(-8, 8)
		var high := kit.rng.randf_range(34, 62) * (1.25 if x < 0.0 else 0.8)
		kit.boulder(land, Transform3D(Basis(Vector3.UP, kit.rng.randf() * TAU), Vector3(x, 0, s * kit.rng.randf_range(125, 170))), Vector3(high * 1.3, high, high * 1.1), Color.WHITE, false, 3)
	for i in 12:
		var a := PI * (0.55 + 0.9 * i / 11.0)
		var high := kit.rng.randf_range(80, 140)
		kit.boulder(land, Transform3D(Basis(Vector3.UP, a), Vector3(cos(a) * 340.0, 0, sin(a) * 340.0)), Vector3(high * 1.3, high, high), Color.WHITE, false, 3)
	var leaves := ArenaKit.surface({metallic = 0.0, roughness = 0.95, wear = 0.0, grime = 0.6, bevel = 0.0, ground_shade = -100.0})
	var trees: Array[Transform3D] = []
	for i in 260:
		var s := 1.0 if i % 2 else -1.0
		trees.append(Transform3D(Basis(Vector3.UP, kit.rng.randf() * TAU).scaled(Vector3.ONE * kit.rng.randf_range(0.8, 1.6)), Vector3(kit.rng.randf_range(-60, 190), HIGH + 2.0, s * kit.rng.randf_range(62, 112))))
	kit.scatter(leaves, trees, func(sub: ArenaKit) -> void:
		sub.cylinder(leaves, Transform3D(Basis.IDENTITY, Vector3(0, 1.5, 0)), 0.35, 0.25, 3.0, Color(0.25, 0.18, 0.12), 6, false)
		for k in 3:
			sub.boulder(leaves, Transform3D(Basis(Vector3.UP, k * 2.0), Vector3(sin(k * 2.0) * 0.7, 4.0 + k * 1.0, cos(k * 2.0) * 0.7)), Vector3(2.3, 1.9, 2.2), Color(0.15, 0.25, 0.09) * (1.0 + k * 0.15), false, 1), "Trees")
	# Power line across the valley.
	for i in 4:
		var foot := Vector3(95.0 + i * 38.0, HIGH, -70.0 + i * 46.0)
		kit.truss(trim, foot, foot + Vector3.UP * 36.0, 2.6, STEEL * 1.4)
		for y: float in [28.0, 33.0]:
			kit.bar(trim, foot + Vector3(-7, y, 0), foot + Vector3(7, y, 0), 0.5, STEEL * 1.4)


func _build_sky() -> void:
	var sun := add_sun(Vector3.ZERO, Color(1.0, 0.93, 0.80), 1.9, 120.0)
	sun.basis = Basis.looking_at(-SUN)
	var env := base_environment(0.95)
	env.background_mode = Environment.BG_SKY
	env.sky = sky_from(preload("res://scripts/arena/shaders/sky_desert.gdshader"), {clouds = ArenaKit.noise(&"clouds"), sun_dir = SUN})
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.fog_light_color = Color(0.66, 0.72, 0.76)
	env.fog_density = 0.0018
	env.ssao_enabled = true
	env.ssao_radius = 1.8
	env.glow_intensity = 0.35
	add_environment(env)
