extends Arena
## Yard walled in by stacked containers. A ring of conveyor belts runs round it, two more feed the
## shredder in the middle, and a crane carries robots from the ring to the shredder.

const HALF := 29.0
const CUT := 7.0
const LOOP := 20.0
const BELT := 5.0
const BELT_LENGTH := 30.0
const FEED_END := 13.0
const PIT := Vector2(6, 5)
const DECK := Vector3(6, 2.0, 10)
const DECK_X := 11.0
const RAMP := 6.0
const SUN := Vector3(-0.8, 0.55, -0.65)

const CONCRETE := Color(0.33, 0.33, 0.33)
const STEEL := Color(0.30, 0.31, 0.33)
const DARK := Color(0.12, 0.12, 0.13)
const YELLOW := Color(0.92, 0.60, 0.05)
const CYAN := Color(0.10, 0.65, 1.0)
const LIME := Color(0.35, 1.0, 0.18)
const PAINTS: Array[Color] = [Color(0.50, 0.13, 0.08), Color(0.09, 0.24, 0.40), Color(0.62, 0.34, 0.06), Color(0.12, 0.32, 0.22), Color(0.48, 0.48, 0.46), Color(0.32, 0.12, 0.10)]


func spawn_points() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in 4:
		out.append(spawn(Vector3(0, 0, 25.8).rotated(Vector3.UP, i * PI * 0.5)))
	for i in 4:
		out.append(spawn(Vector3(21.6, 0, 21.6).rotated(Vector3.UP, i * PI * 0.5)))
	return out


func preview_camera() -> Transform3D:
	var from := Vector3(-20, 17.5, 33)
	return Transform3D(Basis.looking_at(Vector3(1.5, 0, -3) - from), from)


func bounds() -> AABB:
	return AABB(Vector3(-HALF, 0, -HALF), Vector3(HALF * 2, 14, HALF * 2))


func _build() -> void:
	var kit := ArenaKit.new(self, 707)
	var floor_look := ArenaKit.surface({panel = Vector2(4.5, 4.5), seam = 0.03, metallic = 0.0, roughness = 0.75, wear = 0.2, grime = 0.9, ground_shade = -100.0})
	var trim := ArenaKit.surface({metallic = 0.4, roughness = 0.55, wear = 0.8, wear_color = Color(0.40, 0.22, 0.13), grime = 0.6, bevel = 0.05, ground_shade = -100.0})
	var tread := ArenaKit.surface({panel = Vector2(3, 5), tread = 1.0, metallic = 0.5, roughness = 0.5, wear = 0.6, grime = 0.6, ground_shade = -100.0})
	var ribbed := ArenaKit.surface({panel = Vector2(0.32, 9.0), seam = 0.05, metallic = 0.2, roughness = 0.6, wear = 0.7, wear_color = Color(0.36, 0.19, 0.11), grime = 0.6, bevel = 0.06})
	var stripes := ArenaKit.surface({metallic = 0.2, roughness = 0.6, wear = 0.8, grime = 0.6, stripe = 1.2, bevel = 0.04, ground_shade = -100.0})
	var junk := ArenaKit.surface({panel = Vector2(0.55, 0.4), seam = 0.05, metallic = 0.4, roughness = 0.65, wear = 1.0, wear_color = Color(0.40, 0.21, 0.12), grime = 0.8, ground_shade = -100.0})
	var lamps := kit.shadowless(ArenaKit.glow(1.7))
	_build_floor(kit, floor_look, stripes, trim)
	_build_belts(kit, trim)
	_build_decks(kit, tread, trim, stripes)
	_build_walls(kit, ribbed, trim, lamps)
	_build_piles(kit, junk)
	_build_crane(kit, trim, stripes)
	_build_beyond(kit, ribbed, trim, junk, floor_look, lamps)
	_build_sky(kit)
	kit.finish()


