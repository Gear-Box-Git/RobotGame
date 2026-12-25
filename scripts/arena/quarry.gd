extends Arena
## Desert canyon. The ground, cliffs, shelf and mesa are one height field that is both drawn and
## collided with; a timber bridge joins the two high places. Buried charges guard three lanes.

const GRID := 67
const RADIUS := 39.0
const HIGH := 5.0
const BENCH := 7.0
const BRIDGE_Z := -1.0
const BRIDGE_FROM := -15.4
const BRIDGE_TO := 11.4
const BRIDGE_TOP := 5.06
const CHARGES: Array[Vector2] = [Vector2(0, 17), Vector2(31, -2), Vector2(3, -29)]
const SUN := Vector3(0.62, 0.95, 0.55)
const WOOD := Color(0.42, 0.27, 0.16)
const IRON := Color(0.24, 0.21, 0.20)
const YELLOW := Color(0.92, 0.60, 0.08)

const SPAWNS: Array[Vector2] = [Vector2(-10, 29), Vector2(12, 30), Vector2(29, 15), Vector2(29, -17), Vector2(16.5, -26.5),
	Vector2(-11, -31), Vector2(-26, -8), Vector2(17.5, -5)]

var _noise := FastNoiseLite.new()
var _heights := PackedFloat32Array()


func spawn_points() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for at in SPAWNS:
		out.append(spawn(Vector3(at.x, height_at(at.x, at.y), at.y)))
	return out


func preview_camera() -> Transform3D:
	var from := Vector3(-3, 21, 43)
	return Transform3D(Basis.looking_at(Vector3(0.5, 0, -4) - from), from)


func bounds() -> AABB:
	return AABB(Vector3(-RADIUS, -0.5, -RADIUS), Vector3(RADIUS * 2, 16, RADIUS * 2))


## Ground height of the drawn surface.
func height_at(x: float, z: float) -> float:
	var fx := clampf(x + GRID, 0.0, GRID * 2 - 0.001)
	var fz := clampf(z + GRID, 0.0, GRID * 2 - 0.001)
	var i := int(fx)
	var k := int(fz)
	var u := fx - i
	var v := fz - k
	var row := GRID * 2 + 1
	var h00 := _heights[k * row + i]
	var h11 := _heights[(k + 1) * row + i + 1]
	var h10 := _heights[k * row + i + 1]
	var h01 := _heights[(k + 1) * row + i]
	# Same diagonal as the physics engine uses, or wheels would sink into the drawn ground.
	if u + v < 1.0:
		return h00 + (h10 - h00) * u + (h01 - h00) * v
	return h11 + (h01 - h11) * (1.0 - u) + (h10 - h11) * (1.0 - v)


static func _rounded(p: Vector2, center: Vector2, half: Vector2, radius: float) -> float:
	var q := (p - center).abs() - half + Vector2(radius, radius)
	return q.max(Vector2.ZERO).length() + minf(maxf(q.x, q.y), 0.0) - radius


## Slope from HIGH at `top` down to zero at `foot`.
static func _slope(p: Vector2, top: Vector2, foot: Vector2, width: float) -> float:
	var dir := foot - top
	var t := (p - top).dot(dir) / dir.length_squared()
	var side := absf((p - top).cross(dir.normalized())) - width * 0.5
	if t < -0.12 or t > 1.0:
		return 0.0
	return HIGH * (1.0 - maxf(t, 0.0)) * (1.0 - smoothstep(0.0, 1.3, side))


## Distance from the middle at which the cliffs begin to rise.
func _cliff_foot(dir: Vector2) -> float:
	return RADIUS + 5.0 * _noise.get_noise_2d(dir.x * 45.0, dir.y * 45.0)


func _fence_point(angle: float) -> Vector3:
	var dir := Vector2.from_angle(angle)
	var reach := _cliff_foot(dir) + 2.2
	return Vector3(dir.x * reach, 0, dir.y * reach)


