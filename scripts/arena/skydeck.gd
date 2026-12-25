extends Arena
## Open platform above the clouds: a round deck under a sweeping arm, four bridges and an outer
## ring 7 m wide. Everything else is a long way down.

const SIDES := 16
const DECK_R := 18.0
const RING_IN := 27.0
const RING_OUT := 34.6
const THICK := 1.2
const ARM := 12.5
const SUN := Vector3(-0.55, 0.16, -1.0)

const PALE := Color(0.36, 0.40, 0.48)
const SLATE := Color(0.20, 0.22, 0.27)
const ORANGE := Color(0.95, 0.36, 0.06)
const TEAL := Color(0.08, 0.62, 1.0)

## Distance from the middle to the flat sides of the polygons.
var _flat := cos(PI / SIDES)


func spawn_points() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in 4:
		out.append(spawn(Vector3(0, 0, 30.2).rotated(Vector3.UP, i * PI * 0.5)))
	for i in 4:
		out.append(spawn(Vector3(0, 0, 14.6).rotated(Vector3.UP, i * PI * 0.5 + PI * 0.25)))
	return out


func preview_camera() -> Transform3D:
	var from := Vector3(24, 19, 43)
	return Transform3D(Basis.looking_at(Vector3(-2, -3, -4) - from), from)


func bounds() -> AABB:
	return AABB(Vector3(-RING_OUT, 0, -RING_OUT), Vector3(RING_OUT * 2, 14, RING_OUT * 2))


## Metres of floor left between `pos` and the nearest drop, negative over the void.
func edge_distance(pos: Vector3) -> float:
	var turned := fposmod(atan2(pos.x, pos.z) + PI / SIDES, TAU / SIDES) - PI / SIDES
	var r := Vector2(pos.x, pos.z).length() * cos(turned)
	var deck := DECK_R * _flat - r
	var ring := minf(r - RING_IN * _flat, RING_OUT * _flat - r)
	var x := minf(absf(pos.x), absf(pos.z))
	var bridge := DECK_R * sin(PI / SIDES) - x
	var on_bridge := minf(bridge, RING_OUT * _flat - maxf(absf(pos.x), absf(pos.z)))
	return maxf(maxf(deck, ring), on_bridge)


func _edge_danger(pos: Vector3) -> float:
	if pos.y < -0.8:
		return 1.0
	return 1.0 - smoothstep(0.3, 2.6, edge_distance(pos))


func _corner(radius: float, i: int) -> Vector2:
	var a := (i + 0.5) * TAU / SIDES
	return Vector2(sin(a), cos(a)) * radius


func _build() -> void:
	kill_height = -14.0
	var kit := ArenaKit.new(self, 202)
	var deck := ArenaKit.surface({panel = Vector2(3.0, 3.0), bolts = 0.8, metallic = 0.25, roughness = 0.42, wear = 0.25, grime = 0.35, grime_color = Color(0.14, 0.12, 0.14), ground_shade = -100.0})
	var trim := ArenaKit.surface({metallic = 0.35, roughness = 0.45, wear = 0.5, grime = 0.3, bevel = 0.05, ground_shade = -100.0})
	var stripes := ArenaKit.surface({metallic = 0.1, roughness = 0.5, wear = 0.4, grime = 0.3, stripe = 1.2, stripe_color = Color(0.05, 0.05, 0.07), ground_shade = -100.0})
	var lamps := kit.shadowless(ArenaKit.glow(1.7))
	var far := kit.shadowless(ArenaKit.surface({panel = Vector2(5, 3.4), metallic = 0.2, roughness = 0.6, wear = 0.1, grime = 0.3, ground_shade = -100.0}))
	_build_deck(kit, deck, trim, stripes, lamps)
	_build_underside(kit, trim, lamps)
	_build_tower(kit, trim, stripes, lamps)
	_build_surroundings(kit, far, trim, lamps)
	_build_sky(kit)
	kit.finish()


