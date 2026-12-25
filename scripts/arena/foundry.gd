extends Arena
## Indoor steel pit, 50 m across: two raised decks with ramps, floor saws between them and a
## crusher in the middle of each wall.

const HALF := 25.0
const CUT := 8.0
const WALL := 3.2
const DECK := Vector3(8, 1.6, 10)
const DECK_X := 12.5
const RAMP := 7.0
const HALL := 44.0
const ROOF := 23.0

const STEEL := Color(0.30, 0.31, 0.335)
const DARK := Color(0.13, 0.135, 0.15)
const YELLOW := Color(0.92, 0.62, 0.05)
const RUST := Color(0.36, 0.20, 0.13)
const EMBER := Color(1.0, 0.42, 0.10)
const WARN_RED := Color(1.0, 0.05, 0.015)


func spawn_points() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for at: Vector3 in [Vector3(-19.5, 0, 13), Vector3(19.5, 0, -13), Vector3(19.5, 0, 13), Vector3(-19.5, 0, -13),
			Vector3(0, 0, 16), Vector3(0, 0, -16), Vector3(-DECK_X, DECK.y, 0), Vector3(DECK_X, DECK.y, 0)]:
		out.append(spawn(at))
	return out


func preview_camera() -> Transform3D:
	var from := Vector3(21, 13.5, 27)
	return Transform3D(Basis.looking_at(Vector3(-1.5, 1.0, -3) - from), from)


func bounds() -> AABB:
	return AABB(Vector3(-HALF, 0, -HALF), Vector3(HALF * 2, 12, HALF * 2))


static func outline(half: float, cut: float) -> PackedVector2Array:
	var h := half
	var c := half - cut
	return PackedVector2Array([Vector2(h, c), Vector2(h, -c), Vector2(c, -h), Vector2(-c, -h),
		Vector2(-h, -c), Vector2(-h, c), Vector2(-c, h), Vector2(c, h)])


func _build() -> void:
	var kit := ArenaKit.new(self, 101)
	var plate := ArenaKit.surface({panel = Vector2(3.6, 3.6), bolts = 1.0, metallic = 0.55, roughness = 0.5, wear = 0.45, grime = 0.75, ground_shade = -100.0})
	var tread := ArenaKit.surface({panel = Vector2(4, 5), tread = 1.0, metallic = 0.6, roughness = 0.48, wear = 0.6, grime = 0.5, ground_shade = -100.0})
	var wall := ArenaKit.surface({panel = Vector2(2.8, 3.2), bolts = 1.0, metallic = 0.5, roughness = 0.55, wear = 0.6, grime = 0.7})
	var trim := ArenaKit.surface({metallic = 0.4, roughness = 0.5, wear = 0.8, grime = 0.5, bevel = 0.06, ground_shade = -100.0})
	var stripes := ArenaKit.surface({metallic = 0.2, roughness = 0.55, wear = 0.7, grime = 0.55, stripe = 1.3, bevel = 0.05, ground_shade = -100.0})
	var hall := kit.shadowless(ArenaKit.surface({panel = Vector2(5.5, 4.0), metallic = 0.2, roughness = 0.8, wear = 0.15, grime = 0.9, ground_shade = -100.0}))
	var lamps := kit.shadowless(ArenaKit.glow(3.0))
	var molten := kit.shadowless(ArenaKit.shader(preload("res://scripts/arena/shaders/molten.gdshader"), {clouds = ArenaKit.noise(&"clouds")}))
	var stream := kit.shadowless(ArenaKit.shader(preload("res://scripts/arena/shaders/molten.gdshader"), {clouds = ArenaKit.noise(&"clouds"), flow = Vector2(0.0, 0.35), heat = 1.6}))
	var windows := kit.shadowless(ArenaKit.shader(preload("res://scripts/arena/shaders/hall_window.gdshader"), {clouds = ArenaKit.noise(&"clouds")}))

	_build_floor(kit, plate, tread, trim, stripes)
	_build_walls(kit, wall, trim, stripes, lamps)
	_build_hall(kit, hall, trim, lamps, molten, stream, windows)
	_build_stands(kit, hall)
	_build_saws(kit, trim, stripes)
	_build_crushers(kit, trim, stripes)
	_build_lights(kit)
	kit.finish()


