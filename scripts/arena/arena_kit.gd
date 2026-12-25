class_name ArenaKit
extends RefCounted
## Builds arena geometry. Faces are collected per material and become one mesh each, so a whole
## arena is a handful of draw calls. Collision goes to one static body of simple convex shapes.

const SURFACE := preload("res://scripts/arena/shaders/surface.gdshader")
const ROCK := preload("res://scripts/arena/shaders/rock.gdshader")
const BASALT := preload("res://scripts/arena/shaders/basalt.gdshader")
const ICE := preload("res://scripts/arena/shaders/ice.gdshader")
const GLOW := preload("res://scripts/arena/shaders/glow.gdshader")
const BEAM := preload("res://scripts/arena/shaders/beam.gdshader")
const CROWD := preload("res://scripts/arena/shaders/crowd.gdshader")


class Batch:
	extends RefCounted
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var indices := PackedInt32Array()

	func commit() -> ArrayMesh:
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = verts
		data[Mesh.ARRAY_NORMAL] = normals
		data[Mesh.ARRAY_TANGENT] = tangents
		data[Mesh.ARRAY_COLOR] = colors
		data[Mesh.ARRAY_TEX_UV] = uvs
		data[Mesh.ARRAY_TEX_UV2] = uv2s
		data[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		return mesh


static var _noise: Dictionary = {}

var root: Node3D
var body: StaticBody3D
## Fixed seed: every machine must build the same arena.
var rng := RandomNumberGenerator.new()
var _batches: Dictionary[Material, Batch] = {}
var _no_shadow: Dictionary[Material, bool] = {}
var _mirrored: Dictionary[Material, bool] = {}


func _init(parent: Node3D, rng_seed: int) -> void:
	root = parent
	rng.seed = rng_seed
	body = StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var physics := PhysicsMaterial.new()
	physics.friction = 0.7
	body.physics_material_override = physics
	root.add_child(body)


# --- Materials ---------------------------------------------------------------------------------

static func noise(kind: StringName) -> Texture2D:
	if _noise.has(kind):
		return _noise[kind]
	var gen := FastNoiseLite.new()
	gen.seed = 11
	gen.frequency = 0.012
	gen.fractal_octaves = 4
	if kind != &"clouds":
		gen.seed = 5
		gen.frequency = 0.045
		gen.fractal_octaves = 5
		gen.fractal_gain = 0.62
	var image := gen.get_seamless_image(256, 256)
	if kind == &"bumps":
		image.bump_map_to_normal_map(6.0)
	image.generate_mipmaps()
	_noise[kind] = ImageTexture.create_from_image(image)
	return _noise[kind]


static func surface(params: Dictionary = {}) -> ShaderMaterial:
	return _textured(SURFACE, params)


static func rock(params: Dictionary = {}) -> ShaderMaterial:
	var mat := _textured(ROCK, params)
	mat.set_shader_parameter(&"bumps", noise(&"bumps"))
	return mat


static func basalt(params: Dictionary = {}) -> ShaderMaterial:
	var mat := _textured(BASALT, params)
	mat.set_shader_parameter(&"bumps", noise(&"bumps"))
	return mat


static func ice(params: Dictionary = {}) -> ShaderMaterial:
	return _textured(ICE, params)


static func glow(energy := 2.0, pulse := 0.0) -> ShaderMaterial:
	return shader(GLOW, {energy = energy, pulse = pulse})


static func beam(color: Color, strength := 0.25, rim := 1.5, bars := 0.0) -> ShaderMaterial:
	return shader(BEAM, {color = color, strength = strength, rim = rim, bars = bars})


static func shader(code: Shader, params: Dictionary = {}) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = code
	for key: String in params:
		mat.set_shader_parameter(key, params[key])
	return mat


static func _textured(code: Shader, params: Dictionary) -> ShaderMaterial:
	var mat := shader(code, params)
	mat.set_shader_parameter(&"clouds", noise(&"clouds"))
	mat.set_shader_parameter(&"grain", noise(&"grain"))
	return mat


## Marks a material's mesh as not casting shadows. Returns it for chaining.
func shadowless(mat: Material) -> Material:
	_no_shadow[mat] = true
	return mat


## Draws a material's mesh a second time upside down below y = 0. Seen through a translucent
## floor this passes for a reflection. Returns it for chaining.
func mirrored(mat: Material) -> Material:
	_mirrored[mat] = true
	return mat


# --- Faces -------------------------------------------------------------------------------------

func batch(mat: Material) -> Batch:
	if not _batches.has(mat):
		_batches[mat] = Batch.new()
	return _batches[mat]


## Corners run counter-clockwise seen from outside: bottom left, bottom right, top right, top left.
func quad(mat: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color := Color.WHITE) -> void:
	var out := batch(mat)
	var u := (b - a) if (b - a).length_squared() > 0.000001 else (c - d)
	var side := (d - a) if (d - a).length_squared() > 0.000001 else (c - b)
	var axis_u := u.normalized()
	var normal := u.cross(side).normalized()
	var axis_v := normal.cross(axis_u)
	color.a = rng.randf()
	var points: Array[Vector3] = [a, b, c, d]
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	var flat: Array[Vector2] = []
	for p in points:
		var uv := Vector2((p - a).dot(axis_u), (p - a).dot(axis_v))
		flat.append(uv)
		low = low.min(uv)
		high = high.max(uv)
	var first := out.verts.size()
	for i in 4:
		out.verts.append(points[i])
		out.normals.append(normal)
		out.tangents.append_array([axis_u.x, axis_u.y, axis_u.z, 1.0])
		out.colors.append(color)
		out.uvs.append(flat[i] - low)
		out.uv2s.append(high - low)
	out.indices.append_array([first, first + 2, first + 1, first, first + 3, first + 2])


## Box centred on `xf`.
func box(mat: Material, xf: Transform3D, size: Vector3, color := Color.WHITE, solid := false, bottom := true) -> void:
	var h := size * 0.5
	var p := func(x: float, y: float, z: float) -> Vector3: return xf * Vector3(x * h.x, y * h.y, z * h.z)
	quad(mat, p.call(-1, 1, 1), p.call(1, 1, 1), p.call(1, 1, -1), p.call(-1, 1, -1), color)
	quad(mat, p.call(-1, -1, 1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(-1, 1, 1), color)
	quad(mat, p.call(1, -1, -1), p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(1, 1, -1), color)
	quad(mat, p.call(1, -1, 1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(1, 1, 1), color)
	quad(mat, p.call(-1, -1, -1), p.call(-1, -1, 1), p.call(-1, 1, 1), p.call(-1, 1, -1), color)
	if bottom:
		quad(mat, p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, -1, 1), p.call(-1, -1, 1), color)
	if solid:
		solid_box(xf, size)


## Flat rectangle facing local +Y, for floor paint. Lift it about 2 cm off what it lies on.
func patch(mat: Material, xf: Transform3D, size: Vector2, color := Color.WHITE) -> void:
	var h := size * 0.5
	quad(mat, xf * Vector3(-h.x, 0, h.y), xf * Vector3(h.x, 0, h.y), xf * Vector3(h.x, 0, -h.y), xf * Vector3(-h.x, 0, -h.y), color)


## Outline of a painted rectangle.
func frame(mat: Material, xf: Transform3D, size: Vector2, width: float, color := Color.WHITE) -> void:
	for s: float in [-1.0, 1.0]:
		patch(mat, xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, s * (size.y - width) * 0.5)), Vector2(size.x, width), color)
		patch(mat, xf * Transform3D(Basis.IDENTITY, Vector3(s * (size.x - width) * 0.5, 0, 0)), Vector2(width, size.y - width * 2.0), color)