func _build_deck(kit: ArenaKit, deck: Material, trim: Material, stripes: Material, lamps: Material) -> void:
	var outline := PackedVector2Array()
	for i in SIDES:
		outline.append(_corner(DECK_R, i))
	kit.prism(deck, trim, outline, -THICK, 0.0, PALE, SLATE, true, true)
	for i in SIDES:
		var a := _corner(RING_IN, i - 1)
		var b := _corner(RING_IN, i)
		var c := _corner(RING_OUT, i)
		var d := _corner(RING_OUT, i - 1)
		var tint := PALE * (0.86 if i % 2 else 0.98)
		kit.prism(deck, trim, PackedVector2Array([d, c, b, a]), -THICK, 0.0, tint, SLATE, true, true)
		var turn := Basis(Vector3.UP, i * TAU / SIDES)
		var width := RING_OUT * sin(PI / SIDES) * 2.0
		var inner := RING_IN * sin(PI / SIDES) * 2.0
		var bridge := i % 4 == 0
		# Painted border and a light strip under the lip, so the drop is readable from above.
		kit.patch(stripes, Transform3D(turn, turn * Vector3(0, 0.02, RING_OUT * _flat - 0.45)), Vector2(width - 0.2, 0.5), ORANGE)
		kit.box(lamps, Transform3D(turn, turn * Vector3(0, -0.28, RING_OUT * _flat + 0.03)), Vector3(width - 0.3, 0.09, 0.06), ORANGE)
		if not bridge:
			kit.patch(stripes, Transform3D(turn, turn * Vector3(0, 0.02, RING_IN * _flat + 0.45)), Vector2(inner - 0.2, 0.5), ORANGE)
			kit.box(lamps, Transform3D(turn, turn * Vector3(0, -0.28, RING_IN * _flat - 0.03)), Vector3(inner - 0.3, 0.09, 0.06), TEAL)
			var side := DECK_R * sin(PI / SIDES) * 2.0
			kit.patch(stripes, Transform3D(turn, turn * Vector3(0, 0.02, DECK_R * _flat - 0.45)), Vector2(side - 0.2, 0.5), ORANGE)
			kit.box(lamps, Transform3D(turn, turn * Vector3(0, -0.28, DECK_R * _flat + 0.03)), Vector3(side - 0.2, 0.09, 0.06), TEAL)
		else:
			# Backstop behind each ring spawn.
			var back := Transform3D(turn, turn * Vector3(0, 0.45, RING_OUT * _flat - 0.35))
			kit.box(trim, back, Vector3(8.4, 0.9, 0.7), SLATE * 1.3, true)
			kit.box(stripes, back.translated_local(Vector3(0, 0.1, -0.36)), Vector3(8.0, 0.36, 0.04), ORANGE)
			_build_bridge(kit, turn, deck, trim, stripes, lamps)
		if i % 4 == 2:
			var rail := Transform3D(turn, turn * Vector3(0, 0.3, RING_OUT * _flat - 0.3))
			kit.box(trim, rail, Vector3(6.0, 0.6, 0.5), SLATE * 1.3, true)
			kit.box(lamps, rail.translated_local(Vector3(0, 0.32, 0)), Vector3(5.6, 0.05, 0.12), ORANGE)
	# Deck markings.
	kit.arc(trim, Vector3(0, 0.02, 0), ARM + 0.4, ARM + 0.75, 0, TAU, ORANGE, 64)
	kit.arc(trim, Vector3(0, 0.02, 0), 4.2, 4.4, 0, TAU, ORANGE, 40)
	for i in 8:
		var a := (i + 0.5) * TAU / 8
		kit.arc(trim, Vector3(0, 0.02, 0), 7.6, 8.0, a - 0.22, a + 0.22, SLATE, 6)