func _build_floor(kit: ArenaKit, plate: Material, tread: Material, trim: Material, stripes: Material) -> void:
	kit.polygon(plate, outline(HALF, CUT), 0.0, STEEL)
	kit.solid_box(Transform3D(Basis.IDENTITY, Vector3(0, -1, 0)), Vector3(HALF * 2 + 6, 2, HALF * 2 + 6))
	for side: float in [-1.0, 1.0]:
		var x := side * DECK_X
		kit.box(tread, Transform3D(Basis.IDENTITY, Vector3(x, DECK.y * 0.5, 0)), DECK, STEEL * 1.15, true, false)
		for end: float in [-1.0, 1.0]:
			var turn := Basis(Vector3.UP, 0.0 if end > 0.0 else PI)
			kit.ramp(tread, trim, Transform3D(turn, Vector3(x, 0, end * (DECK.z + RAMP) * 0.5)), Vector3(DECK.x, DECK.y, RAMP), STEEL * 1.15, DARK * 1.6)
			# Painted toe so the start of the slope is easy to see.
			kit.patch(stripes, Transform3D(turn, Vector3(x, 0.02, end * (DECK.z * 0.5 + RAMP + 0.45))), Vector2(DECK.x, 0.7), YELLOW)
			kit.box(stripes, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x + end * DECK.x * 0.5, DECK.y - 0.16, 0)), Vector3(DECK.z, 0.3, 0.05), YELLOW)
		kit.frame(trim, Transform3D(Basis.IDENTITY, Vector3(x, DECK.y + 0.02, 0)), Vector2(DECK.x - 1.0, DECK.z - 1.0), 0.14, YELLOW * 0.9)
	# Worn paint: centre circle and lane marks.
	var white := Color(0.62, 0.61, 0.58)
	for r: Vector2 in [Vector2(6.1, 6.35)]:
		kit.arc(trim, Vector3(0, 0.02, 0), r.x, r.y, 0.0, TAU, white * 0.8, 40)


func _build_walls(kit: ArenaKit, wall: Material, trim: Material, stripes: Material, lamps: Material) -> void:
	var points := outline(HALF, CUT)
	for i in points.size():
		var a := Vector3(points[i].x, 0, points[i].y)
		var b := Vector3(points[(i + 1) % 8].x, 0, points[(i + 1) % 8].y)
		var length := a.distance_to(b)
		var along := (b - a).normalized()
		var outward := along.cross(Vector3.UP)
		# Local +Z looks into the pit.
		var xf := Transform3D(Basis(-along, Vector3.UP, -outward), (a + b) * 0.5)
		kit.box(wall, xf * Transform3D(Basis.IDENTITY, Vector3(0, WALL * 0.5, -0.6)), Vector3(length + 0.5, WALL, 1.2), STEEL * 1.15)
		kit.solid_box(xf * Transform3D(Basis.IDENTITY, Vector3(0, 14, -1.5)), Vector3(length + 3.0, 30, 3.0))
		kit.box(trim, xf * Transform3D(Basis.IDENTITY, Vector3(0, WALL + 0.12, -0.55)), Vector3(length + 0.45, 0.24, 1.5), RUST * 1.2)
		kit.box(stripes, xf * Transform3D(Basis.IDENTITY, Vector3(0, WALL - 0.32, 0.03)), Vector3(length, 0.42, 0.06), YELLOW)
		kit.box(trim, xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.14, 0.04)), Vector3(length, 0.28, 0.08), DARK)
		var posts := int(length / 2.8)
		for p in posts + 1:
			var x := lerpf(-length * 0.5, length * 0.5, float(p) / posts)
			kit.box(trim, xf * Transform3D(Basis.IDENTITY, Vector3(x, WALL * 0.5 - 0.2, 0.06)), Vector3(0.24, WALL - 0.6, 0.12), DARK * 1.4)
			kit.box(trim, xf * Transform3D(Basis(Vector3.RIGHT, 0.18), Vector3(x, WALL + 1.5, -0.35)), Vector3(0.12, 2.9, 0.12), DARK * 1.5)
			if p < posts and p % 2 == 0:
				var mid := x + length / posts * 0.5
				kit.box(lamps, xf * Transform3D(Basis.IDENTITY, Vector3(mid, WALL - 0.75, 0.05)), Vector3(1.1, 0.07, 0.05), Color(1.0, 0.72, 0.42))
		for r in 4:
			kit.box(trim, xf * Transform3D(Basis.IDENTITY, Vector3(0, WALL + 0.75 + r * 0.7, -0.44 + r * 0.125)), Vector3(length, 0.035, 0.035), Color(0.5, 0.5, 0.52))


