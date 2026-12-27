extends Arena
## Ruined temple in the jungle. Two carved stone balls lie on a round track about the pyramid and roll half
## a lap each time the torches flare. The pyramid has two steps, with ramps on all four sides.

const HALF := 34.0
const CUT := 14.0
const LOW := Vector3(26, 1.8, 26)
const TOP := Vector3(9.4, 3.6, 9.4)
const RAMP := 6.0
const STAIR := 5.0
const TRACK := 23.5
const BALL := 1.9
const SUN := Vector3(0.55, 0.9, 0.5)

const STONE := Color(0.36, 0.34, 0.27)
const DARK := Color(0.24, 0.24, 0.20)
const MOSS := Color(0.20, 0.30, 0.10)
const GOLD := Color(0.95, 0.62, 0.12)
const FLAME := Color(1.0, 0.42, 0.08)
const TEAL := Color(0.10, 0.95, 0.70)


func spawn_points() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in 8:
		out.append(spawn(Vector3(0, 0, 30.2).rotated(Vector3.UP, (i + 0.5) * TAU / 8)))
	return out


func preview_camera() -> Transform3D:
	var from := Vector3(-19, 21, 39)
	return Transform3D(Basis.looking_at(Vector3(1, 0, -3) - from), from)


func bounds() -> AABB:
	return AABB(Vector3(-HALF, 0, -HALF), Vector3(HALF * 2, 14, HALF * 2))


func _build() -> void:
	var kit := ArenaKit.new(self, 909)
	var slabs := ArenaKit.surface({panel = Vector2(2.6, 2.6), seam = 0.05, metallic = 0.0, roughness = 0.9, wear = 0.3, wear_color = Color(0.62, 0.60, 0.50), grime = 0.9, grime_color = Color(0.09, 0.15, 0.04), bevel = 0.05, ground_shade = -100.0})
	var blocks := ArenaKit.surface({panel = Vector2(1.5, 0.9), seam = 0.05, metallic = 0.0, roughness = 0.9, wear = 0.5, wear_color = Color(0.66, 0.63, 0.52), grime = 1.0, grime_color = Color(0.09, 0.15, 0.04), bevel = 0.08})
	var trim := ArenaKit.surface({metallic = 0.0, roughness = 0.85, wear = 0.6, wear_color = Color(0.68, 0.64, 0.52), grime = 0.8, grime_color = Color(0.10, 0.15, 0.05), bevel = 0.07, ground_shade = -100.0})
	var gold := ArenaKit.surface({metallic = 0.9, roughness = 0.35, wear = 0.3, wear_color = Color(1.0, 0.8, 0.4), grime = 0.5, ground_shade = -100.0})
	var fire := kit.shadowless(ArenaKit.glow(2.0, 0.5))
	_build_floor(kit, slabs, trim)
	_build_pyramid(kit, slabs, blocks, trim, gold)
	_build_ruins(kit, blocks, trim, gold)
	_build_balls(kit, trim, gold)
	_build_walls(kit, blocks, trim, fire)
	_build_jungle(kit, blocks)
	_build_sky(kit)
	kit.finish()


func _build_floor(kit: ArenaKit, slabs: Material, trim: Material) -> void:
	var h := HALF
	var c := HALF - CUT
	kit.polygon(slabs, PackedVector2Array([Vector2(h, c), Vector2(h, -c), Vector2(c, -h), Vector2(-c, -h),
		Vector2(-h, -c), Vector2(-h, c), Vector2(-c, h), Vector2(c, h)]), 0.0, STONE)
	kit.solid_box(Transform3D(Basis.IDENTITY, Vector3(0, -1, 0)), Vector3(HALF * 2 + 6, 2, HALF * 2 + 6))
	# Worn track of the balls between two carved kerbs.
	kit.arc(trim, Vector3(0, 0.012, 0), TRACK - 1.3, TRACK + 1.3, 0, TAU, DARK * 0.8, 72)
	for r: float in [TRACK - BALL - 0.25, TRACK + BALL]:
		kit.arc(trim, Vector3(0, 0.018, 0), r, r + 0.25, 0, TAU, STONE * 1.35, 72)
	for i in 48:
		var a := i * TAU / 48
		kit.arc(trim, Vector3(0, 0.02, 0), TRACK - 1.0, TRACK + 1.0, a, a + 0.018, STONE * 0.9, 1)
	var moss: Array[Transform3D] = []
	var leaf := ArenaKit.surface({metallic = 0.0, roughness = 1.0, wear = 0.0, grime = 0.4, bevel = 0.0, ground_shade = -100.0})
	while moss.size() < 420:
		var at := Vector2(kit.rng.randf_range(-HALF, HALF), kit.rng.randf_range(-HALF, HALF))
		var r := at.length()
		if r < 21.5 or (r > 21.4 and r < 25.6) or absf(at.x) + absf(at.y) > HALF * 2 - CUT:
			continue
		moss.append(Transform3D(Basis(Vector3.UP, kit.rng.randf() * TAU).scaled(Vector3.ONE * kit.rng.randf_range(0.3, 0.8)), Vector3(at.x, 0, at.y)))
	kit.scatter(leaf, moss, func(sub: ArenaKit) -> void:
		for i in 12:
			var lean := Basis(Vector3.UP, i * 2.4) * Vector3(0.24 + 0.02 * i, 0.60 - 0.03 * i, 0)
			var side := lean.cross(Vector3.UP).normalized() * 0.05
			sub.quad(leaf, side, -side, lean, lean, MOSS * 1.5)
			sub.quad(leaf, -side, side, lean, lean, MOSS * 1.5), "Grass")


