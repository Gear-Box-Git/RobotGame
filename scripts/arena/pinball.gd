extends Arena
## Giant pinball table: bumpers throw robots about, boost lanes run up both sides and two flippers guard
## the bottom end. A deck in the middle holds the best charge pad.

const HALF := Vector2(24, 33)
const CUT := 9.0
const RAIL := 1.6
const DECK := Vector3(9, 1.8, 9)
const DECK_Z := 3.0
const RAMP := 6.0
const PIVOT := Vector3(11.5, 0, 19.0)
const ARM := 8.2
## x, z and radius.
const BUMPERS: Array[Vector3] = [Vector3(0, -18, 1.9), Vector3(-7.5, -10.5, 1.9), Vector3(7.5, -10.5, 1.9),
	Vector3(-15.5, -4, 1.4), Vector3(15.5, -4, 1.4), Vector3(-13.5, 11, 1.4), Vector3(13.5, 11, 1.4)]

const NAVY := Color(0.075, 0.085, 0.24)
const CREAM := Color(0.86, 0.78, 0.60)
const RED := Color(1.0, 0.09, 0.05)
const GOLD := Color(1.0, 0.62, 0.08)
const TEAL := Color(0.05, 0.85, 0.80)
const PINK := Color(1.0, 0.12, 0.55)
const LIME := Color(0.35, 1.0, 0.18)
const WOOD := Color(0.34, 0.15, 0.08)
const CHROME := Color(0.70, 0.72, 0.78)


func spawn_points() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for at: Vector2 in [Vector2(7.5, 29), Vector2(20, 5), Vector2(19, -12), Vector2(11.5, -26)]:
		out.append(spawn(Vector3(at.x, 0, at.y)))
		out.append(spawn(Vector3(-at.x, 0, at.y)))
	return out


func preview_camera() -> Transform3D:
	var from := Vector3(0, 33, 45)
	return Transform3D(Basis.looking_at(Vector3(0, 0, 1) - from), from)


func bounds() -> AABB:
	return AABB(Vector3(-HALF.x, 0, -HALF.y), Vector3(HALF.x * 2, 14, HALF.y * 2))


func _outline() -> PackedVector2Array:
	var h := HALF
	return PackedVector2Array([Vector2(h.x, h.y), Vector2(h.x, CUT - h.y), Vector2(h.x - CUT, -h.y), Vector2(CUT - h.x, -h.y), Vector2(-h.x, CUT - h.y), Vector2(-h.x, h.y)])


func _build() -> void:
	var kit := ArenaKit.new(self, 808)
	var paint := ArenaKit.surface({metallic = 0.05, roughness = 0.22, wear = 0.15, wear_color = Color(0.4, 0.4, 0.5), grime = 0.15, bevel = 0.0, ground_shade = -100.0})
	var metal := ArenaKit.surface({metallic = 0.85, roughness = 0.22, wear = 0.3, grime = 0.15, ground_shade = -100.0})
	var wood := ArenaKit.surface({panel = Vector2(30.0, 0.7), seam = 0.01, metallic = 0.0, roughness = 0.35, wear = 0.2, wear_color = Color(0.5, 0.3, 0.18), grime = 0.3, ground_shade = -100.0})
	var lamps := kit.shadowless(ArenaKit.glow(1.4))
	var beat := kit.shadowless(ArenaKit.glow(1.5, 0.8))
	_build_table(kit, paint, lamps, beat)
	_build_walls(kit, wood, metal, lamps, beat)
	_build_deck(kit, paint, metal, lamps, beat)
	_build_bumpers(kit, paint, metal)
	_build_flippers(kit, paint, metal, lamps)
	_build_lanes(kit, lamps, beat)
	_build_hall(kit, wood, paint, lamps)
	_build_sky(kit)
	kit.finish()