func _build_stands(kit: ArenaKit, hall: Material) -> void:
	var people: Array[Transform3D] = []
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI * 0.5)
		for half: float in [-1.0, 1.0]:
			kit.stand(hall, Transform3D(turn, turn * Vector3(half * 11.6, WALL, HALF + 1.6)), 12.0, 7, people, DARK * 1.5)
		# Floor behind the wall and the skirt under the stands.
		kit.box(hall, Transform3D(turn, turn * Vector3(0, WALL * 0.5 - 0.1, HALF + 9)), Vector3(HALL * 2, WALL - 0.2, 15.6), DARK)
	kit.crowd(people, [Color(0.75, 0.30, 0.12), Color(0.20, 0.24, 0.32), Color(0.55, 0.52, 0.48), Color(0.62, 0.42, 0.10), Color(0.14, 0.15, 0.18), Color(0.35, 0.10, 0.09)], 0.12)


func _build_hall(kit: ArenaKit, hall: Material, trim: Material, lamps: Material, molten: Material, stream: Material, windows: Material) -> void:
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI * 0.5)
		var at := func(x: float, y: float, z: float) -> Vector3: return turn * Vector3(x, y, z)
		kit.quad(hall, at.call(HALL, 0, HALL), at.call(-HALL, 0, HALL), at.call(-HALL, ROOF, HALL), at.call(HALL, ROOF, HALL), RUST * 0.75)
		for i in 7:
			var x := (i - 3) * 11.5
			kit.quad(windows, at.call(x + 2.6, 10, HALL - 0.1), at.call(x - 2.6, 10, HALL - 0.1), at.call(x - 2.6, 20, HALL - 0.1), at.call(x + 2.6, 20, HALL - 0.1))
			kit.box(hall, Transform3D(turn, at.call(x + 5.75, ROOF * 0.5, HALL - 0.7)), Vector3(1.0, ROOF, 1.4), DARK * 1.3)
		# Blast furnace behind each cut corner, pouring into a trough.
		var diag := Basis(Vector3.UP, side * PI * 0.5 + PI * 0.25)
		var spot_at := diag * Vector3(0, 0, 39.5)
		kit.cylinder(hall, Transform3D(diag, spot_at + Vector3.UP * 7), 6.0, 4.6, 14.0, RUST * 1.1, 20)
		kit.cylinder(hall, Transform3D(diag, spot_at + Vector3.UP * 17), 4.6, 2.4, 6.0, DARK * 1.4, 20)
		for ring: float in [4.2, 8.6, 13.4]:
			kit.cylinder(trim, Transform3D(diag, spot_at + Vector3.UP * ring), 6.35 - ring * 0.1, 6.35 - ring * 0.1, 0.45, DARK * 1.6, 20)
		var face := func(x: float, y: float, z: float) -> Vector3: return diag * Vector3(x, y, 39.5 - z)
		kit.box(trim, Transform3D(diag, face.call(0, 9.6, 5.3)), Vector3(4.4, 4.0, 1.6), DARK * 1.3)
		kit.quad(molten, face.call(1.5, 8.2, 6.15), face.call(-1.5, 8.2, 6.15), face.call(-1.1, 11.0, 6.15), face.call(1.1, 11.0, 6.15))
		kit.box(trim, Transform3D(diag, face.call(0, 8.0, 7.0)), Vector3(3.4, 0.3, 2.0), DARK * 1.4)
		kit.quad(stream, face.call(0.6, 4.6, 8.05), face.call(-0.6, 4.6, 8.05), face.call(-0.8, 8.2, 8.0), face.call(0.8, 8.2, 8.0))
		kit.box(trim, Transform3D(diag, face.call(0, 4.0, 8.0)), Vector3(9.0, 1.3, 2.8), DARK * 1.2)
		kit.patch(molten, Transform3D(diag, face.call(0, 4.68, 8.0)), Vector2(8.4, 2.2))
	kit.quad(hall, Vector3(-HALL, ROOF, -HALL), Vector3(HALL, ROOF, -HALL), Vector3(HALL, ROOF, HALL), Vector3(-HALL, ROOF, HALL), DARK * 0.8)
	for i in 5:
		var z := (i - 2) * 13.0
		kit.truss(trim, Vector3(-HALL, 18.6, z), Vector3(HALL, 18.6, z), 1.5, DARK * 1.7, 22)
	for x: float in [-20.0, 20.0]:
		kit.truss(trim, Vector3(x, 20.3, -HALL), Vector3(x, 20.3, HALL), 1.3, DARK * 1.7, 20)
	# Travelling crane with a ladle.
	kit.box(trim, Transform3D(Basis.IDENTITY, Vector3(0, 17.0, -8)), Vector3(60, 1.1, 1.3), YELLOW * 0.75)
	kit.box(trim, Transform3D(Basis.IDENTITY, Vector3(-9, 16.2, -8)), Vector3(3.2, 1.2, 2.6), DARK * 1.6)
	for x: float in [-9.8, -8.2]:
		kit.bar(trim, Vector3(x, 15.6, -8), Vector3(x, 12.6, -8), 0.08, Color(0.5, 0.5, 0.5))
	kit.cylinder(trim, Transform3D(Basis.IDENTITY, Vector3(-9, 11.6, -8)), 1.1, 1.5, 2.2, RUST * 1.3, 16)
	kit.cylinder(molten, Transform3D(Basis.IDENTITY, Vector3(-9, 12.72, -8)), 1.3, 1.3, 0.06, Color.WHITE, 16)
	var shaft := ArenaKit.beam(Color(1.0, 0.86, 0.68), 0.11, 1.8)
	for x: float in [-13.0, 13.0]:
		for z: float in [-13.0, 13.0]:
			kit.cylinder(trim, Transform3D(Basis.IDENTITY, Vector3(x, 17.0, z)), 0.95, 0.45, 0.9, DARK * 1.5, 14)
			kit.cylinder(lamps, Transform3D(Basis.IDENTITY, Vector3(x, 16.5, z)), 0.8, 0.8, 0.06, Color(1.0, 0.86, 0.66), 14)
			kit.light_shaft(Vector3(x, 16.5, z), Vector3.DOWN, 13.5, 6.0, shaft)


