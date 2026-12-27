extends Arena
## Sixteen city blocks at dusk. Towers cut off every long view, except along the two avenues where the trams
## run. A parking deck, a building site and a plaza lie round the central crossing.

const HALF := 62.0
const AVENUE := 7.0
## Lots reach from each value to the one below it, on both sides of the avenues.
const LOT_FROM: Array[float] = [7.0, 37.0]
const LOT_TO: Array[float] = [25.0, 53.0]
const DECK_H := 3.2
const TRAM := Vector3(3.0, 3.2, 17.0)
const TRAM_STOP := 76.0
const SUN := Vector3(-0.75, 0.42, -0.7)

const ASPHALT := Color(0.17, 0.17, 0.19)
const PAVING := Color(0.36, 0.34, 0.33)
const PAINT := Color(0.75, 0.74, 0.68)
const STEEL := Color(0.24, 0.25, 0.29)
const YELLOW := Color(0.92, 0.60, 0.05)
const CYAN := Color(0.10, 0.70, 1.0)
const PINK := Color(1.0, 0.12, 0.45)
const RED := Color(1.0, 0.10, 0.04)
const WARM := Color(1.0, 0.72, 0.40)
const LIME := Color(0.35, 1.0, 0.18)
const WALLS: Array[Color] = [Color(0.36, 0.25, 0.21), Color(0.30, 0.31, 0.36), Color(0.44, 0.39, 0.33), Color(0.22, 0.25, 0.32), Color(0.40, 0.29, 0.25), Color(0.32, 0.35, 0.35)]
const CARS: Array[Color] = [Color(0.65, 0.09, 0.07), Color(0.10, 0.26, 0.55), Color(0.72, 0.72, 0.74), Color(0.85, 0.58, 0.06), Color(0.10, 0.11, 0.13), Color(0.14, 0.38, 0.28)]


func spawn_points() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in 4:
		for side: float in [-1.0, 1.0]:
			out.append(spawn(Vector3(side * 31.0, 0, 57.4).rotated(Vector3.UP, i * PI * 0.5)))
	return out


func preview_camera() -> Transform3D:
	var from := Vector3(30, 50, 66)
	return Transform3D(Basis.looking_at(Vector3(1, 0, 4) - from), from)


func bounds() -> AABB:
	return AABB(Vector3(-HALF, 0, -HALF), Vector3(HALF * 2, 16, HALF * 2))


func _build() -> void:
	var kit := ArenaKit.new(self, 1111)
	var road := ArenaKit.surface({metallic = 0.0, roughness = 0.75, wear = 0.0, grime = 0.5, bevel = 0.0, ground_shade = -100.0})
	var paving := ArenaKit.surface({panel = Vector2(1.5, 1.5), seam = 0.03, metallic = 0.0, roughness = 0.85, wear = 0.2, grime = 0.6, bevel = 0.02, ground_shade = -100.0})
	var trim := ArenaKit.surface({metallic = 0.4, roughness = 0.45, wear = 0.3, grime = 0.4, bevel = 0.04, ground_shade = -100.0})
	var stripes := ArenaKit.surface({metallic = 0.1, roughness = 0.6, wear = 0.6, grime = 0.4, stripe = 1.2, ground_shade = -100.0})
	var facade := ArenaKit.shader(preload("res://scripts/arena/shaders/facade.gdshader"), {clouds = ArenaKit.noise(&"clouds"), grain = ArenaKit.noise(&"grain")})
	var lamps := kit.shadowless(ArenaKit.glow(1.6))
	_build_streets(kit, road, paving)
	_build_lots(kit, facade, paving, trim, stripes, lamps)
	_build_street_life(kit, trim, lamps)
	_build_trams(kit, road, trim, stripes, lamps)
	_build_edge(kit, facade, trim, stripes, lamps)
	_build_sky(kit)
	kit.finish()