func _build_table(kit: ArenaKit, paint: Material, lamps: Material, beat: Material) -> void:
	kit.polygon(paint, _outline(), 0.0, NAVY)
	kit.solid_box(Transform3D(Basis.IDENTITY, Vector3(0, -1, 0)), Vector3(HALF.x * 2 + 6, 2, HALF.y * 2 + 6))
	# Sunburst round the deck.
	var center := Vector3(0, 0.012, DECK_Z)
	for i in 32:
		var a := i * TAU / 32
		kit.arc(paint, center, 7.0, 13.0, a, a + TAU / 64, Color(0.50, 0.08, 0.20) if i % 2 else Color(0.60, 0.32, 0.05), 2)
	kit.arc(paint, center + Vector3.UP * 0.006, 13.0, 13.5, 0, TAU, CREAM, 56)
	kit.arc(paint, center + Vector3.UP * 0.006, 6.7, 7.0, 0, TAU, CREAM, 48)
	# Coloured fields under the top bumpers and at the bottom.
	kit.arc(paint, Vector3(0, 0.012, -13), 0.0, 13.0, PI * 0.5, PI * 1.5, Color(0.16, 0.06, 0.32), 40)
	kit.arc(paint, Vector3(0, 0.02, -13), 12.5, 13.0, PI * 0.5, PI * 1.5, PINK * 0.7, 40)
	kit.arc(paint, Vector3(0, 0.012, 33), 0.0, 9.5, PI * 0.5, PI * 1.5, Color(0.42, 0.05, 0.07), 36)
	kit.arc(paint, Vector3(0, 0.02, 33), 9.1, 9.5, PI * 0.5, PI * 1.5, CREAM, 36)
	# Rows of lamps set into the table.
	for s: float in [-1.0, 1.0]:
		for i in 9:
			var t := i / 8.0
			var at := Vector3(s * lerpf(3.0, 10.0, t), 0.03, lerpf(29.0, 13.5, t))
			kit.arc(beat, at, 0.0, 0.42, 0, TAU, GOLD if i % 2 else RED, 12)
			kit.arc(paint, at + Vector3.DOWN * 0.005, 0.42, 0.56, 0, TAU, CREAM, 12)
		for i in 5:
			_arrow(kit, beat, Transform3D(Basis(Vector3.UP, s * -0.35), Vector3(s * (3.0 + i * 0.75), 0.03, -4.2 - i * 2.2)), 0.7, TEAL if i % 2 else PINK)
	for i in 24:
		var at := Vector2(kit.rng.randf_range(-22, 22), kit.rng.randf_range(-30, 30))
		if absf(at.x) < 14.5 and at.y > -26.0:
			continue
		_star(kit, paint, Vector3(at.x, 0.014, at.y), kit.rng.randf_range(0.35, 0.8), CREAM * 0.8)
	for x: float in [-6.0, 0.0, 6.0]:
		kit.frame(lamps, Transform3D(Basis.IDENTITY, Vector3(x, 0.03, -28)), Vector2(3.2, 4.4), 0.16, [TEAL, GOLD, PINK][roundi(x / 6.0) + 1])


func _star(kit: ArenaKit, mat: Material, at: Vector3, size: float, color: Color) -> void:
	for i in 4:
		var a := i * PI * 0.5
		var tip := at + Vector3(sin(a), 0, cos(a)) * size
		var left := at + Vector3(sin(a + PI * 0.25), 0, cos(a + PI * 0.25)) * size * 0.25
		var right := at + Vector3(sin(a - PI * 0.25), 0, cos(a - PI * 0.25)) * size * 0.25
		kit.quad(mat, right, tip, left, at, color)


## Triangle on the floor pointing along local -Z.
func _arrow(kit: ArenaKit, mat: Material, at: Transform3D, size: float, color: Color) -> void:
	kit.quad(mat, at * Vector3(-size, 0, size * 0.7), at * Vector3(size, 0, size * 0.7), at * Vector3(0, 0, -size), at * Vector3(0, 0, -size), color)