func _build_saws(kit: ArenaKit, steel: Material, stripes: Material) -> void:
	var pit := ArenaKit.surface({metallic = 0.0, roughness = 1.0, wear = 0.0, bevel = 0.0, ground_shade = -100.0})
	# Start time, then one or two slots that work together.
	var groups: Array = [
		[7.0, [Transform3D(Basis.IDENTITY, Vector3.ZERO)]],
		[12.0, [Transform3D(Basis.IDENTITY, Vector3(0, 0, 9)), Transform3D(Basis.IDENTITY, Vector3(0, 0, -9))]],
		[16.5, [Transform3D(Basis.IDENTITY, Vector3(-11.5, 0, 18.5)), Transform3D(Basis.IDENTITY, Vector3(11.5, 0, -18.5))]],
	]
	for group: Array in groups:
		var lamp := kit.shadowless(ArenaKit.glow(1.7)) as ShaderMaterial
		for at: Transform3D in group[1]:
			var length := 7.0
			kit.patch(stripes, at.translated_local(Vector3(0, 0.02, 0)), Vector2(length + 1.6, 1.7), YELLOW)
			kit.patch(steel, at.translated_local(Vector3(0, 0.03, 0)), Vector2(length + 0.6, 0.8), DARK * 1.7)
			kit.patch(pit, at.translated_local(Vector3(0, 0.04, 0)), Vector2(length, 0.3), Color(0.004, 0.004, 0.005))
			for side: float in [-1.0, 1.0]:
				kit.patch(lamp, at.translated_local(Vector3(0, 0.045, side * 0.29)), Vector2(length, 0.1), WARN_RED)
				kit.patch(lamp, at.translated_local(Vector3(side * (length * 0.5 + 0.18), 0.045, 0)), Vector2(0.14, 0.68), WARN_RED)
			var saw := FloorSaw.create(at, length, group[0], 14.0, steel)
			saw.lamp = lamp
			add_hazard(saw)


