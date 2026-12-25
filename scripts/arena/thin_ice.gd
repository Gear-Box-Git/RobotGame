extends Arena
## Frozen lake under northern lights. The floor is a honeycomb of slabs in three groups that take
## turns to break away. Slabs of one group never touch, so there is always a way round the holes.

const SIZE := 4.4
const THICK := 0.9
const SHORE := 4
const WALL := 33.0
const PANELS := 24
const WATER := -1.4
const CYCLE := 33.0
const FIRST := 8.0

const WHITE := Color(0.95, 0.97, 1.0)
const WOOD := Color(0.36, 0.23, 0.15)
const RED := Color(0.75, 0.10, 0.08)
const WARM := Color(1.0, 0.62, 0.25)
const TEAL := Color(0.15, 0.95, 0.80)


## Middle of a honeycomb cell in axial coordinates.
static func cell_center(cell: Vector2i) -> Vector3:
	return Vector3(SIZE * sqrt(3.0) * (cell.x + cell.y * 0.5), 0, SIZE * 1.5 * cell.y)


static func ring_of(cell: Vector2i) -> int:
	return maxi(maxi(absi(cell.x), absi(cell.y)), absi(cell.x + cell.y))


## 0 to 2 for slabs that break, -1 for ice that holds.
static func group_of(cell: Vector2i) -> int:
	var ring := ring_of(cell)
	if ring == 0 or ring >= SHORE or (ring == 2 and (cell.x == 0 or cell.y == 0 or cell.x == -cell.y)):
		return -1
	return posmod(cell.x - cell.y, 3)


static func _outline(radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 6:
		var a := (i + 0.5) * TAU / 6
		out.append(Vector2(cos(a), -sin(a)) * radius)
	return out


func spawn_points() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in 8:
		out.append(spawn(Vector3(0, 0, 29.6).rotated(Vector3.UP, i * TAU / 8)))
	return out


func preview_camera() -> Transform3D:
	var from := Vector3(-14, 17, 38)
	return Transform3D(Basis.looking_at(Vector3(1, 0, -4) - from), from)


func bounds() -> AABB:
	return AABB(Vector3(-WALL, 0, -WALL), Vector3(WALL * 2, 14, WALL * 2))


func _build() -> void:
	kill_height = -4.0
	var kit := ArenaKit.new(self, 606)
	var ice := ArenaKit.ice({snow_amount = 0.55})
	var snow := ArenaKit.ice({snow_amount = 2.5})
	var wood := ArenaKit.surface({panel = Vector2(0.4, 30.0), seam = 0.02, metallic = 0.0, roughness = 0.9, wear = 0.3, wear_color = Color(0.58, 0.45, 0.32), grime = 0.4, bevel = 0.03, ground_shade = -100.0})
	var lamps := kit.shadowless(ArenaKit.glow(1.8))
	_build_ice(kit, ice)
	_build_rim(kit, snow, ice, wood, lamps)
	_build_works(kit, wood, snow, lamps)
	_build_wilds(kit, snow)
	_build_sky(kit)
	kit.finish()


func _build_ice(kit: ArenaKit, ice: Material) -> void:
	var paint := ArenaKit.surface({metallic = 0.0, roughness = 0.7, wear = 0.6, wear_color = Color(0.6, 0.8, 0.9), grime = 0.0, ground_shade = -100.0})
	var corners := _outline(SIZE)
	var drawn := _outline(SIZE - 0.05)
	for q in range(-SHORE - 2, SHORE + 3):
		for r in range(-SHORE - 2, SHORE + 3):
			var cell := Vector2i(q, r)
			var ring := ring_of(cell)
			var at := cell_center(cell)
			if ring > SHORE + 2 or at.length() > WALL + SIZE:
				continue
			var group := group_of(cell)
			if group >= 0:
				add_hazard(_make_slab(at, corners, drawn, FIRST + group * CYCLE / 3.0 + ring * 0.15))
				continue
			var placed := PackedVector2Array()
			var solid := PackedVector3Array()
			for i in 6:
				placed.append(drawn[i] + Vector2(at.x, at.z))
				for y: float in [0.0, -THICK * 1.6]:
					solid.append(at + Vector3(corners[i].x, y, corners[i].y))
			kit.prism(ice, ice, placed, -THICK * 1.6, 0.0, WHITE, WHITE, false)
			kit.solid_points(solid)
			if ring == 2:
				if posmod(q - r, 3) == 1:
					# Ice blocks for cover.
					kit.boulder(ice, Transform3D(Basis(Vector3.UP, kit.rng.randf() * TAU), at + Vector3.UP * 0.7), Vector3(1.5, 2.3, 1.4), WHITE)
				else:
					add_charge_pad(kit, paint, Color(0.10, 0.20, 0.28), at, 1.9, TEAL, 5.0 + 6.0 * (hazards.size() % 3), 18.0, 6.0)
	kit.arc(paint, Vector3(0, 0.02, 0), 2.6, 2.85, 0, TAU, RED, 36)
	kit.arc(paint, Vector3(0, 0.02, 0), 0.0, 0.4, 0, TAU, RED, 20)
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	plane.material = ArenaKit.shader(preload("res://scripts/arena/shaders/water.gdshader"), {clouds = ArenaKit.noise(&"clouds")})
	var water := MeshInstance3D.new()
	water.name = "Water"
	water.mesh = plane
	water.position.y = WATER
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)