func _build_streets(kit: ArenaKit, road: Material, paving: Material) -> void:
	kit.patch(road, Transform3D.IDENTITY, Vector2(HALF * 2, HALF * 2), ASPHALT)
	kit.solid_box(Transform3D(Basis.IDENTITY, Vector3(0, -1, 0)), Vector3(HALF * 2 + 6, 2, HALF * 2 + 6))
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI * 0.5)
		# Dashes down the side streets and the ring road.
		for lane: float in [31.0, 57.5]:
			for k in 27:
				var z := (k - 13) * 4.4
				var cross := absf(z)
				if cross < AVENUE + 1.0 or absf(cross - 31.0) < 7.0 or cross > 56.0:
					continue
				kit.patch(road, Transform3D(turn, turn * Vector3(lane, 0.012, z)), Vector2(0.22, 2.0), PAINT * 0.8)
		# Zebra crossings where the side streets meet the avenues.
		for at: Vector2 in [Vector2(31, 8.6), Vector2(31, -8.6), Vector2(8.6, 31), Vector2(8.6, 57.5)]:
			for k in 8:
				var step := k * 1.2 - 4.2
				if at.x > at.y or at.y < 0.0:
					kit.patch(road, Transform3D(turn, turn * Vector3(at.x + step, 0.014, at.y)), Vector2(0.6, 2.2), PAINT)
				else:
					kit.patch(road, Transform3D(turn, turn * Vector3(at.x, 0.014, at.y + step)), Vector2(2.2, 0.6), PAINT)
	for x in 4:
		for z in 4:
			var lot := _lot(x, z)
			kit.patch(paving, Transform3D(Basis.IDENTITY, Vector3(lot.get_center().x, 0.02, lot.get_center().y)), lot.size, PAVING)
			kit.frame(paving, Transform3D(Basis.IDENTITY, Vector3(lot.get_center().x, 0.03, lot.get_center().y)), lot.size, 0.35, PAVING * 1.5)


## Lots counted from the corner with the lowest x and z.
func _lot(x: int, z: int) -> Rect2:
	var span := func(i: int) -> Vector2:
		var k := 1 - i if i < 2 else i - 2
		return Vector2(-LOT_TO[k], -LOT_FROM[k]) if i < 2 else Vector2(LOT_FROM[k], LOT_TO[k])
	var a: Vector2 = span.call(x)
	var b: Vector2 = span.call(z)
	return Rect2(a.x, b.x, a.y - a.x, b.y - b.x)


func _build_lots(kit: ArenaKit, facade: Material, paving: Material, trim: Material, stripes: Material, lamps: Material) -> void:
	for x in 4:
		for z in 4:
			var lot := _lot(x, z)
			match [x, z]:
				[2, 2]:
					_plaza(kit, lot, paving, trim)
				[1, 2]:
					_parking_deck(kit, lot, trim, stripes, lamps)
				[2, 1]:
					_building_site(kit, lot, trim, stripes)
				[0, 0], [3, 3]:
					# Two slabs with an alley between them.
					var first := Rect2(lot.position + Vector2.ONE, Vector2(4.6, 14))
					_house(kit, facade, trim, lamps, first, 17.0)
					_house(kit, facade, trim, lamps, Rect2(first.position + Vector2(9.4, 0), first.size), 23.0)
				[3, 0], [0, 3]:
					_park(kit, lot, trim)
				_:
					var tall := kit.rng.randf_range(13, 24) + (12.0 if x == 1 and z == 1 else 0.0)
					_house(kit, facade, trim, lamps, lot.grow(-1.2), tall)


