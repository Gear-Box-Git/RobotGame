class_name ArenaTerrain
extends RefCounted
## Ground made of one height field with a 1 m grid, both drawn and collided with, plus the
## shapes that arenas compose it from. It reaches `half` metres from the middle each way.

var half: int
var heights := PackedFloat32Array()


## `height` is called with x and z for every grid point.
func _init(half_size: int, height: Callable) -> void:
	half = half_size
	var row := half * 2 + 1
	heights.resize(row * row)
	for k in row:
		for i in row:
			heights[k * row + i] = height.call(float(i - half), float(k - half))


## Height of the drawn surface.
func height_at(x: float, z: float) -> float:
	var fx := clampf(x + half, 0.0, half * 2 - 0.001)
	var fz := clampf(z + half, 0.0, half * 2 - 0.001)
	var i := int(fx)
	var k := int(fz)
	var u := fx - i
	var v := fz - k
	var row := half * 2 + 1
	var h00 := heights[k * row + i]
	var h11 := heights[(k + 1) * row + i + 1]
	var h10 := heights[k * row + i + 1]
	var h01 := heights[(k + 1) * row + i]
	# Same diagonal as the physics engine uses, or wheels would sink into the drawn ground.
	if u + v < 1.0:
		return h00 + (h10 - h00) * u + (h01 - h00) * v
	return h11 + (h01 - h11) * (1.0 - u) + (h10 - h11) * (1.0 - v)


## Height differences across the neighbouring metre, a measure of how steep the place is.
func steepness(x: float, z: float) -> float:
	return absf(height_at(x + 0.7, z) - height_at(x - 0.7, z)) + absf(height_at(x, z + 0.7) - height_at(x, z - 0.7))


func build(kit: ArenaKit, mat: Material) -> void:
	var row := half * 2 + 1
	var shape := HeightMapShape3D.new()
	shape.map_width = row
	shape.map_depth = row
	shape.map_data = heights
	var node := CollisionShape3D.new()
	node.shape = shape
	kit.body.add_child(node)

	var out := kit.batch(mat)
	for k in row:
		for i in row:
			var h := heights[k * row + i]
			var dx := heights[k * row + mini(i + 1, row - 1)] - heights[k * row + maxi(i - 1, 0)]
			var dz := heights[mini(k + 1, row - 1) * row + i] - heights[maxi(k - 1, 0) * row + i]
			out.verts.append(Vector3(i - half, h, k - half))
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


## Invisible wall around the middle. `reach` gives its distance for a direction (Vector2).
static func fence(kit: ArenaKit, reach: Callable) -> void:
	const PANELS := 64
	var point := func(i: int) -> Vector3:
		var dir := Vector2.from_angle(i * TAU / PANELS)
		var distance: float = reach.call(dir)
		return Vector3(dir.x * distance, 0, dir.y * distance)
	for i in PANELS:
		var a: Vector3 = point.call(i)
		var b: Vector3 = point.call(i + 1)
		var outward := (b - a).cross(Vector3.UP).normalized()
		if outward.dot(a) < 0.0:
			outward = -outward
		kit.solid_box(Transform3D(Basis.looking_at(-outward), (a + b) * 0.5 + outward + Vector3.UP * 22.0),
			Vector3(a.distance_to(b) + 0.6, 44, 2))


## Distance to a rectangle with rounded corners, negative inside.
static func rounded(p: Vector2, center: Vector2, half_size: Vector2, radius: float) -> float:
	var q := (p - center).abs() - half_size + Vector2(radius, radius)
	return q.max(Vector2.ZERO).length() + minf(maxf(q.x, q.y), 0.0) - radius


## Slope from `high` at `top` down to zero at `foot`. Its sides fall off over `soft` metres.
static func slope(p: Vector2, top: Vector2, foot: Vector2, width: float, high: float, soft := 1.3) -> float:
	var dir := foot - top
	var t := (p - top).dot(dir) / dir.length_squared()
	var side := absf((p - top).cross(dir.normalized())) - width * 0.5
	if t < -0.12 or t > 1.0:
		return 0.0
	return high * (1.0 - maxf(t, 0.0)) * (1.0 - smoothstep(0.0, soft, side))