func _build_pyramid(kit: ArenaKit, slabs: Material, blocks: Material, trim: Material, gold: Material) -> void:
	for step: Vector3 in [LOW, TOP]:
		var foot := 0.0 if step == LOW else LOW.y
		var tall := step.y - foot
		kit.box(blocks, Transform3D(Basis.IDENTITY, Vector3(0, foot + tall * 0.5, 0)), Vector3(step.x, tall, step.z), STONE * 0.95, true, false)
		kit.patch(slabs, Transform3D(Basis.IDENTITY, Vector3(0, step.y + 0.012, 0)), Vector2(step.x, step.z), STONE * 1.1)
		kit.frame(trim, Transform3D(Basis.IDENTITY, Vector3(0, step.y + 0.02, 0)), Vector2(step.x, step.z), 0.5, STONE * 1.35)
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI * 0.5)
		kit.ramp(slabs, blocks, Transform3D(turn, turn * Vector3(0, 0, (LOW.z + RAMP) * 0.5)), Vector3(7.6, LOW.y, RAMP), STONE * 1.05, STONE * 0.8)
		if i % 2 == 0:
			kit.ramp(slabs, blocks, Transform3D(turn, turn * Vector3(0, LOW.y, (TOP.z + STAIR) * 0.5)), Vector3(7.0, TOP.y - LOW.y, STAIR), STONE * 1.05, STONE * 0.8)
		else:
			# Gilded mask on the two steep sides.
			var face := Transform3D(turn, turn * Vector3(0, (LOW.y + TOP.y) * 0.5, TOP.z * 0.5 + 0.03))
			kit.box(gold, face, Vector3(3.4, 1.3, 0.1), GOLD * 0.7)
			for x: float in [-0.8, 0.8]:
				kit.box(trim, face.translated_local(Vector3(x, 0.2, 0.05)), Vector3(0.6, 0.35, 0.08), DARK * 0.4)
			kit.box(trim, face.translated_local(Vector3(0, -0.35, 0.05)), Vector3(1.8, 0.22, 0.08), DARK * 0.4)
		# Short pillars on the corners of the lower step, as cover.
		var corner := turn * Vector3(10.6, LOW.y, 10.6)
		_column(kit, trim, corner, 0.85, 2.6 if i % 2 else 3.6)
	add_charge_pad(kit, trim, DARK, Vector3(0, TOP.y + 0.02, 0), 2.3, TEAL, 6.0, 20.0, 7.0)


func _column(kit: ArenaKit, trim: Material, foot: Vector3, radius: float, tall: float) -> void:
	kit.box(trim, Transform3D(Basis.IDENTITY, foot + Vector3.UP * 0.2), Vector3(radius * 2.5, 0.4, radius * 2.5), STONE * 1.1)
	for i in ceili(tall / 1.2):
		var high := minf(1.2, tall - i * 1.2)
		kit.cylinder(trim, Transform3D(Basis(Vector3.UP, kit.rng.randf()), foot + Vector3.UP * (i * 1.2 + high * 0.5)), radius, radius * 0.94, high - 0.03, STONE * kit.rng.randf_range(0.9, 1.15), 12)
	kit.solid_box(Transform3D(Basis.IDENTITY, foot + Vector3.UP * tall * 0.5), Vector3(radius * 2.0, tall, radius * 2.0))