func _house(kit: ArenaKit, facade: Material, trim: Material, lamps: Material, area: Rect2, tall: float) -> void:
	var wall := WALLS[kit.rng.randi() % WALLS.size()]
	var middle := Vector3(area.get_center().x, 0, area.get_center().y)
	var size := Vector3(area.size.x, tall, area.size.y)
	kit.box(facade, Transform3D(Basis.IDENTITY, middle + Vector3.UP * tall * 0.5), size, wall, true, false)
	# Shop fronts: a dark plinth and an awning light round the ground floor.
	kit.box(trim, Transform3D(Basis.IDENTITY, middle + Vector3.UP * 0.35), Vector3(size.x + 0.2, 0.7, size.z + 0.2), STEEL * 0.8)
	kit.box(trim, Transform3D(Basis.IDENTITY, middle + Vector3.UP * 3.45), Vector3(size.x + 0.7, 0.24, size.z + 0.7), STEEL)
	kit.box(lamps, Transform3D(Basis.IDENTITY, middle + Vector3.UP * 3.28), Vector3(size.x + 0.4, 0.1, size.z + 0.4), [WARM, CYAN, PINK, WARM][kit.rng.randi() % 4] * 0.8)
	kit.box(trim, Transform3D(Basis.IDENTITY, middle + Vector3.UP * (tall + 0.3)), Vector3(size.x + 0.5, 0.7, size.z + 0.5), wall * 0.7)
	kit.box(trim, Transform3D(Basis.IDENTITY, middle + Vector3(size.x * 0.15, tall + 1.6, -size.z * 0.1)), Vector3(size.x * 0.4, 2.4, size.z * 0.35), STEEL * 1.2)
	if tall > 20.0:
		kit.bar(trim, middle + Vector3.UP * (tall + 2.0), middle + Vector3.UP * (tall + 10.0), 0.3, STEEL)
		kit.box(lamps, Transform3D(Basis.IDENTITY, middle + Vector3.UP * (tall + 10.0)), Vector3.ONE * 0.5, RED)
	else:
		# Billboard on the roof.
		var screen := Transform3D(Basis(Vector3.UP, (kit.rng.randi() % 4) * PI * 0.5), middle + Vector3.UP * (tall + 3.4))
		kit.box(trim, screen, Vector3(minf(size.x, 11.0), 4.6, 0.5), STEEL * 0.7)
		kit.box(lamps, screen, Vector3(minf(size.x, 11.0) - 0.5, 4.0, 0.6), [CYAN, PINK, YELLOW][kit.rng.randi() % 3] * 0.55)


func _plaza(kit: ArenaKit, lot: Rect2, paving: Material, trim: Material) -> void:
	var middle := Vector3(lot.get_center().x, 0, lot.get_center().y)
	kit.arc(paving, middle + Vector3.UP * 0.035, 4.6, 5.2, 0, TAU, PAVING * 1.7, 40)
	# Monument: a gear on a plinth.
	kit.box(paving, Transform3D(Basis(Vector3.UP, 0.4), middle + Vector3.UP * 0.8), Vector3(2.6, 1.6, 2.6), PAVING * 1.3, true)
	var gear := Transform3D(Basis(Vector3.UP, 0.4) * Basis(Vector3.RIGHT, PI * 0.5), middle + Vector3.UP * 3.7)
	kit.cylinder(trim, gear, 1.7, 1.7, 0.6, YELLOW * 0.9, 24)
	for i in 10:
		var a := i * TAU / 10
		kit.box(trim, gear * Transform3D(Basis(Vector3.UP, a), Vector3(sin(a), 0, cos(a)) * 1.9), Vector3(0.6, 0.6, 0.7), YELLOW * 0.9)
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI * 0.5 + PI * 0.25)
		_tree(kit, trim, middle + turn * Vector3(0, 0, 9.6), 1.0)
		var bench := Transform3D(Basis(Vector3.UP, i * PI * 0.5), middle + Basis(Vector3.UP, i * PI * 0.5) * Vector3(0, 0, 7.0))
		if i % 2:
			kit.box(paving, bench.translated_local(Vector3(0, 0.45, 0)), Vector3(4.0, 0.9, 0.9), PAVING * 1.2, true)