## Axis-aligned box given by two corners.
func block(mat: Material, from: Vector3, to: Vector3, color := Color.WHITE, solid := false) -> void:
	box(mat, Transform3D(Basis.IDENTITY, (from + to) * 0.5), (to - from).abs(), color, solid)


## Ramp climbing toward local -Z from zero height, standing on `xf`'s origin (middle of the footprint).
func ramp(mat: Material, side_mat: Material, xf: Transform3D, size: Vector3, color := Color.WHITE, side_color := Color.WHITE) -> void:
	var w := size.x * 0.5
	var l := size.z * 0.5
	var fl := xf * Vector3(-w, 0, l)
	var fr := xf * Vector3(w, 0, l)
	var bl := xf * Vector3(-w, 0, -l)
	var br := xf * Vector3(w, 0, -l)
	var high_l := xf * Vector3(-w, size.y, -l)
	var high_r := xf * Vector3(w, size.y, -l)
	quad(mat, fl, fr, high_r, high_l, color)
	quad(side_mat, br, bl, high_l, high_r, side_color)
	quad(side_mat, fr, br, high_r, fr, side_color)
	quad(side_mat, bl, fl, high_l, bl, side_color)
	solid_points(PackedVector3Array([fl, fr, bl, br, high_l, high_r]))