func _build_walls(kit: ArenaKit, wood: Material, metal: Material, lamps: Material, beat: Material) -> void:
	var points := _outline()
	for i in points.size():
		var a := Vector3(points[i].x, 0, points[i].y)
		var b := Vector3(points[(i + 1) % points.size()].x, 0, points[(i + 1) % points.size()].y)
		var length := a.distance_to(b)
		var along := (b - a).normalized()
		var outward := along.cross(Vector3.UP)
		var at := Transform3D(Basis(-along, Vector3.UP, -outward), (a + b) * 0.5)
		kit.solid_box(at.translated_local(Vector3(0, 14, -1.5)), Vector3(length + 3.0, 30, 3.0))
		# Table side with a chrome rail and a rubber band below it.
		kit.box(wood, at.translated_local(Vector3(0, 0.9, -1.0)), Vector3(length + 1.0, 3.0, 2.0), WOOD)
		kit.box(metal, at.translated_local(Vector3(0, 2.46, -0.6)), Vector3(length + 0.6, 0.16, 1.2), CHROME)
		kit.box(lamps, at.translated_local(Vector3(0, 0.7, 0.03)), Vector3(length, 0.22, 0.12), RED)
		kit.box(beat, at.translated_local(Vector3(0, 1.9, 0.02)), Vector3(length - 0.4, 0.1, 0.06), GOLD)
	# The back box: a wall of light above the top end.
	var screen := kit.shadowless(ArenaKit.shader(preload("res://scripts/arena/shaders/screen.gdshader"), {color_a = GOLD, color_b = PINK}))
	var back := Transform3D(Basis.IDENTITY, Vector3(0, 13.5, -40.0))
	kit.box(wood, back, Vector3(46, 21, 2.4), WOOD * 0.8)
	kit.quad(screen, back * Vector3(-20, -7, 1.3), back * Vector3(20, -7, 1.3), back * Vector3(20, 8, 1.3), back * Vector3(-20, 8, 1.3))
	for s: float in [-1.0, 1.0]:
		kit.box(metal, back.translated_local(Vector3(s * 22.4, 0, 1.2)), Vector3(1.0, 21, 0.6), CHROME)
		kit.box(metal, back.translated_local(Vector3(0, s * 10.1, 1.2)), Vector3(46, 0.8, 0.6), CHROME)
		for i in 12:
			kit.cylinder(beat, back * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(s * 21.2, i * 1.55 - 8.5, 1.4)), 0.4, 0.4, 0.3, GOLD if i % 2 else RED, 10)


func _build_deck(kit: ArenaKit, paint: Material, metal: Material, lamps: Material, beat: Material) -> void:
	var top := DECK.y
	kit.box(paint, Transform3D(Basis.IDENTITY, Vector3(0, top * 0.5, DECK_Z)), DECK, Color(0.45, 0.06, 0.12), true, false)
	kit.frame(lamps, Transform3D(Basis.IDENTITY, Vector3(0, top + 0.02, DECK_Z)), Vector2(DECK.x, DECK.z), 0.14, GOLD)
	for s: float in [-1.0, 1.0]:
		var turn := Basis(Vector3.UP, s * PI * 0.5)
		var at := Transform3D(turn, Vector3(s * (DECK.x + RAMP) * 0.5, 0, DECK_Z))
		kit.ramp(paint, metal, at, Vector3(7.4, top, RAMP), Color(0.10, 0.12, 0.34), CHROME * 0.7)
		var tilt := Basis(Vector3.RIGHT, atan2(top, RAMP))
		for x: float in [-3.65, 3.65]:
			kit.box(lamps, at * Transform3D(tilt, Vector3(x, top * 0.5 + 0.02, 0)), Vector3(0.1, 0.1, RAMP), TEAL)
		for i in 3:
			_arrow(kit, beat, at * Transform3D(tilt, Vector3(0, top * (0.28 + i * 0.22) + 0.03, RAMP * (0.22 - i * 0.22))), 0.7, GOLD)
		# Drop targets on the two walls without a ramp.
		for i in 5:
			kit.box(lamps, Transform3D(Basis.IDENTITY, Vector3(i * 1.6 - 3.2, 0.85, DECK_Z + s * (DECK.z * 0.5 + 0.04))), Vector3(1.1, 1.2, 0.08), [RED, GOLD, TEAL, GOLD, RED][i] * 0.8)
	add_charge_pad(kit, paint, NAVY * 2.0, Vector3(0, top, DECK_Z), 2.3, LIME, 5.0, 18.0, 7.0)
	for s: float in [-1.0, 1.0]:
		add_charge_pad(kit, paint, NAVY * 2.0, Vector3(s * 6.5, 0, -20.5), 1.8, LIME, 11.0 + s * 3.0, 18.0, 6.0)