func _tree(kit: ArenaKit, trim: Material, foot: Vector3, scale: float) -> void:
	# Too high to climb, or robots would end up hanging on the trunk.
	kit.box(trim, Transform3D(Basis.IDENTITY, foot + Vector3.UP * 0.6), Vector3(1.6, 1.2, 1.6), PAVING * 0.8, true)
	kit.cylinder(trim, Transform3D(Basis.IDENTITY, foot + Vector3.UP * 2.0), 0.24, 0.16, 3.6 * scale, Color(0.22, 0.15, 0.10), 7, false)
	kit.solid_box(Transform3D(Basis.IDENTITY, foot + Vector3.UP * 2.0), Vector3(0.5, 3.6, 0.5))
	for k in 3:
		var a := k * 2.1
		kit.boulder(trim, Transform3D(Basis(Vector3.UP, a), foot + Vector3(sin(a) * 0.6, 4.0 * scale + k * 0.6, cos(a) * 0.6)), Vector3(1.7, 1.4, 1.6) * scale, Color(0.16, 0.24, 0.10) * (1.0 + k * 0.12), false, 1)


func _parking_deck(kit: ArenaKit, lot: Rect2, trim: Material, stripes: Material, lamps: Material) -> void:
	# Open below, with a drivable roof. The ramps lie on its two street sides.
	var area := lot.grow(-0.6)
	var deck := Rect2(area.position + Vector2(0, 0), Vector2(area.size.x, area.size.y - 6.4))
	var middle := Vector3(deck.get_center().x, 0, deck.get_center().y)
	const SLAB := 0.5
	kit.box(trim, Transform3D(Basis.IDENTITY, middle + Vector3.UP * (DECK_H - SLAB * 0.5)), Vector3(deck.size.x, SLAB, deck.size.y), PAVING * 1.1, true)
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			kit.box(trim, Transform3D(Basis.IDENTITY, middle + Vector3(x * (deck.size.x - 1.0), (DECK_H - SLAB) * 0.5, z * (deck.size.y - 1.0))), Vector3(0.9, DECK_H - SLAB, 0.9), PAVING, true)
	# One long ramp along the outer side, up to a landing at the deck's corner.
	var run := 11.6
	var side := deck.end.y + 3.2
	var from := area.position.x + run * 0.5
	kit.ramp(trim, trim, Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(from, 0, side)), Vector3(6.4, DECK_H, run), PAVING * 1.2, PAVING)
	var rest := area.size.x - run
	kit.box(trim, Transform3D(Basis.IDENTITY, Vector3(area.end.x - rest * 0.5, DECK_H * 0.5, side)), Vector3(rest, DECK_H, 6.4), PAVING * 1.1, true, false)
	for t in 4:
		kit.box(stripes, Transform3D(Basis.IDENTITY, Vector3(area.position.x + 1.6 + t * 2.7, DECK_H * (1.6 + t * 2.7) / run + 0.12, deck.end.y - 0.1)), Vector3(0.3, 0.7, 0.3), YELLOW)
	# Kerb on the avenue side and painted bays.
	kit.box(stripes, Transform3D(Basis.IDENTITY, middle + Vector3(0, DECK_H + 0.25, -deck.size.y * 0.5 + 0.2)), Vector3(deck.size.x, 0.5, 0.4), YELLOW, true)
	for i in 6:
		kit.patch(trim, Transform3D(Basis.IDENTITY, middle + Vector3(i * 2.8 - 7.0, DECK_H + 0.012, -2.6)), Vector2(0.16, 4.4), PAINT)
	kit.box(lamps, Transform3D(Basis.IDENTITY, middle + Vector3(0, DECK_H - SLAB - 0.05, 0)), Vector3(deck.size.x - 3.0, 0.08, 0.3), WARM)
	add_charge_pad(kit, trim, STEEL, middle + Vector3(-3.0, DECK_H, 0.6), 1.9, LIME, 6.0, 20.0, 7.0)