## Upright prism over a convex outline (x, z), counter-clockwise seen from above.
func prism(mat: Material, side_mat: Material, outline: PackedVector2Array, y0: float, y1: float,
		color := Color.WHITE, side_color := Color.WHITE, solid := true, bottom := false) -> void:
	if outline.size() == 4:
		# Seams then follow the first edge instead of the world axes.
		var q := outline
		quad(mat, Vector3(q[0].x, y1, q[0].y), Vector3(q[1].x, y1, q[1].y), Vector3(q[2].x, y1, q[2].y), Vector3(q[3].x, y1, q[3].y), color)
	else:
		polygon(mat, outline, y1, color)
	if bottom:
		polygon(side_mat, outline, y0, side_color, true)
	var points := PackedVector3Array()
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		quad(side_mat, Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y), side_color)
		points.append(Vector3(a.x, y0, a.y))
		points.append(Vector3(a.x, y1, a.y))
	if solid:
		solid_points(points)


## Flat convex polygon with UVs in metres measured from its bounding box.
func polygon(mat: Material, outline: PackedVector2Array, y: float, color := Color.WHITE, face_down := false) -> void:
	var out := batch(mat)
	var low := outline[0]
	var high := outline[0]
	for p in outline:
		low = low.min(p)
		high = high.max(p)
	color.a = rng.randf()
	var first := out.verts.size()
	for p in outline:
		out.verts.append(Vector3(p.x, y, p.y))
		out.normals.append(Vector3.DOWN if face_down else Vector3.UP)
		out.tangents.append_array([1.0, 0.0, 0.0, -1.0 if face_down else 1.0])
		out.colors.append(color)
		out.uvs.append(Vector2(p.x - low.x, high.y - p.y))
		out.uv2s.append(high - low)
	for i in range(1, outline.size() - 1):
		if face_down:
			out.indices.append_array([first, first + i, first + i + 1])
		else:
			out.indices.append_array([first, first + i + 1, first + i])


## Cylinder or cone frustum along local Y, centred on `xf`.
func cylinder(mat: Material, xf: Transform3D, bottom_radius: float, top_radius: float, height: float,
		color := Color.WHITE, segments := 12, cap := true) -> void:
	var out := batch(mat)
	color.a = rng.randf()
	var first := out.verts.size()
	var slope := (bottom_radius - top_radius) / height
	var around := TAU * maxf(bottom_radius, top_radius)
	for i in segments + 1:
		var dir := Vector3(cos(TAU * i / segments), 0, -sin(TAU * i / segments))
		var normal := (xf.basis * (dir + Vector3.UP * slope)).normalized()
		var tangent := (xf.basis * Vector3(dir.z, 0, -dir.x)).normalized()
		for top in 2:
			out.verts.append(xf * (dir * (top_radius if top else bottom_radius) + Vector3.UP * height * (top - 0.5)))
			out.normals.append(normal)
			out.tangents.append_array([tangent.x, tangent.y, tangent.z, 1.0])
			out.colors.append(color)
			out.uvs.append(Vector2(around * i / segments, height * top))
			out.uv2s.append(Vector2(around, height))
		if i < segments:
			var k := first + i * 2
			out.indices.append_array([k, k + 1, k + 2, k + 2, k + 1, k + 3])
	if not cap:
		return
	for top in 2:
		var radius := top_radius if top else bottom_radius
		if radius < 0.001:
			continue
		var start := out.verts.size()
		var normal := (xf.basis.y if top else -xf.basis.y).normalized()
		var tangent := xf.basis.x.normalized()
		for i in segments:
			var dir := Vector2(cos(TAU * i / segments), -sin(TAU * i / segments)) * radius
			out.verts.append(xf * Vector3(dir.x, height * (top - 0.5), dir.y))
			out.normals.append(normal)
			out.tangents.append_array([tangent.x, tangent.y, tangent.z, 1.0])
			out.colors.append(color)
			out.uvs.append(dir + Vector2(radius, radius))
			out.uv2s.append(Vector2(radius, radius) * 2.0)
		for i in range(1, segments - 1):
			if top:
				out.indices.append_array([start, start + i + 1, start + i])
			else:
				out.indices.append_array([start, start + i, start + i + 1])


