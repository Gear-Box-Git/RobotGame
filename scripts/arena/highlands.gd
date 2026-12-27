extends Arena
## The largest arena: rolling hills under a thunderstorm, with a stone circle in the middle, a ruined castle,
## a village, a wood and a pond. Lightning picks its places on the open ground.

const RADIUS := 80.0
const GRID := 104
const HILLS := 7.5
## Metres over which the hills give way to level ground. Shorter makes slopes that robots slide down.
const BLEND := 24.0
const CLIFF := 9.0
const SPAWN_R := 63.0
const CIRCLE := 11.0
const CIRCLE_H := 2.4
const CASTLE := Vector2(-36, -20)
const CASTLE_HALF := 14.0
const VILLAGE := Vector2(43, 34)
const WOOD := Vector2(-40, 38)
const POND := Vector2(20, -37)
const POND_R := 11.0
const SUN := Vector3(0.6, 0.62, 0.45)

const STONE := Color(0.40, 0.41, 0.42)
const TIMBER := Color(0.30, 0.20, 0.13)
const THATCH := Color(0.42, 0.33, 0.17)
const PLASTER := Color(0.66, 0.62, 0.53)
const BLUE := Color(0.55, 0.78, 1.0)
const LIME := Color(0.35, 1.0, 0.18)

var _noise := FastNoiseLite.new()
var _terrain: ArenaTerrain


static func _polar(degrees: float, distance: float) -> Vector2:
	return Vector2.from_angle(deg_to_rad(degrees)) * distance


static func _spawns() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i in 8:
		out.append(_polar(4.0 + 45.0 * i, SPAWN_R))
	return out


## Middle and radius of ground that is levelled, at whatever height the hills have there.
static func _level_places() -> Array[Vector3]:
	var out: Array[Vector3] = [Vector3(CASTLE.x, CASTLE.y, CASTLE_HALF * 1.45), Vector3(VILLAGE.x, VILLAGE.y, 18.0)]
	for at in _spawns():
		out.append(Vector3(at.x, at.y, 5.0))
	for at in _pads():
		out.append(Vector3(at.x, at.y, 3.0))
	return out


static func _pads() -> Array[Vector2]:
	return [_polar(92.0, 36.0), _polar(165.0, 30.0), _polar(262.0, 36.0), _polar(358.0, 34.0)]


func spawn_points() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for at in _spawns():
		out.append(spawn(_on_ground(at)))
	return out


func preview_camera() -> Transform3D:
	var from := Vector3(-14, 34, 82)
	return Transform3D(Basis.looking_at(Vector3(-2, 0, 0) - from), from)


func bounds() -> AABB:
	return AABB(Vector3(-RADIUS, -2.5, -RADIUS), Vector3(RADIUS * 2, 26, RADIUS * 2))


## Ground height of the drawn surface.
func height_at(x: float, z: float) -> float:
	return _terrain.height_at(x, z)


func _on_ground(at: Vector2) -> Vector3:
	return Vector3(at.x, height_at(at.x, at.y), at.y)


## Distance from the middle at which the cliffs begin to rise.
func _cliff_foot(dir: Vector2) -> float:
	return RADIUS + 6.0 * _noise.get_noise_2d(dir.x * 110.0, dir.y * 110.0)


func _hill(p: Vector2) -> float:
	return HILLS * (_noise.get_noise_2d(p.x, p.y) + 0.25)


func _raw_height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var r := p.length()
	var h := _hill(p)
	for place in _level_places():
		var middle := Vector2(place.x, place.y)
		var distance := p.distance_to(middle)
		if distance < place.z + BLEND:
			h = lerpf(_hill(middle), h, smoothstep(place.z, place.z + BLEND, distance))
	h = lerpf(CIRCLE_H, h, smoothstep(CIRCLE + 3.5, CIRCLE + 20.0, r))
	h = lerpf(-1.3, h, smoothstep(POND_R * 0.5, POND_R + 9.0, p.distance_to(POND)))
	var out := r - _cliff_foot(p / maxf(r, 0.001)) - _noise.get_noise_2d(x * 5.0, z * 5.0) * 2.0
	if out > 0.0:
		h = maxf(h, h * maxf(1.0 - out / 6.0, 0.0) + CLIFF * smoothstep(0.0, 4.0, out) + out * 0.10 + _noise.get_noise_2d(x * 3.0, z * 3.0) * 2.0)
	return h