func _building_site(kit: ArenaKit, lot: Rect2, trim: Material, stripes: Material) -> void:
	var middle := Vector3(lot.get_center().x, 0, lot.get_center().y)
	kit.patch(trim, Transform3D(Basis.IDENTITY, middle + Vector3.UP * 0.04), lot.size - Vector2(1.4, 1.4), Color(0.30, 0.22, 0.15))
	# Steel skeleton, open on all sides.
	for floor_at in 4:
		var y := 4.4 + floor_at * 4.0
		for k in 3:
			var s := (k - 1) * 7.0
			kit.box(trim, Transform3D(Basis.IDENTITY, middle + Vector3(s, y, 0)), Vector3(0.4, 0.5, 14.4), RED * 0.45)
			kit.box(trim, Transform3D(Basis.IDENTITY, middle + Vector3(0, y, s)), Vector3(14.4, 0.5, 0.4), RED * 0.45)
	for x in 3:
		for z in 3:
			var foot := middle + Vector3((x - 1) * 7.0, 0, (z - 1) * 7.0)
			kit.box(trim, Transform3D(Basis.IDENTITY, foot + Vector3.UP * 8.6), Vector3(0.55, 17.2, 0.55), RED * 0.5)
			kit.box(stripes, Transform3D(Basis.IDENTITY, foot + Vector3.UP * 0.7), Vector3(1.0, 1.4, 1.0), YELLOW)
			kit.solid_box(Transform3D(Basis.IDENTITY, foot + Vector3.UP * 4.0), Vector3(1.0, 8.0, 1.0))
	add_charge_pad(kit, trim, STEEL, middle + Vector3(3.5, 0.03, 3.5), 1.9, LIME, 13.0, 20.0, 7.0)
	# Tower crane above it.
	var mast := middle + Vector3(-3.5, 17.0, -3.5)
	kit.truss(trim, mast, mast + Vector3.UP * 20.0, 1.6, YELLOW * 0.9)
	kit.truss(trim, mast + Vector3(-9, 20, -4), mast + Vector3(26, 20, 11), 1.4, YELLOW * 0.9)
	kit.box(trim, Transform3D(Basis.IDENTITY, mast + Vector3(-8, 18.8, -3.6)), Vector3(3, 2.2, 3), STEEL)
	kit.bar(trim, mast + Vector3(20, 19.4, 8.4), mast + Vector3(20, 6.0, 8.4), 0.12, STEEL)


func _park(kit: ArenaKit, lot: Rect2, trim: Material) -> void:
	var middle := Vector3(lot.get_center().x, 0, lot.get_center().y)
	kit.patch(trim, Transform3D(Basis.IDENTITY, middle + Vector3.UP * 0.04), lot.size - Vector2(1.6, 1.6), Color(0.13, 0.20, 0.08))
	for p: Vector2 in [Vector2(-5, -5), Vector2(5, -4.4), Vector2(-4.4, 5), Vector2(5, 5)]:
		_tree(kit, trim, middle + Vector3(p.x, 0, p.y), kit.rng.randf_range(1.0, 1.3))
	add_charge_pad(kit, trim, STEEL, middle + Vector3.UP * 0.03, 1.9, LIME, 10.0, 20.0, 6.0)


func _build_street_life(kit: ArenaKit, trim: Material, lamps: Material) -> void:
	# x, z and heading of parked cars, turned four ways round the middle.
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI * 0.5)
		for spot: Vector3 in [Vector3(27.0, 13.0, 0.0), Vector3(35.0, 44.0, 0.05), Vector3(27.0, 47.5, 0.0), Vector3(12.0, 35.2, PI * 0.5), Vector3(19.0, 54.6, PI * 0.5)]:
			_car(kit, trim, lamps, Transform3D(turn * Basis(Vector3.UP, spot.z + (PI if kit.rng.randf() > 0.5 else 0.0)), turn * Vector3(spot.x, 0, spot.y)))
		# Street lamps on the corners of the inner lots.
		for at: Vector2 in [Vector2(7.6, 7.6), Vector2(24.4, 24.4), Vector2(37.6, 37.6)]:
			var foot := turn * Vector3(at.x, 0, at.y)
			if at.x > 20.0 and at.x < 30.0 and foot.x < 0.0 and foot.z > 0.0:
				# It would stand at the foot of the parking deck's ramp.
				continue
			var out := turn * Vector3(-1, 0, -1).normalized()
			kit.box(trim, Transform3D(Basis.IDENTITY, foot + Vector3.UP * 3.4), Vector3(0.24, 6.8, 0.24), STEEL)
			kit.solid_box(Transform3D(Basis.IDENTITY, foot + Vector3.UP * 3.4), Vector3(0.4, 6.8, 0.4))
			kit.bar(trim, foot + Vector3.UP * 6.7, foot + Vector3.UP * 7.0 + out * 1.8, 0.16, STEEL)
			kit.box(lamps, Transform3D(Basis.IDENTITY, foot + Vector3.UP * 6.88 + out * 1.7), Vector3(0.6, 0.14, 0.6), WARM * 1.3)


