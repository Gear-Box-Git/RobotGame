extends Arena
## Night circuit: a raised plaza with four ramps, kicker ramps on the outer lane fed by boost
## pads, and charge pads that refill energy on a timetable.

const HALF := 32.0
const CUT := 10.0
const WALL := 1.5
const PLAZA := Vector3(12, 2.0, 12)
const RAMP := 8.0
const RAMP_W := 7.4
const KICK := Vector3(7.6, 1.7, 6.4)
const PILLAR := 11.6

const CYAN := Color(0.0, 0.72, 1.0)
const PINK := Color(1.0, 0.06, 0.62)
const LIME := Color(0.35, 1.0, 0.18)
const AMBER := Color(1.0, 0.52, 0.04)
const SHELL := Color(0.15, 0.16, 0.24)


func spawn_points() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in 8:
		out.append(spawn(Vector3(0, 0, 20.0).rotated(Vector3.UP, (i + 0.5) * TAU / 8)))
	return out


func preview_camera() -> Transform3D:
	var from := Vector3(23, 15.5, 38)
	return Transform3D(Basis.looking_at(Vector3(-2, -0.5, -4) - from), from)


func bounds() -> AABB:
	return AABB(Vector3(-HALF, 0, -HALF), Vector3(HALF * 2, 14, HALF * 2))


func _build() -> void:
	var kit := ArenaKit.new(self, 404)
	var shell := ArenaKit.surface({panel = Vector2(2.0, 2.0), seam = 0.012, metallic = 0.45, roughness = 0.34, wear = 0.2, wear_color = Color(0.25, 0.27, 0.35), grime = 0.3, ground_shade = -100.0})
	var trim := kit.mirrored(kit.shadowless(ArenaKit.glow(1.25)))
	var beat := kit.mirrored(kit.shadowless(ArenaKit.glow(1.4, 0.7)))
	_build_floor(kit, trim)
	_build_plaza(kit, shell, trim, beat)
	_build_circuit(kit, shell, trim, beat)
	_build_walls(kit, shell, trim, beat)
	_build_pads(kit, shell)
	_build_city(kit)
	_build_sky(kit)
	kit.finish()


func _build_floor(kit: ArenaKit, trim: Material) -> void:
	var h := HALF
	var c := HALF - CUT
	var outline := PackedVector2Array([Vector2(h, c), Vector2(h, -c), Vector2(c, -h), Vector2(-c, -h),
		Vector2(-h, -c), Vector2(-h, c), Vector2(-c, h), Vector2(c, h)])
	var floor_look := ArenaKit.shader(preload("res://scripts/arena/shaders/neon_floor.gdshader"),
		{clouds = ArenaKit.noise(&"clouds"), grain = ArenaKit.noise(&"grain"), extent = HALF})
	kit.polygon(kit.shadowless(floor_look), outline, 0.0)
	kit.solid_box(Transform3D(Basis.IDENTITY, Vector3(0, -1, 0)), Vector3(HALF * 2 + 6, 2, HALF * 2 + 6))
	kit.arc(trim, Vector3(0, 0.02, 0), 22.6, 22.75, 0, TAU, CYAN * 0.8, 64)