func _build_bridge(kit: ArenaKit, turn: Basis, deck: Material, trim: Material, stripes: Material, lamps: Material) -> void:
	var from := DECK_R * _flat
	var to := RING_IN * _flat
	var width := DECK_R * sin(PI / SIDES) * 2.0
	var at := Transform3D(turn, turn * Vector3(0, -THICK * 0.5, (from + to) * 0.5))
	kit.box(deck, at, Vector3(width, THICK, to - from), PALE * 0.8, true)
	for s: float in [-1.0, 1.0]:
		var side := at.translated_local(Vector3(s * (width * 0.5 - 0.35), THICK * 0.5 + 0.02, 0))
		kit.patch(stripes, side * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO), Vector2(to - from, 0.5), ORANGE)
		kit.box(lamps, at.translated_local(Vector3(s * (width * 0.5 + 0.03), THICK * 0.5 - 0.28, 0)), Vector3(0.06, 0.09, to - from - 0.2), TEAL)
		kit.truss(trim, at * Vector3(s * 2.6, -1.4, -(to - from) * 0.5 - 1.0), at * Vector3(s * 2.6, -1.4, (to - from) * 0.5 + 1.0), 1.2, SLATE * 1.5)
	for i in 3:
		var chevron := at.translated_local(Vector3(0, THICK * 0.5 + 0.02, (i - 1) * 2.0))
		for s: float in [-1.0, 1.0]:
			kit.patch(trim, chevron * Transform3D(Basis(Vector3.UP, s * 0.6), Vector3(s * 0.55, 0, 0)), Vector2(1.35, 0.3), SLATE * 1.2)


func _build_underside(kit: ArenaKit, trim: Material, lamps: Material) -> void:
	# Hull under the deck, ending in lift engines.
	kit.cylinder(trim, Transform3D(Basis.IDENTITY, Vector3(0, -3.2, 0)), 9.0, 16.5, 4.0, SLATE * 1.4, 16)
	kit.cylinder(trim, Transform3D(Basis.IDENTITY, Vector3(0, -8.7, 0)), 4.0, 6.0, 7.0, SLATE * 1.1, 16)
	kit.cylinder(lamps, Transform3D(Basis.IDENTITY, Vector3(0, -12.4, 0)), 3.0, 3.8, 0.4, TEAL, 16)
	var flame := ArenaKit.beam(TEAL, 0.6, 1.4)
	kit.light_shaft(Vector3(0, -12, 0), Vector3.DOWN, 20.0, 5.0, flame)
	for i in 8:
		var turn := Basis(Vector3.UP, (i + 0.5) * TAU / 8)
		kit.truss(trim, turn * Vector3(0, -4.2, 9), turn * Vector3(0, -1.9, 29), 1.1, SLATE * 1.5)
		var pod := turn * Vector3(0, -3.4, 31)
		kit.cylinder(trim, Transform3D(Basis.IDENTITY, pod), 1.1, 1.7, 3.6, SLATE * 1.3, 12)
		kit.cylinder(lamps, Transform3D(Basis.IDENTITY, pod + Vector3.DOWN * 1.9), 0.8, 1.0, 0.25, TEAL, 12)
		kit.light_shaft(pod + Vector3.DOWN * 1.9, Vector3.DOWN, 8.0, 1.4, flame)