func _build_floor(kit: ArenaKit, floor_look: Material, stripes: Material, trim: Material) -> void:
	var c := HALF - CUT
	var px := PIT.x * 0.5
	var pz := PIT.y * 0.5
	# Drawn in four pieces that leave the pit open. Robots stand on one box.
	kit.polygon(floor_look, PackedVector2Array([Vector2(HALF, c), Vector2(HALF, -c), Vector2(c, -HALF), Vector2(px, -HALF), Vector2(px, HALF), Vector2(c, HALF)]), 0.0, CONCRETE)
	kit.polygon(floor_look, PackedVector2Array([Vector2(-px, HALF), Vector2(-px, -HALF), Vector2(-c, -HALF), Vector2(-HALF, -c), Vector2(-HALF, c), Vector2(-c, HALF)]), 0.0, CONCRETE)
	for s: float in [-1.0, 1.0]:
		kit.patch(floor_look, Transform3D(Basis.IDENTITY, Vector3(0, 0, s * (HALF + pz) * 0.5)), Vector2(PIT.x, HALF - pz), CONCRETE)
	kit.solid_box(Transform3D(Basis.IDENTITY, Vector3(0, -1, 0)), Vector3(HALF * 2 + 6, 2, HALF * 2 + 6))
	# Walls and bottom of the pit.
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI * 0.5)
		var reach := pz if i % 2 == 0 else px
		var width := PIT.x if i % 2 == 0 else PIT.y
		kit.box(trim, Transform3D(turn, turn * Vector3(0, -1.0, reach + 0.1)), Vector3(width, 1.96, 0.2), DARK)
		kit.patch(stripes, Transform3D(turn, turn * Vector3(0, 0.035 if i % 2 == 0 else 0.02, reach + 0.45)), Vector2(width + (0.0 if i % 2 == 0 else 1.8), 0.8), YELLOW)
	kit.patch(trim, Transform3D(Basis.IDENTITY, Vector3(0, -1.9, 0)), PIT, DARK * 0.4)
	add_hazard(Shredder.create(Transform3D.IDENTITY, PIT, trim))


func _build_belts(kit: ArenaKit, trim: Material) -> void:
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI * 0.5)
		_belt(kit, trim, Transform3D(turn, turn * Vector3(LOOP, 0, 0)), Vector2(BELT, BELT_LENGTH), 6.0)
	for i in 2:
		var turn := Basis(Vector3.UP, i * PI)
		var from := FEED_END
		var to := PIT.y * 0.5 + 0.9
		_belt(kit, trim, Transform3D(turn, turn * Vector3(0, 0, (from + to) * 0.5)), Vector2(PIT.x - 0.6, from - to), 4.0)


func _belt(kit: ArenaKit, trim: Material, at: Transform3D, size: Vector2, speed: float) -> void:
	var look := kit.shadowless(ArenaKit.shader(preload("res://scripts/arena/shaders/belt.gdshader"), {grain = ArenaKit.noise(&"grain"), speed = speed}))
	kit.patch(look, at.translated_local(Vector3.UP * Conveyor.LIP), size)
	for s: float in [-1.0, 1.0]:
		kit.patch(trim, at.translated_local(Vector3(s * (size.x * 0.5 + 0.15), 0.025, 0)), Vector2(0.3, size.y + 0.6), YELLOW * 0.8)
		kit.patch(trim, at.translated_local(Vector3(0, 0.025, s * (size.y * 0.5 + 0.15))), Vector2(size.x, 0.3), STEEL * 1.3)
	add_hazard(Conveyor.create(at, size, speed))


func _build_decks(kit: ArenaKit, tread: Material, trim: Material, stripes: Material) -> void:
	for side: float in [-1.0, 1.0]:
		var x := side * DECK_X
		kit.box(tread, Transform3D(Basis.IDENTITY, Vector3(x, DECK.y * 0.5, 0)), DECK, STEEL * 1.2, true, false)
		for end: float in [-1.0, 1.0]:
			var turn := Basis(Vector3.UP, 0.0 if end > 0.0 else PI)
			kit.ramp(tread, trim, Transform3D(turn, Vector3(x, 0, end * (DECK.z + RAMP) * 0.5)), Vector3(DECK.x, DECK.y, RAMP), STEEL * 1.2, DARK * 1.6)
			kit.box(stripes, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x + end * DECK.x * 0.5, DECK.y - 0.16, 0)), Vector3(DECK.z, 0.3, 0.05), YELLOW)
		add_charge_pad(kit, trim, STEEL * 0.8, Vector3(x, DECK.y, 0), 1.9, LIME, 6.0 + (side + 1.0) * 5.0, 20.0, 7.0)


## One container, standing on `at` with its long side along local X.
func _container(kit: ArenaKit, ribbed: Material, trim: Material, at: Transform3D, length: float, paint: Color) -> void:
	kit.box(ribbed, at.translated_local(Vector3(0, 1.3, 0)), Vector3(length - 0.1, 2.5, 2.4), paint)
	for y: float in [0.1, 2.5]:
		for z: float in [-1.18, 1.18]:
			kit.box(trim, at.translated_local(Vector3(0, y, z)), Vector3(length, 0.2, 0.16), paint * 0.75)
	for x: float in [-0.5, 0.5]:
		for z: float in [-1.18, 1.18]:
			kit.box(trim, at.translated_local(Vector3(x * (length - 0.16), 1.3, z)), Vector3(0.2, 2.6, 0.18), paint * 0.75)