func _raw_height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var r := p.length()
	var rough := _noise.get_noise_2d(x * 3.0, z * 3.0)
	var h := 0.45 * (_noise.get_noise_2d(x * 1.2 + 300.0, z * 1.2) + 0.1)
	for at in SPAWNS:
		h *= smoothstep(3.5, 8.0, p.distance_to(at))
	for at in CHARGES:
		h *= smoothstep(4.0, 8.0, p.distance_to(at))
	var shelf := _rounded(p, Vector2(-29, -6), Vector2(15, 14), 4.0) + rough * 0.7 * smoothstep(5.0, 8.0, absf(z - BRIDGE_Z))
	var mesa := _rounded(p, Vector2(17.5, -2), Vector2(7.5, 9), 4.0) + rough * 0.7 * smoothstep(5.0, 8.0, absf(z - BRIDGE_Z))
	h = maxf(h, HIGH * (1.0 - smoothstep(0.0, 1.5, shelf)))
	h = maxf(h, HIGH * (1.0 - smoothstep(0.0, 1.5, mesa)))
	h = maxf(h, _slope(p, Vector2(-21, 8), Vector2(-21, 25), 9.0))
	h = maxf(h, _slope(p, Vector2(-14, -16), Vector2(3, -16), 8.5))
	h = maxf(h, _slope(p, Vector2(18, 7), Vector2(18, 24), 9.0))
	var dir := p / maxf(r, 0.001)
	var out := r - _cliff_foot(dir) - rough * 1.6
	if out > 0.0:
		var step := floorf(out / 11.0)
		var part := out - step * 11.0
		var cliff := BENCH * (minf(step, 3.0) + (smoothstep(0.0, 3.2, part) if step < 3.0 else 0.0))
		h = maxf(h, cliff + rough * minf(out, 1.0) * 0.8)
	return h


func _build() -> void:
	_noise.seed = 21
	_noise.frequency = 0.03
	_noise.fractal_octaves = 3
	var kit := ArenaKit.new(self, 303)
	var ground := ArenaKit.rock()
	var stone := ArenaKit.rock({sand_level = 0.45})
	var wood := ArenaKit.surface({panel = Vector2(0.55, 30.0), seam = 0.025, metallic = 0.0, roughness = 0.9, wear = 0.35, wear_color = Color(0.62, 0.47, 0.32), grime = 0.4, bevel = 0.03, ground_shade = -100.0})
	var iron := ArenaKit.surface({metallic = 0.4, roughness = 0.65, wear = 0.5, wear_color = Color(0.55, 0.30, 0.16), grime = 0.5, ground_shade = -100.0})
	var stripes := ArenaKit.surface({metallic = 0.1, roughness = 0.7, wear = 0.8, wear_color = Color(0.45, 0.28, 0.18), grime = 0.4, stripe = 1.0, ground_shade = -100.0})
	_build_terrain(kit, ground)
	_build_rocks(kit, stone)
	_build_bridge(kit, wood, iron, stripes)
	_build_works(kit, wood, iron, stripes, stone)
	_build_plants(kit)
	_build_charges(kit, iron, stripes)
	_build_sky()
	kit.finish()