func _build() -> void:
	_noise.seed = 1307
	_noise.frequency = 0.014
	_noise.fractal_octaves = 2
	_noise.fractal_gain = 0.3
	var kit := ArenaKit.new(self, 1212)
	var ground := ArenaKit.rock({sand = Color(0.27, 0.32, 0.14), sand_dark = Color(0.17, 0.23, 0.10), rock_a = Color(0.30, 0.30, 0.30), rock_b = Color(0.42, 0.42, 0.41), rock_c = Color(0.19, 0.20, 0.19)})
	var stone := ArenaKit.rock({sand = Color(0.27, 0.32, 0.17), sand_dark = Color(0.30, 0.31, 0.29), rock_a = Color(0.36, 0.37, 0.38), rock_b = Color(0.50, 0.50, 0.49), rock_c = Color(0.22, 0.23, 0.23), sand_level = 0.5})
	var masonry := ArenaKit.surface({panel = Vector2(1.1, 0.6), seam = 0.05, metallic = 0.0, roughness = 0.95, wear = 0.5, wear_color = Color(0.58, 0.58, 0.55), grime = 1.0, grime_color = Color(0.09, 0.12, 0.05), bevel = 0.07, ground_shade = -100.0})
	var wood := ArenaKit.surface({panel = Vector2(0.4, 30.0), seam = 0.03, metallic = 0.0, roughness = 0.95, wear = 0.3, wear_color = Color(0.45, 0.36, 0.26), grime = 0.5, bevel = 0.03, ground_shade = -100.0})
	var plain := ArenaKit.surface({metallic = 0.0, roughness = 0.95, wear = 0.1, grime = 0.5, bevel = 0.02, ground_shade = -100.0})
	var lamps := kit.shadowless(ArenaKit.glow(1.5))
	_terrain = ArenaTerrain.new(GRID, _raw_height)
	_terrain.build(kit, ground)
	ArenaTerrain.fence(kit, func(dir: Vector2) -> float: return _cliff_foot(dir) + 1.6)
	_build_circle(kit, stone, plain)
	_build_castle(kit, masonry, wood)
	_build_village(kit, masonry, plain, wood, lamps)
	_build_wood(kit, wood, plain)
	_build_rocks(kit, stone, masonry)
	_build_pond()
	_build_plants(kit, plain)
	_build_rim(kit, stone, ground, wood)
	_build_storm(kit)
	_build_sky()
	kit.finish()


func _build_circle(kit: ArenaKit, stone: Material, plain: Material) -> void:
	const STONES := 10
	for i in STONES:
		var a := (i + 0.5) * TAU / STONES
		var turn := Basis(Vector3.UP, a)
		var foot := turn * Vector3(0, CIRCLE_H, CIRCLE)
		var tall := kit.rng.randf_range(3.8, 4.8)
		var fallen := i == 3 or i == 7
		var lean := turn * Basis(Vector3.RIGHT, kit.rng.randf_range(-0.07, 0.07)) * Basis(Vector3.BACK, kit.rng.randf_range(-0.06, 0.06))
		if fallen:
			kit.box(stone, Transform3D(turn, foot + Vector3.UP * 0.5), Vector3(2.0, 1.3, 1.6), Color.WHITE, true)
		else:
			kit.box(stone, Transform3D(lean, foot + Vector3.UP * (tall * 0.5 - 0.3)), Vector3(2.0, tall, 1.0), Color.WHITE, true)
	# Altar in the middle, inside a ring of trodden earth.
	kit.arc(plain, Vector3(0, CIRCLE_H + 0.02, 0), 3.4, 4.2, 0, TAU, Color(0.24, 0.20, 0.13), 40)
	add_charge_pad(kit, plain, Color(0.16, 0.17, 0.16), Vector3(0, CIRCLE_H + 0.02, 0), 2.6, LIME, 6.0, 20.0, 8.0)
	for at in _pads():
		add_charge_pad(kit, plain, Color(0.16, 0.17, 0.16), _on_ground(at) + Vector3.UP * 0.03, 2.0, LIME, 3.0 + 4.0 * (hazards.size() % 4), 20.0, 6.0)