func _build_walls(kit: ArenaKit, ribbed: Material, trim: Material, lamps: Material) -> void:
	var c := HALF - CUT
	var points: Array[Vector3] = [Vector3(HALF, 0, c), Vector3(HALF, 0, -c), Vector3(c, 0, -HALF), Vector3(-c, 0, -HALF),
		Vector3(-HALF, 0, -c), Vector3(-HALF, 0, c), Vector3(-c, 0, HALF), Vector3(c, 0, HALF)]
	var people: Array[Transform3D] = []
	for i in 8:
		var a := points[i]
		var b := points[(i + 1) % 8]
		var length := a.distance_to(b)
		var along := (b - a).normalized()
		var outward := along.cross(Vector3.UP)
		var at := Transform3D(Basis(-along, Vector3.UP, -outward), (a + b) * 0.5)
		kit.solid_box(at.translated_local(Vector3(0, 14, -1.5)), Vector3(length + 3.0, 30, 3.0))
		var straight := i % 2 == 0
		var count := 7 if straight else 1
		var each := length / count if straight else length + 1.0
		for level in 2 if straight else 4:
			for k in count:
				var slide := kit.rng.randf_range(0.0, 0.35) if level > 0 else 0.0
				_container(kit, ribbed, trim, at.translated_local(Vector3((k + 0.5) * each - each * count * 0.5, level * 2.6, -1.3 - slide)), each, PAINTS[kit.rng.randi() % PAINTS.size()])
		if straight:
			var stand_at := Transform3D(Basis(along, Vector3.UP, outward), (a + b) * 0.5 + outward * 4.6 + Vector3.UP * 4.6)
			kit.stand(trim, stand_at, 34.0, 6, people, DARK * 1.8)
			kit.box(trim, stand_at.translated_local(Vector3(0, -2.3, 4.0)), Vector3(35, 4.6, 8.4), DARK)
			kit.box(ribbed, stand_at.translated_local(Vector3(0, 9.0, 4.4)), Vector3(36, 0.3, 9.4), STEEL * 0.9)
			kit.box(lamps, stand_at.translated_local(Vector3(0, 8.8, -0.2)), Vector3(34, 0.12, 0.12), Color(1.0, 0.80, 0.55))
			for x: float in [-17.4, 17.4]:
				kit.bar(trim, stand_at * Vector3(x, 0, 8.4), stand_at * Vector3(x, 9, 8.4), 0.4, STEEL)
		else:
			# Flood light mast behind each corner.
			var foot := at.translated_local(Vector3(0, 0, -5.0))
			kit.truss(trim, foot.origin, foot * Vector3(0, 19, 0), 1.4, YELLOW * 0.8)
			for x in 4:
				kit.box(trim, foot.translated_local(Vector3(x * 1.3 - 1.95, 19.4, 0.4)), Vector3(1.1, 1.1, 0.6), DARK * 1.5)
				kit.box(lamps, foot.translated_local(Vector3(x * 1.3 - 1.95, 19.4, 0.72)), Vector3(0.9, 0.9, 0.06), Color(1.0, 0.90, 0.72) * 1.6)
	kit.crowd(people, [Color(0.70, 0.42, 0.12), Color(0.22, 0.30, 0.38), Color(0.62, 0.60, 0.55), Color(0.55, 0.16, 0.10), Color(0.20, 0.22, 0.20)], 0.08)


## Bales of pressed cars.
func _build_piles(kit: ArenaKit, junk: Material) -> void:
	var bale := func(at: Vector3, turn: float) -> void:
		var paint := PAINTS[kit.rng.randi() % PAINTS.size()] * kit.rng.randf_range(0.9, 1.4)
		kit.box(junk, Transform3D(Basis(Vector3.UP, turn), at + Vector3.UP * 0.7), Vector3(2.3, 1.4, 1.6), paint, true)
	for s: float in [-1.0, 1.0]:
		# Behind the start of each feed belt, and along the walls.
		for x: float in [-1.2, 1.2]:
			bale.call(Vector3(x, 0, s * 14.9), kit.rng.randf_range(-0.08, 0.08))
		bale.call(Vector3(0.2, 1.4, s * 14.9), 0.12)
		for t: float in [-1.0, 1.0]:
			for k in 3:
				bale.call(Vector3(t * (11.0 + k * 2.4), 0, s * 28.0), kit.rng.randf_range(-0.05, 0.05))
				if k < 2:
					bale.call(Vector3(t * (12.2 + k * 2.4), 1.4, s * 28.05), kit.rng.randf_range(-0.1, 0.1))