func _build_bumpers(kit: ArenaKit, paint: Material, metal: Material) -> void:
	for i in BUMPERS.size():
		var radius := BUMPERS[i].z
		var at := Vector3(BUMPERS[i].x, 0, BUMPERS[i].y)
		var color: Color = [PINK, TEAL, TEAL, GOLD, GOLD, RED, RED][i]
		var lamp := kit.shadowless(ArenaKit.glow(1.5)) as ShaderMaterial
		kit.cylinder(paint, Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.7), radius * 0.8, radius * 0.72, 1.4, CREAM, 20)
		kit.cylinder(lamp, Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.55), radius, radius, 0.36, color, 24)
		kit.cylinder(metal, Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.95), radius * 0.95, radius * 0.95, 0.14, CHROME, 24)
		kit.cylinder(paint, Transform3D(Basis.IDENTITY, at + Vector3.UP * 1.75), radius * 1.18, radius * 0.5, 0.7, color * 0.75, 24)
		kit.cylinder(lamp, Transform3D(Basis.IDENTITY, at + Vector3.UP * 2.18), radius * 0.46, radius * 0.4, 0.2, color, 16)
		kit.arc(lamp, at + Vector3.UP * 0.025, radius + 0.45, radius + 0.6, 0, TAU, color, 32)
		var post := CylinderShape3D.new()
		post.radius = radius
		post.height = 2.2
		var node := CollisionShape3D.new()
		node.shape = post
		node.position = at + Vector3.UP * 1.1
		kit.body.add_child(node)
		var bumper := Bumper.create(at, radius)
		bumper.lamp = lamp
		add_hazard(bumper)


func _build_flippers(kit: ArenaKit, paint: Material, metal: Material, lamps: Material) -> void:
	for side: float in [-1.0, 1.0]:
		var pivot := Vector3(PIVOT.x * side, 0, PIVOT.z)
		# Rail that leads from the outer lane to the flipper.
		var from := Vector3(side * 18.6, 0, 13.5)
		var to := pivot + Vector3(side * 0.9, 0, -0.6)
		var turn := Basis.looking_at(to - from)
		kit.box(metal, Transform3D(turn, (from + to) * 0.5 + Vector3.UP * RAIL * 0.5), Vector3(0.5, RAIL, from.distance_to(to)), CHROME * 0.8, true)
		kit.box(lamps, Transform3D(turn, (from + to) * 0.5 + Vector3.UP * (RAIL + 0.03)), Vector3(0.2, 0.08, from.distance_to(to)), PINK)
		var lamp := ArenaKit.glow(1.6)
		var arm := ArenaKit.model(func(sub: ArenaKit) -> void:
			var glow := sub.shadowless(lamp)
			sub.cylinder(paint, Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 0)), 1.0, 1.0, 1.15, CREAM, 20)
			sub.cylinder(metal, Transform3D(Basis.IDENTITY, Vector3(0, 1.22, 0)), 0.6, 0.5, 0.2, CHROME, 16)
			sub.box(paint, Transform3D(Basis.IDENTITY, Vector3(-side * ARM * 0.5, 0.6, 0)), Vector3(ARM, 0.95, 1.0), CREAM)
			sub.box(glow, Transform3D(Basis.IDENTITY, Vector3(-side * ARM * 0.5, 0.6, 0)), Vector3(ARM + 0.1, 0.34, 1.12), RED)
			sub.cylinder(paint, Transform3D(Basis.IDENTITY, Vector3(-side * ARM, 0.6, 0)), 0.52, 0.52, 0.96, CREAM, 16))
		var flipper := FlipperArm.create(Transform3D(Basis.IDENTITY, pivot), side, ARM, 7.0 + (side + 1.0) * 2.0, 8.0, arm)
		flipper.lamp = lamp
		add_hazard(flipper)


func _build_lanes(kit: ArenaKit, lamps: Material, beat: Material) -> void:
	for side: float in [-1.0, 1.0]:
		for z: float in [13.0, -7.0]:
			var at := Transform3D(Basis.IDENTITY, Vector3(side * 21.3, 0, z))
			kit.frame(lamps, at.translated_local(Vector3(0, 0.03, 0)), Vector2(4.4, 6.0), 0.14, TEAL)
			for i in 3:
				_arrow(kit, beat, at.translated_local(Vector3(0, 0.03, 1.8 - i * 1.8)), 1.1, TEAL)
			add_hazard(BoostPad.create(at, Vector2(4.4, 6.0)))