func _build_plaza(kit: ArenaKit, shell: Material, trim: Material, beat: Material) -> void:
	var top := PLAZA.y
	var half := PLAZA.x * 0.5
	kit.box(shell, Transform3D(Basis.IDENTITY, Vector3(0, top * 0.5, 0)), PLAZA, SHELL * 1.5, true, false)
	kit.frame(trim, Transform3D(Basis.IDENTITY, Vector3(0, top + 0.02, 0)), Vector2(PLAZA.x, PLAZA.z), 0.12, PINK)
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI * 0.5)
		var at := Transform3D(turn, turn * Vector3(0, 0, half + RAMP * 0.5))
		kit.ramp(shell, shell, at, Vector3(RAMP_W, top, RAMP), SHELL * 1.7, SHELL * 1.2)
		var tilt := Basis(Vector3.RIGHT, atan2(top, RAMP))
		for s: float in [-1.0, 1.0]:
			kit.box(trim, at * Transform3D(tilt, Vector3(s * (RAMP_W * 0.5 - 0.02), top * 0.5 - 0.05, 0)), Vector3(0.1, 0.12, RAMP + 0.2), PINK)
			# Corner strips on the plaza walls.
			kit.box(trim, Transform3D(turn, turn * Vector3(s * (half - 0.05), top * 0.5, half - 0.02)), Vector3(0.12, top - 0.1, 0.12), PINK)
			kit.box(trim, Transform3D(turn, turn * Vector3(s * (half + RAMP_W * 0.5) * 0.5, 0.16, half + 0.02)), Vector3(half - RAMP_W * 0.5 - 0.2, 0.08, 0.06), CYAN)
		for c in 4:
			_chevron(kit, beat, at * Transform3D(tilt, Vector3(0, top * (0.24 + c * 0.17) + 0.03, RAMP * (0.26 - c * 0.17))), 1.5, 0.16, CYAN)


## Arrow painted on a surface, pointing along local -Z.
func _chevron(kit: ArenaKit, mat: Material, at: Transform3D, width: float, thickness: float, color: Color) -> void:
	for s: float in [-1.0, 1.0]:
		var tip := Vector3(0, 0, -width * 0.32)
		var tail := Vector3(s * width * 0.5, 0, width * 0.18)
		var down := Vector3(0, 0, thickness * 1.5)
		if s > 0.0:
			kit.quad(mat, at * (tip + down), at * (tail + down), at * tail, at * tip, color)
		else:
			kit.quad(mat, at * (tail + down), at * (tip + down), at * tip, at * tail, color)


func _build_circuit(kit: ArenaKit, shell: Material, trim: Material, beat: Material) -> void:
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI * 0.5)
		# The kicker leans on the outer wall and throws robots along the lane.
		var lane := HALF - KICK.x * 0.5
		var along := turn * Basis(Vector3.UP, PI * 0.5)
		var at := Transform3D(along, turn * Vector3(0, 0, lane))
		var color := AMBER if i % 2 else CYAN
		kit.ramp(shell, shell, at, KICK, SHELL * 1.7, SHELL * 1.2)
		var tilt := Basis(Vector3.RIGHT, atan2(KICK.y, KICK.z))
		kit.box(trim, at.translated_local(Vector3(0, KICK.y - 0.04, -KICK.z * 0.5 + 0.02)), Vector3(KICK.x - 0.1, 0.12, 0.12), color)
		kit.box(trim, at * Transform3D(tilt, Vector3(KICK.x * 0.5 - 0.02, KICK.y * 0.5 - 0.05, 0)), Vector3(0.1, 0.12, KICK.z), color)
		kit.box(trim, at * Transform3D(tilt, Vector3(-KICK.x * 0.5 + 0.02, KICK.y * 0.5 - 0.05, 0)), Vector3(0.1, 0.12, KICK.z), color)
		# Its back wall is a dead end, so it is marked in red.
		for r in 2:
			kit.box(trim, at.translated_local(Vector3(0, 0.45 + r * 0.55, -KICK.z * 0.5 - 0.02)), Vector3(KICK.x - 0.6, 0.1, 0.05), Color(1.0, 0.05, 0.03))
		for c in 3:
			_chevron(kit, beat, at * Transform3D(tilt, Vector3(0, KICK.y * (0.28 + c * 0.22) + 0.03, KICK.z * (0.22 - c * 0.22))), 2.4, 0.2, color)
		_boost(kit, trim, beat, at.translated_local(Vector3(0, 0, 9.5)), Vector2(5.2, 5.0), color)
		# Pads on the diagonals feed the inner lane.
		var diag := Basis(Vector3.UP, i * PI * 0.5 + PI * 0.25)
		_boost(kit, trim, beat, Transform3D(diag * Basis(Vector3.UP, PI * 0.5), diag * Vector3(0, 0, 23.5)), Vector2(4.2, 4.4), LIME)
		# Pillars give cover halfway between plaza and lane.
		var post := Transform3D(diag, diag * Vector3(0, 0, PILLAR * sqrt(2.0)))
		kit.box(shell, post.translated_local(Vector3(0, 2.3, 0)), Vector3(2.2, 4.6, 2.2), SHELL * 1.4, true)
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				kit.box(trim, post.translated_local(Vector3(x * 1.08, 2.3, z * 1.08)), Vector3(0.12, 4.5, 0.12), PINK if i % 2 else CYAN)
		kit.box(beat, post.translated_local(Vector3(0, 4.66, 0)), Vector3(1.5, 0.12, 1.5), PINK if i % 2 else CYAN)