func _build_crane(kit: ArenaKit, trim: Material, stripes: Material) -> void:
	const RAIL := 38.0
	const TOP := 17.0
	var spots: Array[Vector3] = [Vector3(0, 0, -LOOP), Vector3(LOOP, 0, 0), Vector3(0, 0, LOOP), Vector3(-LOOP, 0, 0)]
	var lamp := ArenaKit.glow(1.7)
	var model := ArenaKit.model(func(sub: ArenaKit) -> void:
		sub.cylinder(trim, Transform3D(Basis.IDENTITY, Vector3(0, 0.35, 0)), 2.1, 1.9, 0.7, YELLOW, 24)
		sub.cylinder(trim, Transform3D(Basis.IDENTITY, Vector3(0, -0.12, 0)), 1.8, 2.0, 0.24, STEEL * 1.4, 24)
		sub.cylinder(sub.shadowless(lamp), Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0)), 2.14, 2.14, 0.1, CYAN, 24, false)
		sub.cylinder(trim, Transform3D(Basis.IDENTITY, Vector3(0, 1.0, 0)), 0.8, 0.5, 0.6, DARK * 2.0, 16)
		for i in 3:
			var a := i * TAU / 3
			sub.bar(trim, Vector3(sin(a) * 1.4, 0.7, cos(a) * 1.4), Vector3(0, 2.6, 0), 0.08, DARK * 1.5)
		sub.bar(trim, Vector3(0, 2.6, 0), Vector3(0, TOP - CraneMagnet.HEIGHT, 0), 0.12, DARK)
		sub.box(trim, Transform3D(Basis.IDENTITY, Vector3(0, TOP - CraneMagnet.HEIGHT - 0.2, 0)), Vector3(2.6, 1.0, 2.6), YELLOW * 0.9))
	var magnet := CraneMagnet.create(spots, Vector3.ZERO, 12.0, 24.0, model)
	magnet.lamp = lamp
	magnet.beam = ArenaKit.model(func(sub: ArenaKit) -> void:
		sub.light_shaft(Vector3.ZERO, Vector3.DOWN, CraneMagnet.HEIGHT, CraneMagnet.RADIUS, ArenaKit.beam(CYAN, 0.8, 0.7, 3.0), 0.45))
	magnet.add_child(magnet.beam)
	magnet.bridge = ArenaKit.model(func(sub: ArenaKit) -> void:
		for z: float in [-1.5, 1.5]:
			sub.truss(trim, Vector3(-RAIL, TOP - CraneMagnet.HEIGHT + 1.2, z), Vector3(RAIL, TOP - CraneMagnet.HEIGHT + 1.2, z), 1.3, YELLOW * 0.85, 26)
		for x: float in [-RAIL, RAIL]:
			sub.box(stripes, Transform3D(Basis.IDENTITY, Vector3(x, TOP - CraneMagnet.HEIGHT + 0.9, 0)), Vector3(1.6, 1.6, 5.0), YELLOW))
	magnet.add_child(magnet.bridge)
	for at in spots:
		var ring := kit.shadowless(ArenaKit.glow(1.5)) as ShaderMaterial
		kit.arc(ring, at + Vector3.UP * 0.05, CraneMagnet.RADIUS - 0.22, CraneMagnet.RADIUS, 0, TAU, CYAN, 40)
		for k in 4:
			var turn := Basis(Vector3.UP, k * PI * 0.5 + PI * 0.25)
			kit.patch(ring, Transform3D(turn, at + turn * Vector3(0, 0.05, 3.1)), Vector2(0.2, 1.5), CYAN)
		magnet.rings.append(ring)
	add_hazard(magnet)
	# Rails the bridge runs on.
	for x: float in [-RAIL, RAIL]:
		kit.box(trim, Transform3D(Basis.IDENTITY, Vector3(x, TOP - 0.3, 0)), Vector3(0.9, 0.8, 64), STEEL * 0.9)
		for k in 5:
			kit.truss(trim, Vector3(x, 0, (k - 2) * 15.0), Vector3(x, TOP - 0.7, (k - 2) * 15.0), 1.2, STEEL)