func _build_terrain(kit: ArenaKit, ground: Material) -> void:
	var row := GRID * 2 + 1
	_heights.resize(row * row)
	for k in row:
		for i in row:
			_heights[k * row + i] = _raw_height(i - GRID, k - GRID)
	var shape := HeightMapShape3D.new()
	shape.map_width = row
	shape.map_depth = row
	shape.map_data = _heights
	var node := CollisionShape3D.new()
	node.shape = shape
	kit.body.add_child(node)

	var out := kit.batch(ground)
	for k in row:
		for i in row:
			var h := _heights[k * row + i]
			var dx := _heights[k * row + mini(i + 1, row - 1)] - _heights[k * row + maxi(i - 1, 0)]
			var dz := _heights[mini(k + 1, row - 1) * row + i] - _heights[maxi(k - 1, 0) * row + i]
			out.verts.append(Vector3(i - GRID, h, k - GRID))
			out.normals.append(Vector3(-dx, 2.0, -dz).normalized())
			# Hollows next to higher ground are darker.
			var around := maxf(absf(dx), absf(dz))
			var shade := 1.0 - 0.28 * smoothstep(0.4, 4.0, around)
			out.colors.append(Color(shade, shade, shade))
			if i < row - 1 and k < row - 1:
				var a := k * row + i
				out.indices.append_array([a, a + 1, a + row, a + 1, a + row + 1, a + row])
	out.tangents.resize(out.verts.size() * 4)
	out.uvs.resize(out.verts.size())
	out.uv2s.resize(out.verts.size())
	for i in out.verts.size():
		out.tangents[i * 4] = 1.0
		out.tangents[i * 4 + 3] = 1.0

	# Invisible fence halfway up the first cliff. Robots thrown onto the bench could not get back.
	const PANELS := 64
	for i in PANELS:
		var a := _fence_point(i * TAU / PANELS)
		var b := _fence_point((i + 1) * TAU / PANELS)
		var outward := (b - a).cross(Vector3.UP).normalized()
		if outward.dot(a) < 0.0:
			outward = -outward
		kit.solid_box(Transform3D(Basis.looking_at(-outward), (a + b) * 0.5 + outward + Vector3.UP * 22.0),
			Vector3(a.distance_to(b) + 0.6, 44, 2))


func _build_rocks(kit: ArenaKit, stone: Material) -> void:
	# x, z, radius. Either 7 m clear of everything else or leaning on a wall.
	for r: Vector3 in [Vector3(-6, 9.6, 2.3), Vector3(1.5, 28, 2.5), Vector3(10, -21.5, 2.7), Vector3(36, 7, 3.2), Vector3(24, -29.5, 3.0),
			Vector3(-23, -31, 3.2), Vector3(29, 27, 3.4), Vector3(-31, 19, 3.6), Vector3(-25, 32, 3.0), Vector3(37.5, -9, 3.0), Vector3(-1, 38, 3.4), Vector3(4, -39, 3.0)]:
		var turn := Basis(Vector3.UP, kit.rng.randf() * TAU)
		var size := Vector3(1.0, kit.rng.randf_range(0.85, 1.15), kit.rng.randf_range(0.85, 1.1)) * r.z
		kit.boulder(stone, Transform3D(turn, Vector3(r.x, height_at(r.x, r.y) + r.z * 0.42, r.y)), size)
	# Fallen blocks at the foot of the cliffs and on the benches, out of reach.
	for i in 60:
		var a := kit.rng.randf() * TAU
		var reach := kit.rng.randf_range(43, 62)
		var x := sin(a) * reach
		var z := cos(a) * reach
		var s := kit.rng.randf_range(0.6, 2.2)
		kit.boulder(stone, Transform3D(Basis(Vector3.UP, a), Vector3(x, height_at(x, z) + s * 0.2, z)), Vector3(s, s * 0.8, s * 1.1), Color.WHITE, false)
	# Buttes on the horizon.
	for i in 15:
		var a := (i + kit.rng.randf_range(-0.3, 0.3)) * TAU / 15
		var reach := kit.rng.randf_range(150, 330)
		var s := kit.rng.randf_range(22, 48)
		var high := kit.rng.randf_range(26, 62)
		var base := Vector3(sin(a) * reach, 14, cos(a) * reach)
		kit.boulder(stone, Transform3D(Basis(Vector3.UP, a), base), Vector3(s * 1.5, high * 0.45, s * 1.3), Color.WHITE, false, 2, 0.6)
		kit.boulder(stone, Transform3D(Basis(Vector3.UP, a * 2.0), base + Vector3.UP * high * 0.35), Vector3(s, high * 0.95, s * 0.8), Color.WHITE, false, 2, 0.62)
	# Plain beyond the rim.
	kit.arc(stone, Vector3(0, BENCH * 3.0 - 0.6, 0), 65.0, 700.0, 0.0, TAU, Color.WHITE, 40)
	var places: Array[Transform3D] = []
	while places.size() < 260:
		var x := kit.rng.randf_range(-38, 38)
		var z := kit.rng.randf_range(-38, 38)
		var s := kit.rng.randf_range(0.05, 0.16)
		if Vector2(x, z).length() < 41.0:
			places.append(Transform3D(Basis(Vector3.UP, kit.rng.randf() * TAU).scaled(Vector3(s, s * 0.7, s * 1.2)), Vector3(x, height_at(x, z) + s * 0.1, z)))
	kit.scatter(stone, places, func(sub: ArenaKit) -> void: sub.boulder(stone, Transform3D.IDENTITY, Vector3.ONE, Color.WHITE, false, 1), "Pebbles")