func _build_tower(kit: ArenaKit, trim: Material, stripes: Material, lamps: Material) -> void:
	kit.cylinder(trim, Transform3D(Basis.IDENTITY, Vector3(0, 0.25, 0)), 2.1, 1.9, 0.5, SLATE * 1.3, 16)
	kit.cylinder(trim, Transform3D(Basis.IDENTITY, Vector3(0, 3.8, 0)), 1.0, 1.0, 6.6, PALE, 16)
	kit.cylinder(trim, Transform3D(Basis.IDENTITY, Vector3(0, 7.3, 0)), 1.5, 1.1, 0.6, SLATE * 1.3, 16)
	kit.bar(trim, Vector3(0, 7.5, 0), Vector3(0, 11, 0), 0.12, SLATE)
	kit.box(lamps, Transform3D(Basis.IDENTITY, Vector3(0, 11.1, 0)), Vector3.ONE * 0.28, ORANGE * 1.3)
	var post := CylinderShape3D.new()
	post.radius = 1.9
	post.height = 8.0
	var post_node := CollisionShape3D.new()
	post_node.shape = post
	post_node.position.y = 4.0
	kit.body.add_child(post_node)

	var lamp := ArenaKit.glow(1.8)
	var ring := kit.shadowless(lamp)
	kit.arc(ring, Vector3(0, 0.03, 0), ARM + 0.85, ARM + 1.0, 0, TAU, Color(1.0, 0.10, 0.03), 64)
	var arm := ArenaKit.model(func(sub: ArenaKit) -> void:
		sub.cylinder(trim, Transform3D.IDENTITY, 1.55, 1.55, 1.3, ORANGE, 16)
		for s: float in [-1.0, 1.0]:
			sub.box(stripes, Transform3D(Basis.IDENTITY, Vector3(s * (ARM * 0.5 + 0.6), 0, 0)), Vector3(ARM - 1.2, 0.62, 0.62), ORANGE)
			sub.box(trim, Transform3D(Basis.IDENTITY, Vector3(s * (ARM - 0.55), 0, 0)), Vector3(1.1, 0.95, 0.95), SLATE * 1.5)
			sub.bar(trim, Vector3(s * 1.4, 0.75, 0), Vector3(s * ARM * 0.62, 0.36, 0), 0.16, SLATE * 1.6)
			for z: float in [-0.33, 0.33]:
				sub.box(sub.shadowless(lamp), Transform3D(Basis.IDENTITY, Vector3(s * (ARM * 0.5 + 0.4), 0, z)), Vector3(ARM - 2.4, 0.1, 0.05), Color(1.0, 0.10, 0.03)))
	var sweeper := Sweeper.create(ARM, 0.85, 7.0, 30.0, arm)
	sweeper.lamp = lamp
	add_hazard(sweeper)