## Many copies of one small model in a single draw call. `build` gets a kit to draw the model with
## `mat`; anything it draws with other materials is dropped.
func scatter(mat: Material, places: Array[Transform3D], build: Callable, node_name: String, shadows := false) -> void:
	if places.is_empty():
		return
	var holder := Node3D.new()
	var sub := ArenaKit.new(holder, 7)
	build.call(sub)
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = sub.batch(mat).commit()
	multi.instance_count = places.size()
	for i in places.size():
		multi.set_instance_transform(i, places[i])
	holder.free()
	add_multimesh(multi, node_name, shadows).material_override = mat


## Flat ring sector lying on the ground, for markings and decks.
func arc(mat: Material, center: Vector3, r0: float, r1: float, from: float, to: float, color := Color.WHITE, segments := 24) -> void:
	for i in segments:
		var a := lerpf(from, to, float(i) / segments)
		var b := lerpf(from, to, float(i + 1) / segments)
		var da := Vector3(sin(a), 0, cos(a))
		var db := Vector3(sin(b), 0, cos(b))
		quad(mat, center + da * r1, center + db * r1, center + db * r0, center + da * r0, color)


## Square bar between two points.
func bar(mat: Material, a: Vector3, b: Vector3, thickness: float, color := Color.WHITE, solid := false) -> void:
	var dir := b - a
	var up := Vector3.UP if absf(dir.normalized().y) < 0.99 else Vector3.RIGHT
	box(mat, Transform3D(Basis.looking_at(dir, up), (a + b) * 0.5), Vector3(thickness, thickness, dir.length()), color, solid)


## Lattice girder between two points: four chords and zigzag bracing.
func truss(mat: Material, a: Vector3, b: Vector3, width: float, color := Color.WHITE, bays := 0) -> void:
	var dir := (b - a).normalized()
	var up := Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT
	var basis := Basis.looking_at(dir, up)
	var h := width * 0.5
	var bar_size := width * 0.13
	var corners: Array[Vector3] = [basis * Vector3(-h, -h, 0), basis * Vector3(h, -h, 0), basis * Vector3(h, h, 0), basis * Vector3(-h, h, 0)]
	for c in corners:
		bar(mat, a + c, b + c, bar_size, color)
	if bays == 0:
		bays = maxi(2, int(a.distance_to(b) / (width * 1.3)))
	for i in bays:
		var p := a.lerp(b, float(i) / bays)
		var q := a.lerp(b, float(i + 1) / bays)
		for s in 4:
			var from := corners[s] if i % 2 else corners[(s + 1) % 4]
			var to := corners[(s + 1) % 4] if i % 2 else corners[s]
			bar(mat, p + from, q + to, bar_size * 0.6, color)


## Angular lump of stone. `size` holds the three radii; a `crown` below 1 cuts the top flat.
func boulder(mat: Material, xf: Transform3D, size: Vector3, color := Color.WHITE, solid := true,
		detail := 2, crown := 1.0) -> void:
	var points := boulder_points(size, rng, detail, crown)
	var out := batch(mat)
	var world := PackedVector3Array()
	for p in points:
		world.append(xf * p)
	var center := xf.origin
	var faces := _sphere_index[detail]
	for i in range(0, faces.size(), 3):
		var a := world[faces[i]]
		var b := world[faces[i + 1]]
		var c := world[faces[i + 2]]
		var face := (b - a).cross(c - a).normalized()
		if face.dot(a - center) < 0.0:
			face = -face
			var swap := b
			b = c
			c = swap
		var first := out.verts.size()
		for v: Vector3 in [a, b, c]:
			out.verts.append(v)
			# Between faceted and smooth reads as weathered stone.
			out.normals.append((face * 2.6 + (v - center).normalized()).normalized())
			out.tangents.append_array([1.0, 0.0, 0.0, 1.0])
			out.colors.append(color)
			out.uvs.append(Vector2.ZERO)
			out.uv2s.append(Vector2.ONE)
		out.indices.append_array([first, first + 2, first + 1])
	if solid:
		solid_points(world)