func _boost(kit: ArenaKit, trim: Material, beat: Material, at: Transform3D, size: Vector2, color: Color) -> void:
	kit.frame(trim, at.translated_local(Vector3(0, 0.03, 0)), size, 0.14, color)
	for c in 4:
		_chevron(kit, beat, at.translated_local(Vector3(0, 0.03, size.y * (0.30 - c * 0.2))), size.x * 0.62, 0.3, color)
	add_hazard(BoostPad.create(at, size))


func _build_walls(kit: ArenaKit, shell: Material, trim: Material, beat: Material) -> void:
	var c := HALF - CUT
	var points: Array[Vector3] = [Vector3(HALF, 0, c), Vector3(HALF, 0, -c), Vector3(c, 0, -HALF), Vector3(-c, 0, -HALF),
		Vector3(-HALF, 0, -c), Vector3(-HALF, 0, c), Vector3(-c, 0, HALF), Vector3(c, 0, HALF)]
	var fence_a := kit.shadowless(ArenaKit.beam(CYAN, 0.10, 0.0, 5.0))
	var fence_b := kit.shadowless(ArenaKit.beam(PINK, 0.11, 0.0, 5.0))
	var screen := kit.mirrored(kit.shadowless(ArenaKit.shader(preload("res://scripts/arena/shaders/screen.gdshader"))))
	var people: Array[Transform3D] = []
	for i in 8:
		var a := points[i]
		var b := points[(i + 1) % 8]
		var length := a.distance_to(b)
		var along := (b - a).normalized()
		var outward := along.cross(Vector3.UP)
		var at := Transform3D(Basis(-along, Vector3.UP, -outward), (a + b) * 0.5)
		var color := CYAN if i % 2 == 0 else PINK
		kit.box(shell, at.translated_local(Vector3(0, WALL * 0.5, -0.5)), Vector3(length + 0.4, WALL, 1.0), SHELL * 1.4)
		kit.solid_box(at.translated_local(Vector3(0, 14, -1.5)), Vector3(length + 2.5, 30, 3.0))
		kit.box(trim, at.translated_local(Vector3(0, WALL + 0.03, -0.1)), Vector3(length, 0.1, 0.16), color)
		kit.box(trim, at.translated_local(Vector3(0, 0.12, 0.02)), Vector3(length, 0.07, 0.06), color)
		var fence := fence_a if i % 2 == 0 else fence_b
		kit.quad(fence, at * Vector3(-length * 0.5, WALL, -0.1), at * Vector3(length * 0.5, WALL, -0.1),
			at * Vector3(length * 0.5, WALL + 5.0, -0.1), at * Vector3(-length * 0.5, WALL + 5.0, -0.1))
		for s: float in [-1.0, 1.0]:
			kit.box(shell, at.translated_local(Vector3(s * length * 0.5, 3.6, -0.5)), Vector3(0.7, 7.2, 0.9), SHELL * 1.6)
			kit.box(beat, at.translated_local(Vector3(s * (length * 0.5 - 0.1), 3.9, 0.0)), Vector3(0.12, 5.6, 0.1), color)
		if i % 2 == 0:
			var stand_at := Transform3D(Basis(Vector3.UP, i * PI * 0.25 + PI * 0.5), (a + b) * 0.5 + outward * 2.6 + Vector3.UP * 0.6)
			kit.stand(shell, stand_at, 42.0, 9, people, SHELL * 1.3, 1.3, 0.75, 0.8)
			kit.box(beat, stand_at.translated_local(Vector3(0, 0.05, -0.1)), Vector3(42, 0.08, 0.08), color)
			kit.box(shell, stand_at.translated_local(Vector3(0, 12.0, 8.0)), Vector3(44, 0.4, 9), SHELL * 1.3)
			kit.box(trim, stand_at.translated_local(Vector3(0, 12.0, 3.4)), Vector3(44, 0.22, 0.14), PINK if color == CYAN else CYAN)
			for x: float in [-21.0, 21.0]:
				kit.box(shell, stand_at.translated_local(Vector3(x, 6, 11)), Vector3(0.9, 12, 0.9), SHELL * 1.6)
		else:
			var side := at.translated_local(Vector3(0, 8.6, -5.0))
			kit.box(shell, side, Vector3(12.6, 6.8, 0.6), SHELL)
			kit.quad(screen, side * Vector3(-6, -3.1, 0.34), side * Vector3(6, -3.1, 0.34), side * Vector3(6, 3.1, 0.34), side * Vector3(-6, 3.1, 0.34))
			for x: float in [-4.5, 4.5]:
				kit.truss(shell, at * Vector3(x, 0, -5.6), at * Vector3(x, 14, -5.6), 1.0, SHELL * 2.0)
	kit.crowd(people, [Color(0.20, 0.16, 0.34), Color(0.10, 0.24, 0.36), Color(0.36, 0.10, 0.28), Color(0.12, 0.12, 0.18), Color(0.05, 0.40, 0.50), Color(0.50, 0.08, 0.32)], 0.5)
	# Light ring hanging over the plaza.
	for r: Vector2 in [Vector2(9.0, 13.0), Vector2(7.0, 14.6)]:
		for i in 48:
			var p := Vector3(sin(i * TAU / 48), 0, cos(i * TAU / 48)) * r.x + Vector3.UP * r.y
			var q := Vector3(sin((i + 1) * TAU / 48), 0, cos((i + 1) * TAU / 48)) * r.x + Vector3.UP * r.y
			kit.bar(trim, p, q, 0.16, PINK if r.x > 8.0 else CYAN)
			kit.bar(shell, p + Vector3.UP * 0.2, q + Vector3.UP * 0.2, 0.34, SHELL)