func _build_crushers(kit: ArenaKit, trim: Material, stripes: Material) -> void:
	var head := Vector3(6, 2.5, 1.6)
	var stroke := 3.6
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI * 0.5)
		var at := Transform3D(turn, turn * Vector3(0, 0, HALF))
		var lamp := kit.shadowless(ArenaKit.glow(1.7)) as ShaderMaterial
		# Painted strike zone and the frame around the opening.
		kit.frame(stripes, at * Transform3D(Basis.IDENTITY, Vector3(0, 0.02, -stroke * 0.5 - 0.1)), Vector2(head.x + 0.8, stroke + 0.4), 0.4, YELLOW)
		for s: float in [-1.0, 1.0]:
			kit.box(trim, at * Transform3D(Basis.IDENTITY, Vector3(s * (head.x * 0.5 + 0.45), 1.6, -0.05)), Vector3(0.7, 3.2, 0.24), RUST)
			kit.box(lamp, at * Transform3D(Basis.IDENTITY, Vector3(s * (head.x * 0.5 + 0.45), 1.75, -0.18)), Vector3(0.22, 1.7, 0.08), WARN_RED)
		# Machine housing above, between the stands.
		kit.box(trim, at * Transform3D(Basis.IDENTITY, Vector3(0, 4.7, 3.4)), Vector3(8.4, 3.0, 5.2), RUST * 0.9)
		kit.box(stripes, at * Transform3D(Basis.IDENTITY, Vector3(0, 6.05, 0.76)), Vector3(8.4, 0.34, 0.1), YELLOW)
		kit.box(lamp, at * Transform3D(Basis.IDENTITY, Vector3(0, 4.9, 0.77)), Vector3(3.4, 0.5, 0.1), WARN_RED)
		for s: float in [-2.6, 2.6]:
			kit.cylinder(trim, at * Transform3D(Basis.IDENTITY, Vector3(s, 7.4, 3.4)), 0.7, 0.7, 2.6, DARK * 1.8, 14)
		var node := ArenaKit.model(func(sub: ArenaKit) -> void:
			sub.box(trim, Transform3D.IDENTITY, head, DARK * 1.9)
			sub.box(stripes, Transform3D(Basis.IDENTITY, Vector3(0, 0, -head.z * 0.5 - 0.02)), Vector3(head.x - 0.7, head.y - 0.7, 0.05), YELLOW)
			for x in 3:
				for y: float in [-0.62, 0.62]:
					sub.box(trim, Transform3D(Basis.IDENTITY, Vector3((x - 1) * 1.9, y, -head.z * 0.5 - 0.07)), Vector3(0.9, 0.5, 0.14), DARK * 1.4)
			for x: float in [-1.7, 1.7]:
				sub.cylinder(trim, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x, 0, head.z * 0.5 + 2.0)), 0.36, 0.36, 4.0, Color(0.7, 0.71, 0.74), 14, false))
		var crusher := Crusher.create(at, head, stroke, 9.0 + side * 3.5, 14.0, node)
		var rods := BoxShape3D.new()
		rods.size = Vector3(4.2, 0.8, 3.0)
		crusher.add_shape(rods, Transform3D(Basis.IDENTITY, Vector3(0, 0, head.z * 0.5 + 1.5)))
		crusher.lamp = lamp
		add_hazard(crusher)


func _build_lights(kit: ArenaKit) -> void:
	add_sun(Vector3(-68, 28, 0), Color(0.93, 0.95, 1.0), 1.5, 70.0).shadow_opacity = 0.72
	for side in 4:
		var at := Basis(Vector3.UP, side * PI * 0.5 + PI * 0.25) * Vector3(0, 7.0, 29.5)
		kit.omni(at, EMBER, 7.0, 18.0)
	var env := base_environment(1.05)
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.025, 0.025)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.50, 0.56, 0.70)
	env.ambient_light_energy = 0.8
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_light_color = Color(0.36, 0.23, 0.16)
	env.fog_density = 0.006
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.0
	add_environment(env)

	var embers := GPUParticles3D.new()
	embers.name = "Embers"
	embers.amount = 90
	embers.lifetime = 7.0
	embers.preprocess = 7.0
	embers.visibility_aabb = AABB(Vector3(-30, -8, -30), Vector3(60, 20, 60))
	embers.position.y = 6.0
	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = Vector3(26, 5, 26)
	motion.gravity = Vector3(0, 0.25, 0)
	motion.initial_velocity_min = 0.2
	motion.initial_velocity_max = 0.7
	motion.turbulence_enabled = true
	motion.turbulence_noise_strength = 0.6
	motion.scale_min = 0.4
	embers.process_material = motion
	var spark := QuadMesh.new()
	spark.size = Vector2(0.05, 0.05)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.albedo_color = Color(3.0, 1.1, 0.25)
	spark.material = look
	embers.draw_pass_1 = spark
	add_child(embers)