func _car(kit: ArenaKit, trim: Material, lamps: Material, at: Transform3D) -> void:
	var paint := CARS[kit.rng.randi() % CARS.size()]
	kit.box(trim, at.translated_local(Vector3(0, 0.62, 0)), Vector3(1.9, 0.66, 4.4), paint)
	kit.box(trim, at.translated_local(Vector3(0, 1.2, 0.2)), Vector3(1.66, 0.56, 2.3), Color(0.03, 0.035, 0.05))
	kit.box(trim, at.translated_local(Vector3(0, 1.5, 0.2)), Vector3(1.6, 0.08, 2.0), paint)
	for x: float in [-0.86, 0.86]:
		for z: float in [-1.4, 1.4]:
			kit.cylinder(trim, at * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x, 0.36, z)), 0.36, 0.36, 0.24, Color(0.02, 0.02, 0.022), 10)
		kit.box(lamps, at.translated_local(Vector3(x * 0.75, 0.68, -2.21)), Vector3(0.4, 0.16, 0.04), WARM)
		kit.box(lamps, at.translated_local(Vector3(x * 0.75, 0.68, 2.21)), Vector3(0.4, 0.14, 0.04), RED * 0.8)
	kit.solid_box(at.translated_local(Vector3(0, 0.77, 0)), Vector3(1.9, 1.54, 4.4))