func _build_bridge(kit: ArenaKit, wood: Material, iron: Material, stripes: Material) -> void:
	var middle := (BRIDGE_FROM + BRIDGE_TO) * 0.5
	var length := BRIDGE_TO - BRIDGE_FROM
	var across := Basis(Vector3.UP, PI * 0.5)
	const WIDTH := 7.8
	kit.box(wood, Transform3D(across, Vector3(middle, BRIDGE_TOP - 0.15, BRIDGE_Z)), Vector3(WIDTH, 0.3, length), WOOD)
	kit.solid_box(Transform3D(Basis.IDENTITY, Vector3(middle, BRIDGE_TOP - 0.3, BRIDGE_Z)), Vector3(length, 0.6, WIDTH))
	for end: float in [-1.0, 1.0]:
		var turn := Basis(Vector3.UP, end * PI * 0.5)
		kit.ramp(wood, wood, Transform3D(turn, Vector3(middle + end * (length * 0.5 + 0.4), HIGH - 0.01, BRIDGE_Z)), Vector3(WIDTH, 0.07, 0.8), WOOD, WOOD)
	for side: float in [-1.0, 1.0]:
		var z := BRIDGE_Z + side * (WIDTH * 0.5 - 0.14)
		kit.box(wood, Transform3D(Basis.IDENTITY, Vector3(middle, BRIDGE_TOP + 0.16, z)), Vector3(length, 0.32, 0.28), WOOD * 1.25, true)
		kit.box(iron, Transform3D(Basis.IDENTITY, Vector3(middle, BRIDGE_TOP - 0.42, z)), Vector3(length, 0.34, 0.24), IRON)
		for i in 9:
			var x := lerpf(BRIDGE_FROM + 1.4, BRIDGE_TO - 1.4, i / 8.0)
			kit.box(wood, Transform3D(Basis.IDENTITY, Vector3(x, BRIDGE_TOP + 0.6, z)), Vector3(0.16, 0.9, 0.16), WOOD * 0.9)
		kit.bar(iron, Vector3(BRIDGE_FROM + 1.4, BRIDGE_TOP + 0.95, z), Vector3(BRIDGE_TO - 1.4, BRIDGE_TOP + 0.95, z), 0.06, IRON * 1.4)
		for x: float in [-7.5, 3.5]:
			var foot := Vector3(x, 0, z)
			kit.box(wood, Transform3D(Basis.IDENTITY, Vector3(x, 2.1, z)), Vector3(0.5, 5.2, 0.5), WOOD * 0.85, true)
			kit.box(stripes, Transform3D(Basis.IDENTITY, Vector3(x, 1.3, z)), Vector3(0.54, 0.9, 0.54), YELLOW)
			for s: float in [-1.0, 1.0]:
				kit.bar(wood, foot + Vector3(0, 3.1, 0), foot + Vector3(s * 1.8, 4.6, 0), 0.24, WOOD * 0.8)
	for x: float in [-7.5, 3.5]:
		kit.box(wood, Transform3D(Basis.IDENTITY, Vector3(x, BRIDGE_TOP - 0.5, BRIDGE_Z)), Vector3(0.4, 0.4, WIDTH), WOOD * 0.8)