func _build_castle(kit: ArenaKit, masonry: Material, wood: Material) -> void:
	var middle := _on_ground(CASTLE)
	var turn := Basis(Vector3.UP, 0.35)
	var base := Transform3D(turn, middle)
	# Each side: broken wall, gap of 8 m, broken wall.
	for i in 4:
		var side := base * Transform3D(Basis(Vector3.UP, i * PI * 0.5), Basis(Vector3.UP, i * PI * 0.5) * Vector3(0, 0, CASTLE_HALF))
		for s: float in [-1.0, 1.0]:
			for k in 3:
				var tall: float = [5.4, 4.0, 2.3][k] + kit.rng.randf_range(-0.5, 0.5)
				var at := side.translated_local(Vector3(s * (12.2 - k * 2.9), tall * 0.5 - 0.5, 0))
				kit.box(masonry, at, Vector3(2.9, tall + 1.0, 1.4), STONE * kit.rng.randf_range(0.9, 1.1), true, false)
				if k == 0:
					for c: float in [-0.9, 0.9]:
						kit.box(masonry, at.translated_local(Vector3(c, tall * 0.5 + 0.9, 0)), Vector3(0.8, 0.9, 1.4), STONE)
		# Corner tower.
		var foot := side * Vector3(CASTLE_HALF, 0, 0)
		var high: float = [9.5, 5.0, 12.0, 7.0][i]
		kit.cylinder(masonry, Transform3D(turn, foot + Vector3.UP * (high * 0.5 - 0.5)), 2.9, 2.5, high + 1.0, STONE, 14)
		for k in 7:
			var a := k * TAU / 7
			kit.box(masonry, Transform3D(Basis(Vector3.UP, a), foot + Vector3(sin(a) * 2.2, high + 0.4, cos(a) * 2.2)), Vector3(1.0, 1.0, 0.6), STONE * 1.05)
		var post := CylinderShape3D.new()
		post.radius = 2.75
		post.height = high + 1.0
		var node := CollisionShape3D.new()
		node.shape = post
		node.position = foot + Vector3.UP * (high * 0.5 - 0.5)
		kit.body.add_child(node)
	# What is left of the keep, with a wooden floor that can be driven up to.
	var keep := base.translated_local(Vector3(-4.0, 0, 0))
	kit.box(masonry, keep.translated_local(Vector3(0, 0.9, 0)), Vector3(7.6, 2.2, 8.4), STONE * 0.95, true, false)
	kit.patch(wood, keep.translated_local(Vector3(0, 2.02, 0)), Vector2(7.6, 8.4), TIMBER * 1.4)
	kit.ramp(wood, masonry, keep * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(7.0, 0, 0)), Vector3(7.0, 2.0, 6.4), TIMBER * 1.4, STONE * 0.8)
	kit.box(masonry, keep.translated_local(Vector3(-3.5, 3.2, 0)), Vector3(0.7, 2.4, 8.4), STONE, true)


func _cottage(kit: ArenaKit, masonry: Material, plain: Material, wood: Material, lamps: Material, at: Transform3D, size: Vector3) -> void:
	kit.box(plain, at.translated_local(Vector3(0, size.y * 0.5 - 0.2, 0)), size + Vector3(0, 0.4, 0), PLASTER, true, false)
	kit.box(masonry, at.translated_local(Vector3(0, 0.3, 0)), Vector3(size.x + 0.2, 0.9, size.z + 0.2), STONE)
	var slant := atan2(2.4, size.z * 0.5)
	for s: float in [-1.0, 1.0]:
		kit.box(plain, at * Transform3D(Basis(Vector3.RIGHT, s * slant), Vector3(0, size.y + 1.15, s * size.z * 0.27)), Vector3(size.x + 1.2, 0.4, size.z * 0.5 / cos(slant) + 1.0), THATCH)
		# Gable.
		var x := s * size.x * 0.5
		var tri: Array[Vector3] = [at * Vector3(x, size.y, size.z * 0.5), at * Vector3(x, size.y, -size.z * 0.5), at * Vector3(x, size.y + 2.3, 0)]
		if s > 0.0:
			kit.quad(plain, tri[0], tri[1], tri[2], tri[2], PLASTER)
		else:
			kit.quad(plain, tri[1], tri[0], tri[2], tri[2], PLASTER)
		for t: float in [-1.0, 1.0]:
			kit.box(wood, at.translated_local(Vector3(x, size.y * 0.5, t * size.z * 0.5)), Vector3(0.3, size.y, 0.3), TIMBER)
			kit.box(lamps, at.translated_local(Vector3(t * size.x * 0.28, size.y * 0.58, s * (size.z * 0.5 + 0.02))), Vector3(1.0, 0.9, 0.08), Color(1.0, 0.68, 0.32))
		kit.box(wood, at.translated_local(Vector3(0, size.y - 0.1, s * size.z * 0.5)), Vector3(size.x, 0.3, 0.24), TIMBER)
	kit.box(wood, at.translated_local(Vector3(0, 1.1, size.z * 0.5 + 0.03)), Vector3(1.2, 2.2, 0.1), TIMBER * 0.8)
	kit.box(masonry, at.translated_local(Vector3(size.x * 0.32, size.y + 2.2, 0.6)), Vector3(0.9, 2.8, 0.9), STONE)