func _build_trams(kit: ArenaKit, road: Material, trim: Material, stripes: Material, lamps: Material) -> void:
	for i in 2:
		var turn := Basis(Vector3.UP, i * PI * 0.5)
		var color := CYAN if i == 0 else PINK
		var lamp := kit.shadowless(ArenaKit.glow(1.8)) as ShaderMaterial
		# Rails, and lines that blink before a tram comes.
		for s: float in [-1.0, 1.0]:
			kit.patch(trim, Transform3D(turn, turn * Vector3(s * 0.75, 0.022 + i * 0.004, 0)), Vector2(0.16, HALF * 2), PAINT * 0.8)
			kit.patch(road, Transform3D(turn, turn * Vector3(s * 0.75, 0.018, 0)), Vector2(0.5, HALF * 2), ASPHALT * 0.4)
			for k in 12:
				var z := (k + 0.5) * 10.2 - HALF
				if absf(z) > 4.0:
					kit.patch(lamp, Transform3D(turn, turn * Vector3(s * 2.1, 0.03, z)), Vector2(0.18, 6.0), RED)
			# Tunnel mouths in the outer walls.
			var gate := Transform3D(Basis(Vector3.UP, i * PI * 0.5 + (0.0 if s > 0.0 else PI)), turn * Vector3(0, 0, s * HALF))
			kit.box(trim, gate.translated_local(Vector3(0, 2.1, 0.16)), Vector3(4.6, 4.2, 0.3), Color(0.01, 0.01, 0.012))
			for x: float in [-2.7, 2.7]:
				kit.box(stripes, gate.translated_local(Vector3(x, 2.4, 0.0)), Vector3(0.8, 4.8, 0.7), YELLOW)
				kit.box(lamp, gate.translated_local(Vector3(x, 3.4, -0.4)), Vector3(0.36, 0.9, 0.12), RED)
			kit.box(trim, gate.translated_local(Vector3(0, 5.1, 0.0)), Vector3(6.2, 1.0, 0.8), STEEL)
			kit.box(lamps, gate.translated_local(Vector3(0, 5.1, -0.42)), Vector3(3.6, 0.44, 0.06), color)
		var model := ArenaKit.model(func(sub: ArenaKit) -> void:
			var glow := sub.shadowless(ArenaKit.glow(1.6))
			for s: float in [-1.0, 1.0]:
				var car := Transform3D(Basis(Vector3.UP, 0.0 if s > 0.0 else PI), Vector3(0, 0, s * TRAM.z * 0.25))
				var long := TRAM.z * 0.5 - 1.8
				sub.box(trim, car.translated_local(Vector3(0, -0.75, -0.7)), Vector3(TRAM.x, 1.5, long), color * 0.6)
				sub.box(trim, car.translated_local(Vector3(0, 0.6, -0.7)), Vector3(TRAM.x - 0.12, 1.3, long), Color(0.03, 0.035, 0.05))
				sub.box(trim, car.translated_local(Vector3(0, 1.42, -0.7)), Vector3(TRAM.x, 0.36, long), PAINT)
				sub.box(glow, car.translated_local(Vector3(0, 0.62, -0.7)), Vector3(TRAM.x - 0.08, 0.75, long - 1.2), WARM * 0.7)
				# Nose.
				var tip := TRAM.z * 0.25
				var w := TRAM.x * 0.5
				var outline := PackedVector2Array([Vector2(-w, tip - 1.65), Vector2(-w * 0.45, tip - 0.1), Vector2(w * 0.45, tip - 0.1), Vector2(w, tip - 1.65)])
				for band: Array in [[-1.5, 0.0, color * 0.6, trim], [0.0, 1.24, Color(0.03, 0.035, 0.05), trim], [1.24, 1.6, PAINT, trim]]:
					for k in 3:
						var a := outline[k]
						var b := outline[k + 1]
						sub.quad(band[3], car * Vector3(a.x, band[0], a.y), car * Vector3(b.x, band[0], b.y), car * Vector3(b.x, band[1], b.y), car * Vector3(a.x, band[1], a.y), band[2])
				sub.quad(trim, car * Vector3(-w, 1.6, tip - 1.65), car * Vector3(-w * 0.45, 1.6, tip - 0.1), car * Vector3(w * 0.45, 1.6, tip - 0.1), car * Vector3(w, 1.6, tip - 1.65), PAINT)
				for x: float in [-0.5, 0.5]:
					sub.box(glow, car.translated_local(Vector3(x, -0.7, tip - 0.08)), Vector3(0.42, 0.26, 0.08), Color(1.6, 1.5, 1.2)))
		var tram := Tram.create(Transform3D(turn, Vector3.ZERO), TRAM, TRAM_STOP, 8.0 + i * 13.0, 26.0, model)
		tram.lamp = lamp
		add_hazard(tram)