func _make_slab(at: Vector3, corners: PackedVector2Array, drawn: PackedVector2Array, start: float) -> IceSlab:
	# Darker and clearer than the ice that holds.
	var look := ArenaKit.ice({snow_amount = 0.05, pale = Color(0.34, 0.60, 0.74)})
	var model := ArenaKit.model(func(sub: ArenaKit) -> void:
		sub.prism(look, look, drawn, -THICK, 0.0, WHITE, WHITE, false))
	var slab := IceSlab.create(at, corners, THICK, start, CYCLE, model)
	slab.ice = look
	return slab


## Snow bank around the lake. Its foot hides the wall that keeps robots in.
func _build_rim(kit: ArenaKit, snow: Material, ice: Material, wood: Material, lamps: Material) -> void:
	for i in PANELS:
		var turn := Basis(Vector3.UP, i * TAU / PANELS)
		# Wide enough to close the gaps between the outer ends as well.
		kit.solid_box(Transform3D(turn, turn * Vector3(0, 10, WALL + 10.0)), Vector3(14.5, 40, 20))
		kit.solid_box(Transform3D(turn, turn * Vector3(0, -1, WALL + 0.0)), Vector3(9, 2, 6))
	const STEPS := 96
	var profile: Array[Vector2] = [Vector2(WALL - 0.3, -0.1), Vector2(WALL + 1.6, 1.5), Vector2(WALL + 4.0, 2.4), Vector2(WALL + 9.0, 2.9), Vector2(75, 4.5), Vector2(160, 7), Vector2(700, 9)]
	var bumps := PackedFloat32Array()
	for i in STEPS * profile.size():
		bumps.append(kit.rng.randf_range(-0.35, 0.35))
	for i in STEPS:
		for k in profile.size() - 1:
			var point := func(step: int, row: int) -> Vector3:
				var bump := bumps[(step % STEPS) * profile.size() + row] if row > 0 else 0.0
				var reach := profile[row].x
				return Vector3(sin(TAU * step / STEPS) * reach, profile[row].y + bump * (1.0 if row < 4 else 3.0), cos(TAU * step / STEPS) * reach)
			kit.quad(snow, point.call(i, k + 1), point.call(i + 1, k + 1), point.call(i + 1, k), point.call(i, k), WHITE)
	# Blocks pushed up at the edge and lantern poles between them.
	for i in PANELS:
		var turn := Basis(Vector3.UP, (i + 0.5) * TAU / PANELS)
		if i % 2:
			var s := kit.rng.randf_range(0.8, 1.7)
			kit.boulder(ice, Transform3D(turn * Basis(Vector3.RIGHT, 0.4), turn * Vector3(kit.rng.randf_range(-1, 1), 1.2, WALL + 1.6)), Vector3(s, s * 1.3, s * 0.7), WHITE, false)
		else:
			var foot := turn * Vector3(0, 1.0, WALL + 1.8)
			var next := Basis(Vector3.UP, TAU * 2.0 / PANELS) * foot
			kit.bar(wood, foot, foot + Vector3.UP * 4.2, 0.18, WOOD)
			var before := foot + Vector3.UP * 4.1
			for b in range(1, 9):
				var t := b / 8.0
				var sag := foot.lerp(next, t) + Vector3.UP * (4.1 - 1.4 * 4.0 * t * (1.0 - t))
				kit.bar(wood, before, sag, 0.03, WOOD * 0.4)
				if b < 8:
					kit.box(lamps, Transform3D(Basis.IDENTITY, sag + Vector3.DOWN * 0.16), Vector3(0.16, 0.24, 0.16), WARM if b % 2 else Color(1.0, 0.30, 0.18))
				before = sag