## The table stands in an arcade hall, among other machines the size of houses.
func _build_hall(kit: ArenaKit, wood: Material, paint: Material, lamps: Material) -> void:
	var screen := kit.shadowless(ArenaKit.shader(preload("res://scripts/arena/shaders/screen.gdshader"), {color_a = TEAL, color_b = GOLD}))
	kit.arc(paint, Vector3(0, -34, 0), 0.0, 400.0, 0, TAU, Color(0.05, 0.02, 0.07), 40)
	kit.box(wood, Transform3D(Basis.IDENTITY, Vector3(0, -4.8, -3)), Vector3(52, 8.4, 76), WOOD * 0.6)
	for x: float in [-22.0, 22.0]:
		for z: float in [-34.0, 30.0]:
			kit.cylinder(paint, Transform3D(Basis.IDENTITY, Vector3(x, -21, z)), 1.4, 2.4, 26, CHROME * 0.6, 12)
	for i in 14:
		var a := (i + 0.5) * TAU / 14
		var reach := kit.rng.randf_range(100, 135)
		var turn := Basis(Vector3.UP, a)
		var at := Transform3D(turn, Vector3(sin(a) * reach, 0, cos(a) * reach))
		var color: Color = [PINK, TEAL, GOLD, RED, LIME][i % 5]
		kit.box(paint, at.translated_local(Vector3(0, -4, 0)), Vector3(30, 62, 22), color.darkened(0.72))
		kit.box(paint, at.translated_local(Vector3(0, 29, -1)), Vector3(31, 8, 25), color.darkened(0.6))
		kit.quad(screen, at * Vector3(11, 2, -11.2), at * Vector3(-11, 2, -11.2), at * Vector3(-11, 20, -11.2), at * Vector3(11, 20, -11.2))
		kit.box(lamps, at.translated_local(Vector3(0, 24.6, -11.6)), Vector3(28, 1.0, 0.6), color)
		for s: float in [-15.0, 15.0]:
			kit.box(lamps, at.translated_local(Vector3(s, -2, -11.2)), Vector3(0.7, 52, 0.7), color * 0.8)
	# Tubes under the ceiling.
	for i in 9:
		kit.box(lamps, Transform3D(Basis(Vector3.UP, 0.3), Vector3((i - 4) * 30.0, 78, -20)), Vector3(1.6, 0.8, 190), Color(0.35, 0.22, 0.65))
	# The audience leans on the edges of the table.
	var people: Array[Transform3D] = []
	for side: float in [-1.0, 1.0]:
		kit.stand(wood, Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3(side * 26.5, 0.9, 6)), 50.0, 5, people, WOOD * 0.9)
	kit.stand(wood, Transform3D(Basis.IDENTITY, Vector3(0, 0.9, 35.5)), 46.0, 4, people, WOOD * 0.9)
	kit.crowd(people, [PINK * 0.6, TEAL * 0.5, GOLD * 0.7, CREAM * 0.8, Color(0.25, 0.2, 0.5)], 0.25)


func _build_sky(kit: ArenaKit) -> void:
	add_sun(Vector3(-66, 24, 0), Color(1.0, 0.93, 0.86), 1.9, 85.0)
	kit.omni(Vector3(0, 7, -16), PINK.lerp(Color.WHITE, 0.3), 4.0, 22.0).light_specular = 0.2
	kit.omni(Vector3(-15, 6, 20), GOLD.lerp(Color.WHITE, 0.3), 3.0, 20.0).light_specular = 0.2
	kit.omni(Vector3(15, 6, 20), GOLD.lerp(Color.WHITE, 0.3), 3.0, 20.0).light_specular = 0.2
	var env := base_environment(1.05)
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.035, 0.015, 0.06)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.56, 0.82)
	env.ambient_light_energy = 0.9
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.glow_intensity = 0.8
	env.glow_bloom = 0.06
	env.fog_light_color = Color(0.10, 0.04, 0.16)
	env.fog_density = 0.003
	add_environment(env)