func _build_surroundings(kit: ArenaKit, far: Material, trim: Material, lamps: Material) -> void:
	# Hovering stands, one off each quarter of the ring.
	var people: Array[Transform3D] = []
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI * 0.5 + PI * 0.25)
		var at := Transform3D(turn, turn * Vector3(0, -1.0, 43))
		kit.stand(far, at, 20.0, 7, people, PALE * 0.55)
		kit.box(trim, at.translated_local(Vector3(0, -0.6, 4.4)), Vector3(21.5, 1.2, 10.4), SLATE * 1.2)
		kit.box(lamps, at.translated_local(Vector3(0, -0.5, -0.85)), Vector3(20.5, 0.14, 0.08), ORANGE)
		kit.box(trim, at.translated_local(Vector3(0, 9.4, 5.6)), Vector3(21.5, 0.3, 7.6), PALE * 0.9)
		for s: float in [-10.2, 10.2]:
			kit.bar(trim, at * Vector3(s, 0, 8.8), at * Vector3(s, 9.4, 8.8), 0.4, SLATE * 1.4)
			kit.cylinder(trim, at.translated_local(Vector3(s * 0.8, -2.2, 4.4)), 0.8, 1.6, 2.4, SLATE * 1.3, 12)
			kit.cylinder(lamps, at.translated_local(Vector3(s * 0.8, -3.5, 4.4)), 0.6, 0.8, 0.2, TEAL, 12)
	kit.crowd(people, [Color(0.85, 0.40, 0.20), Color(0.9, 0.85, 0.8), Color(0.20, 0.35, 0.55), Color(0.30, 0.65, 0.70), Color(0.45, 0.20, 0.35)], 0.06)

	# Towers of a city that stands in the clouds.
	for i in 26:
		var a := kit.rng.randf() * TAU
		var r := kit.rng.randf_range(130, 420)
		var w := kit.rng.randf_range(9, 20)
		var top := kit.rng.randf_range(-22, 34) + (r - 130) * 0.05
		var at := Vector3(sin(a) * r, 0, cos(a) * r)
		var turn := Basis(Vector3.UP, kit.rng.randf() * TAU)
		var tint := Color(0.30, 0.25, 0.36) * kit.rng.randf_range(0.8, 1.2)
		kit.box(far, Transform3D(turn, at + Vector3.UP * (top - 40)), Vector3(w, 80, w), tint)
		kit.box(far, Transform3D(turn, at + Vector3.UP * (top + 5)), Vector3(w * 0.66, 10, w * 0.66), tint)
		kit.bar(trim, at + Vector3.UP * (top + 10), at + Vector3.UP * (top + 26), 0.7, tint)
		for f in 5:
			kit.box(lamps, Transform3D(turn, at + Vector3.UP * (top - 3 - f * 5.5)), Vector3(w + 0.3, 0.7, w + 0.3), Color(1.0, 0.66, 0.35) * 0.5)
	# Airships.
	for p: Vector3 in [Vector3(-85, 26, -95), Vector3(110, 38, -60), Vector3(-120, 14, 60)]:
		var ship := Transform3D(Basis(Vector3.UP, p.x * 0.03), p)
		var hull := ship * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
		kit.cylinder(far, hull, 7, 7, 18, PALE * 0.9, 18, false)
		for s: float in [-1.0, 1.0]:
			kit.cylinder(far, hull * Transform3D(Basis(Vector3.RIGHT, 0.0 if s > 0 else PI), Vector3(0, s * 13, 0)), 7, 4.6, 8, ORANGE if s > 0 else PALE * 0.9, 18, false)
			kit.cylinder(far, hull * Transform3D(Basis(Vector3.RIGHT, 0.0 if s > 0 else PI), Vector3(0, s * 19, 0)), 4.6, 0.3, 4, ORANGE if s > 0 else PALE * 0.9, 18, false)
		for f in 4:
			var fin := ship * Transform3D(Basis(Vector3.BACK, f * PI * 0.5 + PI * 0.25), Vector3(0, 0, -17))
			kit.box(far, fin.translated_local(Vector3(0, 6, 0)), Vector3(0.4, 7, 6), ORANGE)
		kit.box(far, ship.translated_local(Vector3(0, -7.8, 2)), Vector3(3.4, 2.4, 10), SLATE)
		kit.box(lamps, ship.translated_local(Vector3(0, -7.6, 2)), Vector3(3.5, 0.5, 9), Color(1.0, 0.75, 0.45))


func _build_sky(kit: ArenaKit) -> void:
	var sky_params := {clouds = ArenaKit.noise(&"clouds"), sun_dir = SUN}
	var plane := PlaneMesh.new()
	plane.size = Vector2(1500, 1500)
	plane.subdivide_width = 90
	plane.subdivide_depth = 90
	plane.material = ArenaKit.shader(preload("res://scripts/arena/shaders/cloud_sea.gdshader"), sky_params)
	var sea := MeshInstance3D.new()
	sea.name = "CloudSea"
	sea.mesh = plane
	sea.position.y = -44
	sea.extra_cull_margin = 60.0
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)

	# The light stands higher than the painted sun, or shadows would cover the whole deck.
	var sun := add_sun(Vector3.ZERO, Color(1.0, 0.72, 0.50), 2.4, 100.0)
	sun.basis = Basis.looking_at(-Vector3(SUN.x, 0.62, SUN.z))
	kit.omni(Vector3(0, 9, 0), Color(1.0, 0.75, 0.5), 1.5, 20.0)
	var env := base_environment(0.95)
	env.background_mode = Environment.BG_SKY
	env.sky = sky_from(preload("res://scripts/arena/shaders/sky_sunset.gdshader"), sky_params)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.0
	env.ambient_light_sky_contribution = 0.45
	env.ambient_light_color = Color(0.42, 0.50, 0.85)
	env.fog_light_color = Color(0.85, 0.45, 0.38)
	env.fog_density = 0.0016
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	add_environment(env)