static var _sphere: Dictionary[int, PackedVector3Array] = {}
static var _sphere_index: Dictionary[int, PackedInt32Array] = {}


static func boulder_points(size: Vector3, random: RandomNumberGenerator, detail := 2, crown := 1.0) -> PackedVector3Array:
	_make_sphere(detail)
	var out := PackedVector3Array()
	var cuts: Array[Plane] = [Plane(Vector3.UP, crown)]
	for i in 9:
		var n := Vector3(random.randfn(), random.randfn(), random.randfn()).normalized()
		cuts.append(Plane(n, random.randf_range(0.55, 0.85)))
	for p in _sphere[detail]:
		var q := p
		for cut in cuts:
			var over := cut.distance_to(q)
			if over > 0.0:
				q -= cut.normal * over
		out.append(q * size * 1.15)
	return out


## Icosahedron split `detail` times, shared by all boulders.
static func _make_sphere(detail: int) -> void:
	if _sphere.has(detail):
		return
	var t := (1.0 + sqrt(5.0)) * 0.5
	var verts: Array[Vector3] = []
	for v: Vector3 in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
			Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		verts.append(v.normalized())
	var faces: Array[int] = [0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]
	for step in detail:
		var next: Array[int] = []
		var middle: Dictionary[Vector2i, int] = {}
		for i in range(0, faces.size(), 3):
			var mid: Array[int] = []
			for e in 3:
				var a := faces[i + e]
				var b := faces[i + (e + 1) % 3]
				var key := Vector2i(mini(a, b), maxi(a, b))
				if not middle.has(key):
					middle[key] = verts.size()
					verts.append((verts[a] + verts[b]).normalized())
				mid.append(middle[key])
			next.append_array([faces[i], mid[0], mid[2], faces[i + 1], mid[1], mid[0], faces[i + 2], mid[2], mid[1], mid[0], mid[1], mid[2]])
		faces = next
	_sphere[detail] = PackedVector3Array(verts)
	_sphere_index[detail] = PackedInt32Array(faces)


# --- Collision ---------------------------------------------------------------------------------

func solid_box(xf: Transform3D, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_solid(shape, xf)


func solid_points(points: PackedVector3Array) -> void:
	var center := Vector3.ZERO
	for p in points:
		center += p / points.size()
	var local := PackedVector3Array()
	for p in points:
		local.append(p - center)
	var shape := ConvexPolygonShape3D.new()
	shape.points = local
	_solid(shape, Transform3D(Basis.IDENTITY, center))


func _solid(shape: Shape3D, xf: Transform3D) -> void:
	var node := CollisionShape3D.new()
	node.shape = shape
	node.transform = xf
	body.add_child(node)


# --- Scenery -----------------------------------------------------------------------------------

## Stand of spectators: rows climb along local +Z away from the arena, starting at `xf`.
func stand(mat: Material, xf: Transform3D, width: float, rows: int, people: Array[Transform3D], color := Color.WHITE,
		row_depth := 1.3, row_height := 0.75, fill := 0.85) -> void:
	for r in rows:
		var height := row_height * (r + 1)
		box(mat, xf * Transform3D(Basis.IDENTITY, Vector3(0, height * 0.5, row_depth * (r + 0.5))), Vector3(width, height, row_depth), color, false, false)
		var seats := int(width / 0.75)
		for s in seats:
			if rng.randf() > fill:
				continue
			var at := Vector3((s + 0.5) * width / seats - width * 0.5 + rng.randf_range(-0.12, 0.12), height, row_depth * (r + 0.5))
			var turn := Basis(Vector3.UP, rng.randf_range(-0.3, 0.3)).scaled(Vector3.ONE * rng.randf_range(0.9, 1.12))
			people.append(xf * Transform3D(turn, at))


## All spectators in one draw call.
func crowd(people: Array[Transform3D], palette: Array[Color], lift := 0.0) -> void:
	if people.is_empty():
		return
	var mesh := ArrayMesh.new()
	var body_mesh := CylinderMesh.new()
	body_mesh.top_radius = 0.27
	body_mesh.bottom_radius = 0.17
	body_mesh.height = 0.95
	body_mesh.radial_segments = 6
	body_mesh.rings = 0
	var head := SphereMesh.new()
	head.radius = 0.16
	head.height = 0.34
	head.radial_segments = 6
	head.rings = 3
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in [[body_mesh, 0.47, 0.0], [head, 1.12, 1.0]]:
		var arrays := (part[0] as PrimitiveMesh).get_mesh_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i: int in arrays[Mesh.ARRAY_INDEX]:
			tool.set_normal(normals[i])
			tool.set_uv(Vector2(0, part[2]))
			tool.add_vertex(verts[i] * Vector3(1, 1, 0.7) + Vector3.UP * (part[1] as float))
	tool.index()
	tool.commit(mesh)
	mesh.surface_set_material(0, shader(CROWD, {lift = lift}))
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = people.size()
	for i in people.size():
		multi.set_instance_transform(i, people[i])
		var shade := palette[rng.randi() % palette.size()] * rng.randf_range(0.7, 1.15)
		multi.set_instance_color(i, shade)
		multi.set_instance_custom_data(i, Color(rng.randf(), rng.randf() * rng.randf(), rng.randf(), 0))
	add_multimesh(multi, "Crowd")


func add_multimesh(multi: MultiMesh, node_name: String, shadows := false) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = multi
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)
	return node