func _build_edge(kit: ArenaKit, facade: Material, trim: Material, stripes: Material, lamps: Material) -> void:
	var fence := kit.shadowless(ArenaKit.beam(CYAN, 0.10, 0.0, 5.0))
	var people: Array[Transform3D] = []
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI * 0.5)
		var at := Transform3D(turn, turn * Vector3(0, 0, HALF))
		kit.solid_box(at.translated_local(Vector3(0, 14, 1.5)), Vector3(HALF * 2 + 6, 30, 3))
		for s: float in [-1.0, 1.0]:
			# Concrete wall on both sides of the tunnel mouth.
			var part := at.translated_local(Vector3(s * (HALF + 3.0) * 0.5, 0, 0))
			var length := HALF - 3.0
			kit.box(trim, part.translated_local(Vector3(0, 1.1, 0.5)), Vector3(length, 2.2, 1.0), PAVING * 0.9)
			kit.box(stripes, part.translated_local(Vector3(0, 1.7, -0.03)), Vector3(length, 0.4, 0.06), YELLOW)
			kit.box(lamps, part.translated_local(Vector3(0, 2.26, 0.3)), Vector3(length, 0.1, 0.16), CYAN)
			kit.quad(fence, part * Vector3(-length * 0.5, 2.2, 0.3), part * Vector3(length * 0.5, 2.2, 0.3), part * Vector3(length * 0.5, 7.0, 0.3), part * Vector3(-length * 0.5, 7.0, 0.3))
			var stand_at := at.translated_local(Vector3(s * 31.0, 1.2, 2.4))
			kit.stand(trim, stand_at, 38.0, 7, people, STEEL * 1.2, 1.3, 0.8, 0.75)
			kit.box(trim, stand_at.translated_local(Vector3(0, 11.0, 6.0)), Vector3(40, 0.4, 9), STEEL)
			kit.box(lamps, stand_at.translated_local(Vector3(0, 10.9, 1.4)), Vector3(40, 0.2, 0.14), PINK if i % 2 else CYAN)
			for x: float in [-19.0, 19.0]:
				kit.bar(trim, stand_at * Vector3(x, -1.2, 9.4), stand_at * Vector3(x, 11, 9.4), 0.6, STEEL)
	kit.crowd(people, [Color(0.55, 0.20, 0.16), Color(0.18, 0.30, 0.50), Color(0.62, 0.58, 0.52), Color(0.62, 0.42, 0.12), Color(0.16, 0.18, 0.24)], 0.2)
	# The city goes on behind the walls.
	kit.arc(trim, Vector3(0, -0.12, 0), HALF, 700.0, 0.0, TAU, ASPHALT, 40)
	for x in range(-7, 8):
		for z in range(-7, 8):
			var spot := Vector2(x * 34.0 + kit.rng.randf_range(-3, 3), z * 34.0 + kit.rng.randf_range(-3, 3))
			var far := maxf(absf(spot.x), absf(spot.y))
			if far < 92.0:
				continue
			var tall := kit.rng.randf_range(16, 40) + 60.0 * pow(kit.rng.randf(), 4.0) + (far - 92.0) * 0.1
			var wide := Vector2(kit.rng.randf_range(16, 25), kit.rng.randf_range(16, 25))
			var wall := WALLS[kit.rng.randi() % WALLS.size()] * 0.8
			kit.box(facade, Transform3D(Basis.IDENTITY, Vector3(spot.x, tall * 0.5, spot.y)), Vector3(wide.x, tall, wide.y), wall, false, false)
			if tall > 45.0:
				kit.box(facade, Transform3D(Basis.IDENTITY, Vector3(spot.x, tall + 5.0, spot.y)), Vector3(wide.x * 0.6, 10, wide.y * 0.6), wall, false, false)
				kit.box(lamps, Transform3D(Basis.IDENTITY, Vector3(spot.x, tall + 10.6, spot.y)), Vector3.ONE * 1.2, RED)


func _build_sky(kit: ArenaKit) -> void:
	var sun := add_sun(Vector3.ZERO, Color(1.0, 0.74, 0.52), 1.7, 120.0)
	sun.basis = Basis.looking_at(-SUN)
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI * 0.5)
		kit.omni(turn * Vector3(31, 6.5, 31), WARM, 3.0, 20.0).light_specular = 0.2
	kit.omni(Vector3(0, 8, 0), WARM, 3.0, 20.0).light_specular = 0.2
	var env := base_environment(1.05)
	env.background_mode = Environment.BG_SKY
	env.sky = sky_from(preload("res://scripts/arena/shaders/sky_sunset.gdshader"), {clouds = ArenaKit.noise(&"clouds"), sun_dir = SUN * Vector3(1, 0.4, 1)})
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.58, 0.78)
	env.ambient_light_energy = 1.15
	env.fog_light_color = Color(0.46, 0.30, 0.34)
	env.fog_density = 0.0024
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.glow_intensity = 0.7
	add_environment(env)