func _build_works(kit: ArenaKit, wood: Material, iron: Material, stripes: Material, stone: Material) -> void:
	# Spectator scaffolds on the first bench.
	var people: Array[Transform3D] = []
	for a: float in [0.42, 2.1, 3.6, 5.1]:
		var turn := Basis(Vector3.UP, a)
		var at := Transform3D(turn, turn * Vector3(0, BENCH + 1.6, 43.6))
		kit.stand(wood, at, 17.0, 5, people, WOOD * 1.1)
		kit.box(iron, at.translated_local(Vector3(0, -0.2, 3.2)), Vector3(18, 0.4, 7.4), IRON)
		for x: float in [-8.8, 8.8]:
			for z: float in [-0.2, 6.6]:
				kit.bar(iron, at * Vector3(x, -9, z), at * Vector3(x, 7.6, z), 0.2, IRON * 1.2)
		for x in 5:
			kit.bar(iron, at * Vector3(x * 4.4 - 8.8, -9, -0.2), at * Vector3(x * 4.4 - 8.8, -0.2, -0.2), 0.2, IRON * 1.2)
		# Striped canvas roof.
		for x in 9:
			var tint := Color(0.75, 0.24, 0.12) if x % 2 else Color(0.85, 0.78, 0.65)
			kit.box(wood, at * Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(x * 2.0 - 8.0, 7.4, 3.2)), Vector3(2.0, 0.08, 8.0), tint)
	kit.crowd(people, [Color(0.85, 0.75, 0.6), Color(0.70, 0.25, 0.14), Color(0.25, 0.42, 0.50), Color(0.85, 0.60, 0.20), Color(0.35, 0.28, 0.22)])

	# Tower crane on the rim.
	var foot := Vector3(-34, 20, -50)
	kit.truss(iron, foot, foot + Vector3.UP * 30, 2.6, YELLOW * 0.9)
	kit.truss(iron, foot + Vector3(-14, 31, -9), foot + Vector3(36, 31, 23), 2.0, YELLOW * 0.9)
	kit.box(iron, Transform3D(Basis.IDENTITY, foot + Vector3(-11, 29.6, -7)), Vector3(4, 3, 4), IRON)
	kit.box(iron, Transform3D(Basis.IDENTITY, foot + Vector3(1.6, 28.6, 1.2)), Vector3(2.4, 2.8, 2.4), YELLOW)
	kit.bar(iron, foot + Vector3(0, 38, 0), foot + Vector3(32, 32, 20.4), 0.14, IRON)
	kit.bar(iron, foot + Vector3(0, 38, 0), foot + Vector3(-13, 32, -8.3), 0.14, IRON)
	kit.bar(iron, foot + Vector3(0, 31, 0), foot + Vector3(0, 38, 0), 0.7, YELLOW)
	var hook := foot + Vector3(27, 30, 17.2)
	kit.bar(iron, hook, hook + Vector3.DOWN * 13, 0.12, IRON)
	kit.boulder(stone, Transform3D(Basis.IDENTITY, hook + Vector3.DOWN * 15), Vector3(2.6, 2.0, 2.2), Color.WHITE, false)
	# Conveyor and spoil heap.
	kit.truss(iron, Vector3(38, 15, -44), Vector3(62, 34, -62), 1.8, IRON * 1.5)
	kit.bar(iron, Vector3(38, 16.2, -44), Vector3(62, 35.2, -62), 0.9, IRON * 0.6)
	for t: float in [0.35, 0.8]:
		var p := Vector3(38, 15, -44).lerp(Vector3(62, 34, -62), t)
		kit.truss(iron, Vector3(p.x, 10, p.z), p, 1.2, IRON * 1.5)
	# Water tower and shed.
	var tank := Vector3(48, 21, 40)
	kit.cylinder(wood, Transform3D(Basis.IDENTITY, tank + Vector3.UP * 10), 3.4, 3.4, 5.0, WOOD * 1.2, 16)
	kit.cylinder(iron, Transform3D(Basis.IDENTITY, tank + Vector3.UP * 13.3), 3.8, 0.2, 1.8, Color(0.5, 0.2, 0.12), 16)
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		kit.bar(wood, tank + Vector3(c.x * 2.9, -2, c.y * 2.9), tank + Vector3(c.x * 2.1, 7.6, c.y * 2.1), 0.36, WOOD)
	# Tunnel mouth in the shelf's cliff, timber framed.
	for z: float in [-7.4, -10.6]:
		kit.box(wood, Transform3D(Basis.IDENTITY, Vector3(-12.85, 1.6, z)), Vector3(0.4, 3.4, 0.4), WOOD)
	kit.box(wood, Transform3D(Basis.IDENTITY, Vector3(-12.85, 3.3, -9)), Vector3(0.5, 0.45, 4.2), WOOD)
	kit.box(iron, Transform3D(Basis.IDENTITY, Vector3(-13.3, 1.6, -9)), Vector3(1.0, 3.2, 2.9), Color(0.012, 0.01, 0.01))
	kit.box(stripes, Transform3D(Basis.IDENTITY, Vector3(-12.72, 1.5, -9)), Vector3(0.08, 0.4, 3.0), YELLOW)