## Visible light shaft below a lamp, pointing along `dir`.
func light_shaft(from: Vector3, dir: Vector3, length: float, radius: float, mat: Material, start := 0.12) -> void:
	shadowless(mat)
	var out := batch(mat)
	var up := Vector3.UP if absf(dir.normalized().y) < 0.99 else Vector3.RIGHT
	var basis := Basis.looking_at(dir, up)
	var first := out.verts.size()
	const SIDES := 20
	for i in SIDES + 1:
		var around := basis * Vector3(cos(TAU * i / SIDES), sin(TAU * i / SIDES), 0)
		for end in 2:
			out.verts.append(from + basis * Vector3(0, 0, -length * end) + around * (radius if end else radius * start))
			out.normals.append(around)
			out.tangents.append_array([1.0, 0.0, 0.0, 1.0])
			out.colors.append(Color.WHITE)
			out.uvs.append(Vector2(float(i) / SIDES, end))
			out.uv2s.append(Vector2.ONE)
		if i < SIDES:
			var k := first + i * 2
			out.indices.append_array([k, k + 1, k + 2, k + 2, k + 1, k + 3])


func omni(pos: Vector3, color: Color, energy: float, reach: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.light_specular = 0.6
	root.add_child(light)
	return light


func spot(pos: Vector3, target: Vector3, color: Color, energy: float, reach: float, angle: float) -> SpotLight3D:
	var light := SpotLight3D.new()
	var up := Vector3.UP if absf((target - pos).normalized().y) < 0.99 else Vector3.RIGHT
	light.transform = Transform3D(Basis.looking_at(target - pos, up), pos)
	light.light_color = color
	light.light_energy = energy
	light.spot_range = reach
	light.spot_angle = angle
	light.spot_attenuation = 0.6
	root.add_child(light)
	return light


## Creates the meshes. Call once when everything has been added.
func finish() -> void:
	for mat in _batches:
		var node := MeshInstance3D.new()
		node.mesh = _batches[mat].commit()
		node.material_override = mat
		if _no_shadow.has(mat):
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(node)
		if _mirrored.has(mat):
			var twin := MeshInstance3D.new()
			twin.mesh = node.mesh
			twin.material_override = mat
			twin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			twin.scale = Vector3(1, -1, 1)
			root.add_child(twin)
	_batches.clear()


## Separate mesh from this kit's helpers, for parts that move or blink.
static func model(build: Callable) -> Node3D:
	var node := Node3D.new()
	var kit := ArenaKit.new(node, 3)
	build.call(kit)
	kit.finish()
	node.remove_child(kit.body)
	kit.body.free()
	return node