func _build_village(kit: ArenaKit, masonry: Material, plain: Material, wood: Material, lamps: Material) -> void:
	var middle := _on_ground(VILLAGE)
	kit.arc(plain, middle + Vector3.UP * 0.02, 0.0, 6.5, 0, TAU, Color(0.27, 0.22, 0.15), 32)
	# Well on the square.
	kit.cylinder(masonry, Transform3D(Basis.IDENTITY, middle + Vector3.UP * 0.5), 1.2, 1.2, 1.4, STONE, 14)
	kit.solid_box(Transform3D(Basis.IDENTITY, middle + Vector3.UP * 0.6), Vector3(2.1, 1.4, 2.1))
	for s: float in [-1.0, 1.0]:
		kit.box(wood, Transform3D(Basis.IDENTITY, middle + Vector3(s * 1.0, 1.9, 0)), Vector3(0.18, 2.2, 0.18), TIMBER)
	kit.box(plain, Transform3D(Basis.IDENTITY, middle + Vector3.UP * 3.0), Vector3(2.8, 0.2, 2.0), THATCH)
	for i in 4:
		var a := i * PI * 0.5 + 0.5
		var turn := Basis(Vector3.UP, a)
		_cottage(kit, masonry, plain, wood, lamps, Transform3D(turn * Basis(Vector3.UP, PI), middle + turn * Vector3(0, 0, 12.5)), Vector3(8.0 + (i % 2) * 1.6, 3.0, 5.6))
	# Windmill on the way to the cliffs.
	var foot := _on_ground(VILLAGE + Vector2(-2, 24))
	kit.cylinder(masonry, Transform3D(Basis.IDENTITY, foot + Vector3.UP * 4.5), 3.2, 2.3, 10.0, PLASTER, 14)
	kit.cylinder(plain, Transform3D(Basis.IDENTITY, foot + Vector3.UP * 10.7), 2.7, 0.2, 2.6, THATCH, 14)
	kit.solid_box(Transform3D(Basis.IDENTITY, foot + Vector3.UP * 4.5), Vector3(5.2, 10, 5.2))
	var hub := Transform3D(Basis(Vector3.UP, PI - 0.5), foot + Vector3(-1.3, 9.4, -2.4))
	kit.box(wood, hub, Vector3(0.7, 0.7, 1.2), TIMBER)
	for i in 4:
		var blade := hub * Transform3D(Basis(Vector3.BACK, i * PI * 0.5 + 0.4), Vector3(0, 0, 0.6))
		kit.box(wood, blade.translated_local(Vector3(0, 3.6, 0)), Vector3(0.22, 7.2, 0.2), TIMBER)
		kit.box(plain, blade.translated_local(Vector3(0.75, 4.2, 0)), Vector3(1.4, 5.6, 0.08), PLASTER)
	# Haystacks.
	for p: Vector2 in [Vector2(-17, -7), Vector2(-15, 10), Vector2(8, -19)]:
		var at := _on_ground(VILLAGE + p)
		kit.cylinder(plain, Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.9), 1.6, 1.4, 2.2, THATCH * 1.4, 12)
		kit.cylinder(plain, Transform3D(Basis.IDENTITY, at + Vector3.UP * 2.6), 1.5, 0.1, 1.2, THATCH * 1.4, 12, false)
		kit.solid_box(Transform3D(Basis.IDENTITY, at + Vector3.UP * 1.0), Vector3(2.7, 2.2, 2.7))