func _build_beyond(kit: ArenaKit, ribbed: Material, trim: Material, junk: Material, ground: Material, lamps: Material) -> void:
	kit.arc(ground, Vector3(0, -0.1, 0), HALF, 600.0, 0.0, TAU, CONCRETE * 0.6, 40)
	# Mountains of scrap.
	for i in 20:
		var a := (i + kit.rng.randf_range(-0.3, 0.3)) * TAU / 20
		var reach := kit.rng.randf_range(72, 120)
		var s := kit.rng.randf_range(9, 17)
		var tint := Color(0.34, 0.22, 0.15).lerp(Color(0.26, 0.27, 0.29), kit.rng.randf())
		kit.boulder(junk, Transform3D(Basis(Vector3.UP, a), Vector3(sin(a) * reach, 0, cos(a) * reach)), Vector3(s * 1.4, s * 0.95, s), tint, false, 3)
	var scraps: Array[Transform3D] = []
	for i in 420:
		var a := kit.rng.randf() * TAU
		var reach := kit.rng.randf_range(60, 118)
		var turn := Basis.from_euler(Vector3(kit.rng.randf(), kit.rng.randf(), kit.rng.randf()) * TAU)
		scraps.append(Transform3D(turn.scaled(Vector3.ONE * kit.rng.randf_range(0.8, 2.4)), Vector3(sin(a) * reach, kit.rng.randf_range(0, 1), cos(a) * reach)))
	kit.scatter(junk, scraps, func(sub: ArenaKit) -> void: sub.box(junk, Transform3D.IDENTITY, Vector3(1.6, 0.5, 1.0), Color(0.30, 0.22, 0.18)), "Scrap")
	# Container stacks, sheds and chimneys further out.
	for i in 26:
		var a := kit.rng.randf() * TAU
		var reach := kit.rng.randf_range(125, 180)
		var at := Transform3D(Basis(Vector3.UP, snappedf(a, PI * 0.5) + 0.2), Vector3(sin(a) * reach, 0, cos(a) * reach))
		for level in 2 + kit.rng.randi() % 4:
			kit.box(ribbed, at.translated_local(Vector3(0, 1.3 + level * 2.6, 0)), Vector3(12, 2.5, 5), PAINTS[kit.rng.randi() % PAINTS.size()])
	for p: Vector3 in [Vector3(-150, 62, -170), Vector3(-126, 50, -186), Vector3(185, 70, -90), Vector3(90, 46, 210), Vector3(-210, 58, 80)]:
		kit.cylinder(trim, Transform3D(Basis.IDENTITY, Vector3(p.x, p.y * 0.5, p.z)), 5.0, 3.2, p.y, Color(0.36, 0.30, 0.28), 16)
		kit.cylinder(trim, Transform3D(Basis.IDENTITY, Vector3(p.x, p.y * 0.86, p.z)), 3.9, 3.7, 5.0, Color(0.55, 0.12, 0.08), 16, false)
		kit.box(lamps, Transform3D(Basis.IDENTITY, Vector3(p.x, p.y + 0.5, p.z)), Vector3.ONE * 1.2, Color(1.0, 0.1, 0.05))
	# Harbour cranes against the light.
	for p: Vector3 in [Vector3(-120, 0, -130), Vector3(-175, 0, -60), Vector3(130, 0, -150)]:
		kit.truss(trim, p, p + Vector3.UP * 52, 4.0, YELLOW * 0.6)
		kit.truss(trim, p + Vector3(-22, 50, 8), p + Vector3(48, 56, -18), 3.0, YELLOW * 0.6)
		kit.bar(trim, p + Vector3(0, 66, 0), p + Vector3(44, 57, -16.5), 0.3, DARK)
		kit.bar(trim, p + Vector3(0, 52, 0), p + Vector3(0, 66, 0), 1.2, YELLOW * 0.6)


func _build_sky(kit: ArenaKit) -> void:
	var sun := add_sun(Vector3.ZERO, Color(1.0, 0.80, 0.60), 1.9, 95.0)
	sun.basis = Basis.looking_at(-SUN)
	kit.omni(Vector3(0, 3.0, 0), Color(1.0, 0.50, 0.20), 2.2, 13.0).light_specular = 0.2
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI * 0.5 + PI * 0.25)
		kit.omni(turn * Vector3(0, 11, 30), Color(1.0, 0.88, 0.70), 2.5, 24.0).light_specular = 0.2
	var env := base_environment(1.0)
	env.background_mode = Environment.BG_SKY
	env.sky = sky_from(preload("res://scripts/arena/shaders/sky_overcast.gdshader"), {clouds = ArenaKit.noise(&"clouds"), sun_dir = SUN})
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.0
	env.fog_light_color = Color(0.50, 0.46, 0.42)
	env.fog_density = 0.0028
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	add_environment(env)