func _build_ruins(kit: ArenaKit, blocks: Material, trim: Material, gold: Material) -> void:
	for i in 4:
		# Gate in front of each ramp: two columns with a lintel across.
		var turn := Basis(Vector3.UP, i * PI * 0.5)
		for s: float in [-1.0, 1.0]:
			_column(kit, trim, turn * Vector3(s * 4.6, 0, 29.6), 0.9, 5.4)
		kit.box(blocks, Transform3D(turn, turn * Vector3(0, 6.0, 29.6)), Vector3(12.4, 1.2, 2.0), STONE)
		kit.box(gold, Transform3D(turn, turn * Vector3(0, 6.0, 28.55)), Vector3(3.0, 0.8, 0.12), GOLD * 0.8)
		# Broken wall across each corner.
		var diagonal := Basis(Vector3.UP, i * PI * 0.5 + PI * 0.25)
		for k in 4:
			var tall: float = [1.3, 2.7, 2.1, 1.0][(k + i) % 4]
			kit.box(blocks, Transform3D(diagonal, diagonal * Vector3(k * 1.7 - 2.55, tall * 0.5, 31.6)), Vector3(1.7, tall, 1.1), STONE * kit.rng.randf_range(0.85, 1.1), true, false)
		add_charge_pad(kit, trim, DARK, diagonal * Vector3(0, 0, 35.0), 1.5, TEAL, 12.0 + 5.0 * (i % 2), 20.0, 6.0)


func _build_balls(kit: ArenaKit, trim: Material, gold: Material) -> void:
	for i in 2:
		var from := PI * 0.25 + i * PI
		var lamp := kit.shadowless(ArenaKit.glow(1.7)) as ShaderMaterial
		for r: float in [TRACK - BALL - 0.42, TRACK + BALL + 0.3]:
			kit.arc(lamp, Vector3(0, 0.03, 0), r, r + 0.12, from, from + PI, FLAME, 40)
		var model := ArenaKit.model(func(sub: ArenaKit) -> void:
			const RINGS := 10
			for k in RINGS:
				var a := lerpf(-PI * 0.5, PI * 0.5, float(k) / RINGS)
				var b := lerpf(-PI * 0.5, PI * 0.5, float(k + 1) / RINGS)
				var band: bool = k == 4 or k == 5
				sub.cylinder(gold if band else trim, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(-(sin(a) + sin(b)) * 0.5 * BALL, 0, 0)), maxf(cos(a), 0.001) * BALL, maxf(cos(b), 0.001) * BALL,
					(sin(b) - sin(a)) * BALL, GOLD * 0.55 if band else STONE * (1.25 if k % 2 else 0.95), 24, false)
			for side: float in [-1.0, 1.0]:
				sub.cylinder(gold, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(side * BALL * 0.93, 0, 0)), 0.75, 0.75, 0.24, GOLD * 0.7, 16)
			for k in 8:
				var turn := Basis(Vector3.RIGHT, k * TAU / 8)
				sub.box(trim, Transform3D(turn, turn * Vector3(0, BALL * 0.985, 0)), Vector3(0.7, 0.12, 0.42), DARK * 0.6))
		var stone := RollingStone.create(TRACK, BALL, from, 0.5, 9.0, 17.0, model)
		stone.lamp = lamp
		add_hazard(stone)


func _build_walls(kit: ArenaKit, blocks: Material, trim: Material, fire: Material) -> void:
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
		kit.box(blocks, at.translated_local(Vector3(0, 1.7, -1.5)), Vector3(length + 1.4, 3.4, 3.0), STONE * 0.9)
		kit.box(trim, at.translated_local(Vector3(0, 3.5, -1.3)), Vector3(length + 1.6, 0.4, 3.2), STONE * 1.2)
		if i % 2 == 0:
			var stand_at := Transform3D(Basis(along, Vector3.UP, outward), (a + b) * 0.5 + outward * 3.4 + Vector3.UP * 3.2)
			kit.stand(blocks, stand_at, 36.0, 7, people, STONE * 0.9, 1.4, 0.8, 0.7)
			for x: float in [-19.4, 19.4]:
				# Guardian towers at both ends of each stand.
				var foot := stand_at.translated_local(Vector3(x, -3.2, 3.6))
				for k in 4:
					kit.box(blocks, foot.translated_local(Vector3(0, 1.6 + k * 3.0, 0)), Vector3(4.6 - k * 0.8, 3.2, 4.6 - k * 0.8), STONE * (1.0 - k * 0.06))
		else:
			# Snake heads look down from the corners.
			for x: float in [-6.0, 6.0]:
				kit.box(trim, at.translated_local(Vector3(x, 4.4, -1.2)), Vector3(1.5, 1.6, 2.6), STONE)
				kit.box(trim, at.translated_local(Vector3(x, 5.3, -0.7)), Vector3(1.7, 0.5, 2.6), STONE * 1.1)
		for x: float in [-0.5, 0.5]:
			var bowl := at.translated_local(Vector3(x * (length - 3.0), 3.9, -0.8))
			kit.cylinder(trim, bowl.translated_local(Vector3(0, 0.35, 0)), 0.35, 0.8, 0.7, DARK, 10)
			for k in 3:
				kit.cylinder(fire, bowl * Transform3D(Basis(Vector3.UP, k * 2.0) * Basis(Vector3.RIGHT, 0.16 * k), Vector3(0, 1.15 + k * 0.1, 0)), 0.5 - k * 0.12, 0.02, 1.2 + k * 0.4, FLAME.lerp(GOLD, k * 0.3), 7, false)
	kit.crowd(people, [Color(0.70, 0.30, 0.12), Color(0.80, 0.68, 0.45), Color(0.16, 0.42, 0.36), Color(0.75, 0.55, 0.12), Color(0.32, 0.24, 0.18)])