func _build_wood(kit: ArenaKit, wood: Material, plain: Material) -> void:
	# Trunks stand far enough apart for the widest robot.
	var trees: Array[Vector2] = []
	var tries := 0
	while trees.size() < 28 and tries < 3000:
		tries += 1
		var at := WOOD + Vector2.from_angle(kit.rng.randf() * TAU) * 24.0 * sqrt(kit.rng.randf())
		if at.length() > 74.0 or not _is_free(at, 9.0) or trees.any(func(other: Vector2) -> bool: return other.distance_to(at) < 8.4):
			continue
		trees.append(at)
	for at in trees:
		var foot := _on_ground(at)
		var s := kit.rng.randf_range(0.9, 1.4)
		kit.cylinder(wood, Transform3D(Basis.IDENTITY, foot + Vector3.UP * 2.6), 0.55, 0.40, 6.0, TIMBER, 8, false)
		kit.solid_box(Transform3D(Basis.IDENTITY, foot + Vector3.UP * 3.0), Vector3(0.9, 7.0, 0.9))
		for k in 4:
			kit.cylinder(plain, Transform3D(Basis(Vector3.UP, k), foot + Vector3.UP * (5.2 + k * 1.9 * s)), (3.0 - k * 0.65) * s, 0.25, 2.9 * s, Color(0.075, 0.15, 0.075) * (1.0 + 0.13 * k), 9)


## Whether a place is that far from everything the hills are levelled for.
func _is_free(at: Vector2, margin: float) -> bool:
	if at.length() < CIRCLE + 3.0 + margin or at.distance_to(POND) < POND_R + 2.0:
		return false
	for spot in _spawns():
		if at.distance_to(spot) < margin:
			return false
	for spot in _pads():
		if at.distance_to(spot) < margin * 0.7:
			return false
	return true


func _build_rocks(kit: ArenaKit, stone: Material, masonry: Material) -> void:
	var placed: Array[Vector2] = []
	var tries := 0
	while placed.size() < 26 and tries < 3000:
		tries += 1
		var at := Vector2.from_angle(kit.rng.randf() * TAU) * kit.rng.randf_range(22, 74)
		if not _is_free(at, 9.0) or at.distance_to(CASTLE) < 27.0 or at.distance_to(VILLAGE) < 27.0 or at.distance_to(WOOD) < 26.0 \
				or placed.any(func(other: Vector2) -> bool: return other.distance_to(at) < 12.0):
			continue
		placed.append(at)
	for i in placed.size():
		var turn := Basis(Vector3.UP, kit.rng.randf() * TAU)
		if i % 3 == 2:
			# Dry stone wall.
			for k in 4:
				var spot := placed[i] + Vector2(turn.x.x, turn.x.z) * (k * 2.0 - 3.0)
				kit.box(masonry, Transform3D(turn, _on_ground(spot) + Vector3.UP * 0.4), Vector3(2.05, 1.7 + 0.2 * (k % 2), 0.9), STONE * kit.rng.randf_range(0.9, 1.15), true, false)
		else:
			var s := kit.rng.randf_range(1.7, 3.4)
			kit.boulder(stone, Transform3D(turn, _on_ground(placed[i]) + Vector3.UP * s * 0.35), Vector3(s, s * kit.rng.randf_range(0.8, 1.2), s * kit.rng.randf_range(0.8, 1.1)))


func _build_pond() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (POND_R + 7.0) * 2.0
	plane.material = ArenaKit.shader(preload("res://scripts/arena/shaders/water.gdshader"), {clouds = ArenaKit.noise(&"clouds")})
	var water := MeshInstance3D.new()
	water.name = "Pond"
	water.mesh = plane
	water.position = Vector3(POND.x, -0.75, POND.y)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)