func _build_plants(kit: ArenaKit) -> void:
	var green := ArenaKit.surface({metallic = 0.0, roughness = 0.9, wear = 0.0, grime = 0.4, bevel = 0.0, ground_shade = -100.0})
	var places: Array[Transform3D] = []
	for i in 34:
		var a := kit.rng.randf() * TAU
		var reach := kit.rng.randf_range(43.5, 60)
		var x := sin(a) * reach
		var z := cos(a) * reach
		var flat := absf(height_at(x + 0.7, z) - height_at(x - 0.7, z)) + absf(height_at(x, z + 0.7) - height_at(x, z - 0.7))
		if flat < 0.7:
			places.append(Transform3D(Basis(Vector3.UP, kit.rng.randf() * TAU).scaled(Vector3.ONE * kit.rng.randf_range(0.7, 1.4)), Vector3(x, height_at(x, z) - 0.1, z)))
	var skin := Color(0.20, 0.34, 0.15)
	kit.scatter(green, places, func(sub: ArenaKit) -> void:
		sub.cylinder(green, Transform3D(Basis.IDENTITY, Vector3(0, 1.7, 0)), 0.30, 0.26, 3.4, skin, 8, false)
		sub.cylinder(green, Transform3D(Basis.IDENTITY, Vector3(0, 3.5, 0)), 0.26, 0.08, 0.25, skin, 8)
		for s: float in [-1.0, 1.0]:
			var y := 1.5 + s * 0.25
			sub.bar(green, Vector3(0, y, 0), Vector3(s * 0.85, y + 0.1, 0), 0.30, skin)
			sub.cylinder(green, Transform3D(Basis.IDENTITY, Vector3(s * 0.85, y + 0.65, 0)), 0.19, 0.15, 1.3, skin, 7), "Cacti", true)
	var brush: Array[Transform3D] = []
	while brush.size() < 150:
		var x := kit.rng.randf_range(-60, 60)
		var z := kit.rng.randf_range(-60, 60)
		var steep := absf(height_at(x + 0.7, z) - height_at(x - 0.7, z)) + absf(height_at(x, z + 0.7) - height_at(x, z - 0.7))
		if steep < 0.8:
			brush.append(Transform3D(Basis(Vector3.UP, kit.rng.randf() * TAU).scaled(Vector3.ONE * kit.rng.randf_range(0.5, 1.2)), Vector3(x, height_at(x, z), z)))
	var straw := Color(0.55, 0.46, 0.22)
	kit.scatter(green, brush, func(sub: ArenaKit) -> void:
		for i in 14:
			var lean := Basis(Vector3.UP, i * 2.4) * Vector3(0.22 + 0.02 * i, 0.55 - 0.02 * i, 0)
			var side := lean.cross(Vector3.UP).normalized() * 0.03
			sub.quad(green, side, -side, lean, lean, straw)
			sub.quad(green, -side, side, lean, lean, straw), "Grass")