func _build_works(kit: ArenaKit, wood: Material, snow: Material, lamps: Material) -> void:
	var people: Array[Transform3D] = []
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI * 0.5 + 0.4)
		var at := Transform3D(turn, turn * Vector3(0, 3.6, 41.5))
		kit.stand(wood, at, 18.0, 6, people, WOOD * 1.3)
		kit.box(wood, at.translated_local(Vector3(0, -0.6, 3.9)), Vector3(19, 1.2, 8.6), WOOD * 0.8)
		for x: float in [-9.2, 9.2]:
			for z: float in [-0.2, 8.0]:
				kit.bar(wood, at * Vector3(x, -2, z), at * Vector3(x, 8.4, z), 0.32, WOOD)
		kit.box(wood, at * Transform3D(Basis(Vector3.RIGHT, -0.14), Vector3(0, 8.5, 3.9)), Vector3(20, 0.25, 10), RED)
		kit.box(snow, at * Transform3D(Basis(Vector3.RIGHT, -0.14), Vector3(0, 8.8, 3.9)), Vector3(20.2, 0.36, 10.2), WHITE)
		kit.box(lamps, at.translated_local(Vector3(0, 7.4, -0.8)), Vector3(17, 0.1, 0.1), WARM)
		# Cabin beside each stand.
		var hut := Transform3D(turn * Basis(Vector3.UP, 0.55), turn * Vector3(21, 3.0, 43))
		kit.box(wood, hut.translated_local(Vector3(0, 2.0, 0)), Vector3(7, 4.4, 6), WOOD * 1.1)
		for s: float in [-1.0, 1.0]:
			kit.box(snow, hut * Transform3D(Basis(Vector3.BACK, -s * 0.62), Vector3(s * 2.1, 5.4, 0)), Vector3(5.4, 0.45, 7.2), WHITE)
			kit.box(lamps, hut.translated_local(Vector3(s * 1.9, 2.4, -3.03)), Vector3(1.2, 1.1, 0.06), WARM)
		kit.box(wood, hut.translated_local(Vector3(0, 1.4, -3.04)), Vector3(1.3, 2.6, 0.08), RED)
		kit.box(wood, hut.translated_local(Vector3(2.1, 6.4, 1.4)), Vector3(0.9, 2.6, 0.9), Color(0.25, 0.22, 0.22))
		kit.omni(at * Vector3(0, 6.5, -4.0), WARM, 2.2, 17.0).light_specular = 0.2
	kit.crowd(people, [Color(0.75, 0.15, 0.12), Color(0.15, 0.35, 0.60), Color(0.90, 0.88, 0.82), Color(0.15, 0.45, 0.30), Color(0.90, 0.60, 0.15)], 0.10)


func _build_wilds(kit: ArenaKit, snow: Material) -> void:
	var needles := ArenaKit.surface({metallic = 0.0, roughness = 0.95, wear = 0.0, grime = 0.3, bevel = 0.0, ground_shade = -100.0})
	var places: Array[Transform3D] = []
	for i in 320:
		var a := kit.rng.randf() * TAU
		var reach := kit.rng.randf_range(58, 190)
		places.append(Transform3D(Basis(Vector3.UP, kit.rng.randf() * TAU).scaled(Vector3.ONE * kit.rng.randf_range(0.8, 1.9)), Vector3(sin(a) * reach, 3.0 + (reach - 58) * 0.028, cos(a) * reach)))
	kit.scatter(needles, places, func(sub: ArenaKit) -> void:
		sub.cylinder(needles, Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 0)), 0.3, 0.22, 1.6, WOOD, 6, false)
		for i in 4:
			var tint := Color(0.07, 0.17, 0.14) if i % 2 else Color(0.10, 0.21, 0.18)
			sub.cylinder(needles, Transform3D(Basis.IDENTITY, Vector3(0, 2.2 + i * 1.35, 0)), 2.1 - i * 0.45, 0.25, 2.0, tint, 8)
			# Snow lies on the upper part of each tier.
			sub.cylinder(needles, Transform3D(Basis.IDENTITY, Vector3(0, 2.72 + i * 1.35, 0)), 1.25 - i * 0.27, 0.2, 1.05, WHITE * 0.85, 8, false), "Pines")
	# Mountains: a main peak each, with lower ones leaning on it.
	for i in 16:
		var a := (i + kit.rng.randf_range(-0.35, 0.35)) * TAU / 16
		var reach := kit.rng.randf_range(290, 440)
		var high := kit.rng.randf_range(70, 150)
		for k in 4:
			var size := high * (1.0 if k == 0 else kit.rng.randf_range(0.45, 0.75))
			var at := Vector3(sin(a) * reach, size * 0.5, cos(a) * reach)
			if k > 0:
				at += Vector3(kit.rng.randf_range(-0.8, 0.8), 0, kit.rng.randf_range(-0.8, 0.8)) * high
			var lean := Basis(Vector3.UP, kit.rng.randf() * TAU) * Basis(Vector3.RIGHT, kit.rng.randf_range(-0.12, 0.12))
			kit.cylinder(snow, Transform3D(lean, at), size * kit.rng.randf_range(0.7, 1.0), 0.5, size, Color(0.42, 0.50, 0.64) * kit.rng.randf_range(0.8, 1.1), 7, false)


func _build_sky(kit: ArenaKit) -> void:
	add_sun(Vector3(-48, 35, 0), Color(0.68, 0.82, 1.0), 1.15, 95.0)
	kit.omni(Vector3(0, 9, 0), Color(0.45, 0.95, 0.80), 2.0, 26.0).light_specular = 0.3
	var env := base_environment(1.0)
	env.background_mode = Environment.BG_SKY
	env.sky = sky_from(preload("res://scripts/arena/shaders/sky_aurora.gdshader"), {clouds = ArenaKit.noise(&"clouds")})
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.58, 0.82)
	env.ambient_light_energy = 0.75
	env.fog_light_color = Color(0.13, 0.24, 0.34)
	env.fog_density = 0.0035
	env.glow_intensity = 0.6
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	add_environment(env)
	add_motes("Snow", 420, Vector3(36, 9, 36), Vector3(0, 9, 0), Vector3(0.5, -1.3, 0.2), Vector2(0.04, 0.10), Color(0.95, 0.97, 1.0, 0.9), 12.0)