func _build_plants(kit: ArenaKit, plain: Material) -> void:
	var tufts: Array[Transform3D] = []
	while tufts.size() < 1500:
		var at := Vector2(kit.rng.randf_range(-96, 96), kit.rng.randf_range(-96, 96))
		if at.length() < CIRCLE or at.distance_to(POND) < POND_R or _terrain.steepness(at.x, at.y) > 1.2:
			continue
		tufts.append(Transform3D(Basis(Vector3.UP, kit.rng.randf() * TAU).scaled(Vector3.ONE * kit.rng.randf_range(0.5, 1.2)), _on_ground(at)))
	var green := Color(0.24, 0.34, 0.11)
	kit.scatter(plain, tufts, func(sub: ArenaKit) -> void:
		for i in 12:
			var lean := Basis(Vector3.UP, i * 2.4) * Vector3(0.24 + 0.02 * i, 0.62 - 0.02 * i, 0)
			var side := lean.cross(Vector3.UP).normalized() * 0.035
			var tint := green if i % 4 else Color(0.40, 0.20, 0.36)
			sub.quad(plain, side, -side, lean, lean, tint)
			sub.quad(plain, -side, side, lean, lean, tint), "Grass")
	var trees: Array[Transform3D] = []
	for i in 520:
		var at := Vector2.from_angle(kit.rng.randf() * TAU) * kit.rng.randf_range(91, 101)
		var foot := _on_ground(at)
		if i % 2:
			at = at.normalized() * kit.rng.randf_range(108, 210)
			foot = Vector3(at.x, 10.0, at.y)
		trees.append(Transform3D(Basis(Vector3.UP, kit.rng.randf() * TAU).scaled(Vector3.ONE * kit.rng.randf_range(0.7, 1.5)), foot))
	kit.scatter(plain, trees, func(sub: ArenaKit) -> void:
		sub.cylinder(plain, Transform3D(Basis.IDENTITY, Vector3(0, 0.8, 0)), 0.35, 0.25, 2.0, TIMBER, 6, false)
		for k in 4:
			sub.cylinder(plain, Transform3D(Basis.IDENTITY, Vector3(0, 2.6 + k * 1.5, 0)), 2.2 - k * 0.48, 0.2, 2.3, Color(0.07, 0.14, 0.07) * (1.0 + 0.12 * k), 8), "Pines")


func _build_rim(kit: ArenaKit, stone: Material, ground: Material, wood: Material) -> void:
	kit.arc(ground, Vector3(0, 9.6, 0), 98.0, 700.0, 0.0, TAU, Color.WHITE, 48)
	var people: Array[Transform3D] = []
	for i in 8:
		var turn := Basis(Vector3.UP, i * PI * 0.25 + 0.2)
		var at := Transform3D(turn, turn * Vector3(0, CLIFF + 3.4, 86.5))
		kit.stand(wood, at, 20.0, 5, people, TIMBER * 1.5)
		kit.box(wood, at.translated_local(Vector3(0, -0.3, 3.2)), Vector3(21, 0.6, 7.4), TIMBER)
		for x: float in [-10.0, -3.4, 3.4, 10.0]:
			kit.bar(wood, at * Vector3(x, -13, -0.2), at * Vector3(x, 0, -0.2), 0.4, TIMBER)
		for x: float in [-10.0, 10.0]:
			kit.bar(wood, at * Vector3(x, 0, 6.6), at * Vector3(x, 10.0, 6.6), 0.3, TIMBER)
			# Banner.
			var flag := at.translated_local(Vector3(x, 8.4, 6.4))
			kit.box(wood, flag, Vector3(1.8, 3.0, 0.06), [Color(0.55, 0.08, 0.07), Color(0.10, 0.20, 0.45), Color(0.60, 0.42, 0.06)][i % 3])
	kit.crowd(people, [Color(0.55, 0.12, 0.10), Color(0.15, 0.26, 0.48), Color(0.62, 0.58, 0.48), Color(0.20, 0.38, 0.18), Color(0.58, 0.42, 0.12)])
	for i in 16:
		var a := (i + kit.rng.randf_range(-0.3, 0.3)) * TAU / 16
		var reach := kit.rng.randf_range(280, 420)
		var high := kit.rng.randf_range(55, 120)
		kit.boulder(stone, Transform3D(Basis(Vector3.UP, a), Vector3(sin(a) * reach, 0, cos(a) * reach)), Vector3(high * 1.6, high, high * 1.2), Color(0.42, 0.50, 0.52), false, 3)