func _build_pads(kit: ArenaKit, shell: Material) -> void:
	var spots: Array[Vector3] = [Vector3(0, PLAZA.y, 0)]
	for i in 4:
		spots.append(Basis(Vector3.UP, i * PI * 0.5) * Vector3(0, 0, 18.2))
	for i in spots.size():
		var at := spots[i]
		var radius := 2.4 if i == 0 else 1.9
		var lamp := kit.mirrored(kit.shadowless(ArenaKit.glow(1.25))) as ShaderMaterial
		kit.arc(shell, at + Vector3.UP * 0.02, 0.0, radius, 0, TAU, SHELL * 2.0, 28)
		kit.arc(lamp, at + Vector3.UP * 0.04, radius - 0.2, radius, 0, TAU, LIME, 32)
		kit.arc(lamp, at + Vector3.UP * 0.04, radius * 0.5, radius * 0.56, 0, TAU, LIME, 24)
		# Lightning bolt.
		var bolt := func(x: float, z: float) -> Vector3: return at + Vector3(x, 0.04, z) * Vector3(radius * 0.4, 1, radius * 0.4)
		kit.quad(lamp, bolt.call(-0.55, 0.15), bolt.call(0.05, 0.15), bolt.call(0.45, -1.0), bolt.call(-0.05, -1.0), LIME)
		kit.quad(lamp, bolt.call(-0.35, 1.0), bolt.call(0.6, -0.2), bolt.call(0.0, -0.2), bolt.call(-0.35, 1.0), LIME)
		var pad := ChargePad.create(at, radius, 4.0 + (0.0 if i == 0 else 7.0 + (i % 2) * 7.0), 14.0)
		pad.burn = 6.0
		pad.lamp = lamp
		pad.column = ArenaKit.model(func(sub: ArenaKit) -> void:
			var glow := sub.shadowless(ArenaKit.beam(LIME, 0.55, 0.5, 2.0))
			sub.light_shaft(Vector3(0, 0.05, 0), Vector3.UP, 4.0, radius * 0.95, glow, 1.0))
		pad.add_child(pad.column)
		add_hazard(pad)