func _build_charges(kit: ArenaKit, iron: Material, stripes: Material) -> void:
	for i in CHARGES.size():
		var at := Vector3(CHARGES[i].x, height_at(CHARGES[i].x, CHARGES[i].y), CHARGES[i].y)
		var lamp := kit.shadowless(ArenaKit.glow(1.5)) as ShaderMaterial
		var scorch := Color(0.05, 0.035, 0.03)
		kit.arc(iron, at + Vector3.UP * 0.02, 0.0, 1.5, 0, TAU, scorch, 20)
		kit.arc(stripes, at + Vector3.UP * 0.03, BlastCharge.RADIUS - 0.45, BlastCharge.RADIUS, 0, TAU, YELLOW, 28)
		kit.arc(lamp, at + Vector3.UP * 0.035, BlastCharge.RADIUS - 0.62, BlastCharge.RADIUS - 0.5, 0, TAU, Color(1.0, 0.03, 0.01), 28)
		kit.arc(lamp, at + Vector3.UP * 0.035, 0.55, 0.85, 0, TAU, Color(1.0, 0.03, 0.01), 20)
		for s in 4:
			var turn := Basis(Vector3.UP, s * PI * 0.5 + PI * 0.25)
			kit.patch(lamp, Transform3D(turn, at + turn * Vector3(0, 0.035, 2.2)), Vector2(0.16, 1.6), Color(1.0, 0.03, 0.01))
		var charge := BlastCharge.create(at, 9.0 + i * 6.0, 18.0)
		charge.lamp = lamp
		add_hazard(charge)


func _build_sky() -> void:
	var sun := add_sun(Vector3.ZERO, Color(1.0, 0.88, 0.70), 2.0, 110.0)
	sun.basis = Basis.looking_at(-SUN)
	var env := base_environment(0.92)
	env.background_mode = Environment.BG_SKY
	env.sky = sky_from(preload("res://scripts/arena/shaders/sky_desert.gdshader"), {clouds = ArenaKit.noise(&"clouds"), sun_dir = SUN})
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.fog_light_color = Color(0.84, 0.70, 0.56)
	env.fog_density = 0.0022
	env.ssao_enabled = true
	env.ssao_radius = 1.8
	env.glow_intensity = 0.3
	add_environment(env)

	var dust := GPUParticles3D.new()
	dust.name = "Dust"
	dust.amount = 26
	dust.lifetime = 14.0
	dust.preprocess = 14.0
	dust.position.y = 1.5
	dust.visibility_aabb = AABB(Vector3(-50, -4, -50), Vector3(100, 14, 100))
	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = Vector3(34, 1.0, 34)
	motion.direction = Vector3(1, 0.05, 0.3)
	motion.spread = 12.0
	motion.gravity = Vector3.ZERO
	motion.initial_velocity_min = 0.8
	motion.initial_velocity_max = 1.8
	motion.scale_min = 5.0
	motion.scale_max = 11.0
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.07), Color(1, 1, 1, 0)])
	fade.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	motion.color_ramp = ramp
	dust.process_material = motion
	var soft := Gradient.new()
	soft.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var puff := GradientTexture2D.new()
	puff.gradient = soft
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(0.5, 0.0)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.vertex_color_use_as_albedo = true
	look.albedo_color = Color(0.86, 0.68, 0.50)
	look.albedo_texture = puff
	var quad := QuadMesh.new()
	quad.material = look
	dust.draw_pass_1 = quad
	add_child(dust)