func _build_storm(kit: ArenaKit) -> void:
	# Two clouds work through lists of their own.
	for cloud in 2:
		var spots: Array[Vector3] = []
		while spots.size() < 10:
			var at := Vector2.from_angle(kit.rng.randf() * TAU) * (kit.rng.randf_range(0.0, 34.0) if spots.size() % 2 else kit.rng.randf_range(30.0, 66.0))
			if _spawns().all(func(spot: Vector2) -> bool: return spot.distance_to(at) > 14.0) and _terrain.steepness(at.x, at.y) < 0.9:
				spots.append(_on_ground(at))
		var storm := Lightning.create(spots, 7.0 + cloud * 4.0, 8.0)
		var lamp := ArenaKit.glow(1.6)
		storm.lamp = lamp
		for spot in spots:
			var ring := ArenaKit.model(func(sub: ArenaKit) -> void:
				var glow := sub.shadowless(lamp)
				_ring(sub, glow, spot, Lightning.RADIUS - 0.35, Lightning.RADIUS)
				_ring(sub, glow, spot, 1.0, 1.3))
			storm.rings.append(ring)
			storm.add_child(ring)
		storm.bolt = _make_bolt(cloud + 1)
		storm.add_child(storm.bolt)
		add_hazard(storm)


## Ring that follows the ground.
func _ring(kit: ArenaKit, mat: Material, middle: Vector3, inner: float, outer: float) -> void:
	const STEPS := 40
	var point := func(i: int, r: float) -> Vector3:
		var a := i * TAU / STEPS
		return _on_ground(Vector2(middle.x + sin(a) * r, middle.z + cos(a) * r)) + Vector3.UP * 0.07
	for i in STEPS:
		kit.quad(mat, point.call(i, outer), point.call(i + 1, outer), point.call(i + 1, inner), point.call(i, inner), BLUE)


static func _make_bolt(bolt_seed: int) -> Node3D:
	var random := RandomNumberGenerator.new()
	random.seed = bolt_seed
	var node := ArenaKit.model(func(kit: ArenaKit) -> void:
		var glow := kit.shadowless(ArenaKit.glow(5.0))
		var at := Vector3.ZERO
		for i in 16:
			var next := Vector3(random.randf_range(-1, 1) * (1.0 + i * 0.35), (i + 1) * 5.5, random.randf_range(-1, 1) * (1.0 + i * 0.35))
			kit.bar(glow, at, next, 0.34, BLUE)
			if i % 4 == 2:
				var twig := at + Vector3(random.randf_range(-6, 6), random.randf_range(-3, 1), random.randf_range(-6, 6))
				kit.bar(glow, at, twig, 0.14, BLUE)
				kit.bar(glow, twig, twig + (twig - at) * Vector3(0.6, 1.5, 0.6) + Vector3.DOWN, 0.09, BLUE)
			at = next)
	var light := OmniLight3D.new()
	light.position.y = 7.0
	light.light_color = BLUE
	light.light_energy = 14.0
	light.omni_range = 34.0
	node.add_child(light)
	return node


func _build_sky() -> void:
	var sun := add_sun(Vector3.ZERO, Color(1.0, 0.93, 0.80), 1.7, 130.0)
	sun.basis = Basis.looking_at(-SUN)
	var env := base_environment(1.0)
	env.background_mode = Environment.BG_SKY
	env.sky = sky_from(preload("res://scripts/arena/shaders/sky_overcast.gdshader"), {clouds = ArenaKit.noise(&"clouds"), sun_dir = SUN})
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.60, 0.68, 0.80)
	env.ambient_light_energy = 0.9
	env.fog_light_color = Color(0.46, 0.52, 0.58)
	env.fog_density = 0.0022
	env.ssao_enabled = true
	env.ssao_radius = 1.8
	env.glow_intensity = 0.6
	add_environment(env)
	add_motes("Drizzle", 380, Vector3(70, 12, 70), Vector3(0, 12, 0), Vector3(1.5, -9.0, 0.8), Vector2(0.03, 0.06), Color(0.75, 0.85, 1.0, 0.5), 2.6)