func _build_city(kit: ArenaKit) -> void:
	var box := BoxMesh.new()
	var look := ArenaKit.shader(preload("res://scripts/arena/shaders/city.gdshader"))
	box.material = look
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.use_custom_data = true
	multi.mesh = box
	multi.instance_count = 260
	for i in multi.instance_count:
		var a := kit.rng.randf() * TAU
		var reach := 125.0 + 300.0 * pow(kit.rng.randf(), 1.3)
		var high := kit.rng.randf_range(14, 42) + 70.0 * pow(kit.rng.randf(), 5.0) + (reach - 125.0) * 0.08
		var size := Vector3(kit.rng.randf_range(10, 22), high, kit.rng.randf_range(10, 22))
		var turn := Basis(Vector3.UP, (kit.rng.randi() % 4) * 0.2 - 0.3)
		multi.set_instance_transform(i, Transform3D(turn.scaled_local(size), Vector3(sin(a) * reach, high * 0.5 - 4.0, cos(a) * reach)))
		multi.set_instance_color(i, [CYAN, PINK, AMBER, Color(0.3, 0.3, 0.9)][kit.rng.randi() % 4])
		multi.set_instance_custom_data(i, Color(kit.rng.randf(), 0, 0))
	kit.add_multimesh(multi, "City")
	# Search lights over the roofs.
	var shaft := ArenaKit.beam(Color(0.45, 0.6, 1.0), 0.16, 2.0)
	for p: Vector3 in [Vector3(-70, 8, -110), Vector3(95, 8, -80), Vector3(-120, 8, 30), Vector3(60, 8, 120)]:
		kit.light_shaft(p, Vector3(-p.x * 0.004, 1, 0.25), 150, 12, shaft)


func _build_sky(kit: ArenaKit) -> void:
	add_sun(Vector3(-62, -35, 0), Color(0.62, 0.70, 1.0), 2.0, 90.0)
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI * 0.5 + PI * 0.25)
		kit.omni(turn * Vector3(0, 5.5, 27), CYAN.lerp(Color.WHITE, 0.15) if i % 2 else PINK.lerp(Color.WHITE, 0.15), 8.0, 24.0).light_specular = 0.0
	kit.spot(Vector3(0, 16, 0), Vector3.ZERO, Color(0.85, 0.80, 1.0), 5.0, 26.0, 48.0)
	var env := base_environment(1.05)
	env.background_mode = Environment.BG_SKY
	env.sky = sky_from(preload("res://scripts/arena/shaders/sky_night.gdshader"), {clouds = ArenaKit.noise(&"clouds")})
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.50, 0.46, 0.80)
	env.ambient_light_energy = 1.1
	env.glow_intensity = 0.9
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.9
	env.fog_light_color = Color(0.10, 0.06, 0.20)
	env.fog_density = 0.004
	add_environment(env)