func _build_jungle(kit: ArenaKit, blocks: Material) -> void:
	var leaves := ArenaKit.surface({metallic = 0.0, roughness = 0.95, wear = 0.0, grime = 0.8, bevel = 0.0, ground_shade = -100.0})
	kit.arc(leaves, Vector3(0, -0.2, 0), HALF, 600.0, 0.0, TAU, MOSS * 0.6, 40)
	var places: Array[Transform3D] = []
	for i in 620:
		var a := kit.rng.randf() * TAU
		var reach := 56.0 + 150.0 * pow(kit.rng.randf(), 1.4)
		places.append(Transform3D(Basis(Vector3.UP, kit.rng.randf() * TAU).scaled(Vector3.ONE * kit.rng.randf_range(0.8, 1.7) * (1.0 + (reach - 56.0) * 0.004)), Vector3(sin(a) * reach, -0.5, cos(a) * reach)))
	kit.scatter(leaves, places, func(sub: ArenaKit) -> void:
		sub.cylinder(leaves, Transform3D(Basis.IDENTITY, Vector3(0, 4.5, 0)), 0.6, 0.35, 9.0, Color(0.26, 0.19, 0.12), 7, false)
		for k in 5:
			var a := k * 2.4
			sub.boulder(leaves, Transform3D(Basis(Vector3.UP, a), Vector3(cos(a) * 2.0 * minf(k, 1.0), 9.0 + (k % 3) * 1.1, sin(a) * 2.0 * minf(k, 1.0))), Vector3(3.4, 2.0, 3.2), Color(0.075, 0.17, 0.045) * (1.0 + 0.16 * k), false, 1), "Trees")
	# Other pyramids stand above the trees.
	for p: Vector3 in [Vector3(-90, 0, -170), Vector3(130, 0, -120), Vector3(170, 0, 90), Vector3(-190, 0, 60)]:
		var wide := 62.0
		for k in 7:
			kit.box(blocks, Transform3D(Basis(Vector3.UP, p.x), Vector3(p.x, 4.0 + k * 7.0, p.z)), Vector3(wide, 8, wide), STONE * (0.85 + 0.05 * (k % 2)))
			wide -= 7.5
		kit.box(blocks, Transform3D(Basis(Vector3.UP, p.x), Vector3(p.x, 55.0, p.z)), Vector3(9, 8, 9), STONE * 0.7)
	for i in 12:
		var a := (i + kit.rng.randf_range(-0.3, 0.3)) * TAU / 12
		var reach := kit.rng.randf_range(290, 380)
		var high := kit.rng.randf_range(50, 105)
		kit.boulder(leaves, Transform3D(Basis(Vector3.UP, a), Vector3(sin(a) * reach, 0, cos(a) * reach)), Vector3(high * 1.5, high, high), MOSS * 0.8, false, 3)


func _build_sky(kit: ArenaKit) -> void:
	var sun := add_sun(Vector3.ZERO, Color(1.0, 0.92, 0.74), 2.1, 100.0)
	sun.basis = Basis.looking_at(-SUN)
	for i in 4:
		kit.omni(Basis(Vector3.UP, i * PI * 0.5 + PI * 0.25) * Vector3(0, 6, 35), FLAME, 3.0, 17.0).light_specular = 0.1
	var env := base_environment(0.95)
	env.background_mode = Environment.BG_SKY
	env.sky = sky_from(preload("res://scripts/arena/shaders/sky_desert.gdshader"), {clouds = ArenaKit.noise(&"clouds"), sun_dir = SUN})
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.fog_light_color = Color(0.56, 0.64, 0.62)
	env.fog_density = 0.0021
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.glow_intensity = 0.4
	add_environment(env)
	add_motes("Fireflies", 110, Vector3(34, 4, 34), Vector3(0, 4, 0), Vector3(0.4, 0.3, 0.3), Vector2(0.05, 0.11), Color(1.4, 1.6, 0.5), 9.0)
