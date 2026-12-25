extends RefCounted
## One rigid piece of a part. Shapes are appended to a single surface; the look of each
## triangle (colour, metal, roughness, glow, paint slot) travels in its vertices, so a
## piece costs one draw call whatever it is made of.
##
## Vertex layout read by part_surface.gdshader:
##   COLOR.rgb  sRGB colour        COLOR.a   1 on bevels, where paint chips and light catches
##   UV2.x      metallic in sixteenths (whole part) + roughness (fraction)
##   UV2.y      paint slot (0 none, 1 trim, 2 main) * 16 + emission strength
##   UV         planar projection in metres, for the grime texture

const Kit := preload("res://scripts/parts/models/part_mesh_kit.gd")
## Turns shapes that grow along +Y so that they grow along the part's forward (-Z).
const FORWARD := Vector3(-90, 0, 0)
## Same, along +X.
const RIGHT := Vector3(0, 0, -90)


class Look:
	extends RefCounted
	var color: Color
	var props: Vector2

	func _init(p_color: Color, metallic: float, roughness: float, emission := 0.0, slot := 0) -> void:
		color = p_color
		props = Vector2(roundf(metallic * 16.0) + minf(roughness, 0.99), slot * 16.0 + emission)


var piece_name: StringName
var parent: Kit
var transform: Transform3D
var behaviour: Script
## Applied after `_local`; lets a whole piece be modelled upright and then tilted.
var base := Transform3D.IDENTITY
var triangles := 0
var _local := Transform3D.IDENTITY
var _xf := Transform3D.IDENTITY
var _tool := SurfaceTool.new()


func _init(p_name: StringName, p_parent: Kit = null, p_transform := Transform3D.IDENTITY) -> void:
	piece_name = p_name
	parent = p_parent
	transform = p_transform
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)


## Places the following shapes. Angles in degrees.
func at(pos := Vector3.ZERO, degrees := Vector3.ZERO) -> Kit:
	_local = Transform3D(Basis.from_euler(degrees * (PI / 180.0)), pos)
	_xf = base * _local
	return self


func commit() -> ArrayMesh:
	if triangles == 0:
		return null
	_tool.index()
	_tool.optimize_indices_for_cache()
	return _tool.commit()


func tri(points: PackedVector3Array, normals: PackedVector3Array, look: Look, edge := 0.0) -> void:
	var cross := (points[1] - points[0]).cross(points[2] - points[0])
	if cross.length_squared() < 1e-14:
		return
	var out := normals[0] + normals[1] + normals[2]
	# Godot's front faces wind clockwise.
	var second := 1 if cross.dot(out) < 0.0 else 2
	var axis := cross.abs().max_axis_index()
	_tool.set_color(Color(look.color, edge))
	_tool.set_uv2(look.props)
	for i: int in [0, second, 3 - second]:
		var p := points[i]
		var uv := Vector2(p.z, p.y) if axis == 0 else (Vector2(p.x, p.z) if axis == 1 else Vector2(p.x, p.y))
		_tool.set_uv(uv + Vector2(_xf.origin.x + _xf.origin.y, _xf.origin.z))
		_tool.set_normal((_xf.basis * normals[i]).normalized())
		_tool.add_vertex(_xf * p)
	triangles += 1


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normals: PackedVector3Array, look: Look, edge := 0.0) -> void:
	tri([a, b, c], [normals[0], normals[1], normals[2]], look, edge)
	tri([a, c, d], [normals[0], normals[2], normals[3]], look, edge)


func flat_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, look: Look, edge := 0.0) -> void:
	quad(a, b, c, d, [n, n, n, n], look, edge)


## Box with bevelled edges. Bevels borrow the normals of the faces beside them, which
## reads as a rounded edge.
func box(center: Vector3, size: Vector3, look: Look, bevel := 0.012) -> void:
	var h := size * 0.5
	var c := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.9)
	var signs: Array[float] = [-1.0, 1.0]
	for a in 3:
		var b := (a + 1) % 3
		var d := (a + 2) % 3
		for sa in signs:
			var n := Vector3.ZERO
			n[a] = sa
			var p: Array[Vector3] = []
			for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var v := Vector3.ZERO
				v[a] = sa * h[a]
				v[b] = s.x * (h[b] - c)
				v[d] = s.y * (h[d] - c)
				p.append(center + v)
			flat_quad(p[0], p[1], p[2], p[3], n, look)
	_box_bevels(center, h, c, look)


func _box_bevels(center: Vector3, h: Vector3, c: float, look: Look) -> void:
	if c <= 0.0:
		return
	var signs: Array[float] = [-1.0, 1.0]
	for a in 3:
		var b := (a + 1) % 3
		var d := (a + 2) % 3
		for sa in signs:
			for sb in signs:
				var na := Vector3.ZERO
				na[a] = sa
				var nb := Vector3.ZERO
				nb[b] = sb
				var pa := Vector3.ZERO
				pa[a] = sa * h[a]
				pa[b] = sb * (h[b] - c)
				pa[d] = h[d] - c
				var pb := Vector3.ZERO
				pb[a] = sa * (h[a] - c)
				pb[b] = sb * h[b]
				pb[d] = h[d] - c
				var flip := Vector3.ONE
				flip[d] = -1.0
				quad(center + pa, center + pa * flip, center + pb * flip, center + pb, [na, na, nb, nb], look, 1.0)
	for sx in signs:
		for sy in signs:
			for sz in signs:
				var s := Vector3(sx, sy, sz)
				var q := s * (h - Vector3.ONE * c)
				tri([center + q + Vector3(sx * c, 0, 0), center + q + Vector3(0, sy * c, 0), center + q + Vector3(0, 0, sz * c)],
					[Vector3(sx, 0, 0), Vector3(0, sy, 0), Vector3(0, 0, sz)], look, 1.0)


## Bevelled box whose six faces are sunk by `depth` inside a border.
func framed_box(center: Vector3, size: Vector3, frame: Look, floor_look: Look, border: float, depth: float, bevel: float) -> void:
	var h := size * 0.5
	var signs: Array[float] = [-1.0, 1.0]
	for a in 3:
		var b := (a + 1) % 3
		var d := (a + 2) % 3
		for sa in signs:
			var n := Vector3.ZERO
			n[a] = sa
			var rings: Array[PackedVector3Array] = []
			# Outer rim, hole rim, hole floor (sloped walls).
			for ring: Vector2 in [Vector2(bevel, 0), Vector2(border, 0), Vector2(border + depth * 0.6, depth)]:
				var points := PackedVector3Array()
				for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
					var v := Vector3.ZERO
					v[a] = sa * (h[a] - ring.y)
					v[b] = s.x * (h[b] - ring.x)
					v[d] = s.y * (h[d] - ring.x)
					points.append(center + v)
				rings.append(points)
			for i in 4:
				var j := (i + 1) % 4
				flat_quad(rings[0][i], rings[0][j], rings[1][j], rings[1][i], n, frame)
				var inward := center - (rings[1][i] + rings[1][j]) * 0.5
				inward[a] = 0.0
				flat_quad(rings[1][i], rings[1][j], rings[2][j], rings[2][i],
					(inward.normalized() + n * 0.6).normalized(), frame, 0.6)
			flat_quad(rings[2][0], rings[2][1], rings[2][2], rings[2][3], n, floor_look)
	_box_bevels(center, h, bevel, frame)


## Outline in (x, z), extruded along Y with bevelled rims. The outline may be concave.
## With `hole`, the caps stop at that radius and what lies inside stays open to view.
func prism(outline: PackedVector2Array, y0: float, y1: float, look: Look, bevel := 0.01, smooth := false,
		hole := 0.0) -> void:
	var pts := outline.duplicate()
	if Geometry2D.is_polygon_clockwise(pts):
		pts.reverse()
	var n := pts.size()
	var side := PackedVector2Array()
	for i in n:
		var e := (pts[(i + 1) % n] - pts[i]).normalized()
		side.append(Vector2(e.y, -e.x))
	# is_polygon_clockwise assumes Y down, so make sure the normals leave the shape.
	if Geometry2D.is_point_in_polygon((pts[0] + pts[1]) * 0.5 + side[0] * 0.0005, pts):
		for i in n:
			side[i] = -side[i]
	var inner := PackedVector2Array()
	var corner := PackedVector2Array()
	for i in n:
		var before := side[(i + n - 1) % n]
		var sum := before + side[i]
		var miter := sum / maxf(sum.length_squared() * 0.5, 0.3)
		corner.append(sum.normalized())
		inner.append(pts[i] - miter * bevel)
	var c := minf(bevel, absf(y1 - y0) * 0.45)
	var index := PackedInt32Array() if hole > 0.0 else Geometry2D.triangulate_polygon(inner)
	for s: float in [-1.0, 1.0]:
		var y := y0 if s < 0.0 else y1
		var up := Vector3(0, s, 0)
		for t in range(0, index.size(), 3):
			tri([_up(inner[index[t]], y), _up(inner[index[t + 1]], y), _up(inner[index[t + 2]], y)], [up, up, up], look)
		if hole > 0.0:
			for i in n:
				var j := (i + 1) % n
				flat_quad(_up(inner[i], y), _up(inner[j], y), _up(inner[j].normalized() * hole, y),
					_up(inner[i].normalized() * hole, y), up, look)
		if bevel > 0.0:
			for i in n:
				var j := (i + 1) % n
				var ni := _up(corner[i] if smooth else side[i], 0)
				var nj := _up(corner[j] if smooth else side[i], 0)
				quad(_up(inner[i], y), _up(inner[j], y), _up(pts[j], y - s * c), _up(pts[i], y - s * c),
					[up, up, nj, ni], look, 1.0)
	for i in n:
		var j := (i + 1) % n
		var ni := _up(corner[i] if smooth else side[i], 0)
		var nj := _up(corner[j] if smooth else side[i], 0)
		quad(_up(pts[i], y0 + c), _up(pts[j], y0 + c), _up(pts[j], y1 - c), _up(pts[i], y1 - c), [ni, nj, nj, ni], look)


func _up(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


## Turns a profile of (radius, y) points around Y. Walk it from the bottom outwards and
## up: the surface faces the right-hand side of the walk, so it can fold back into a bore.
func lathe(profile: PackedVector2Array, segments: int, look: Look, smooth := false) -> void:
	var count := profile.size() - 1
	var normals := PackedVector2Array()
	for i in count:
		var d := (profile[i + 1] - profile[i]).normalized()
		normals.append(Vector2(d.y, -d.x))
	for i in count:
		var p := profile[i]
		var q := profile[i + 1]
		var np := normals[i]
		var nq := normals[i]
		var limit := 0.3 if smooth else 0.8
		if i > 0 and normals[i - 1].dot(np) > limit:
			np = (normals[i - 1] + np).normalized()
		if i < count - 1 and normals[i + 1].dot(nq) > limit:
			nq = (normals[i + 1] + nq).normalized()
		var step := (q - p).abs()
		var edge := 1.0 if not smooth and step.x > 0.001 and step.y > 0.001 and step.length() < 0.024 else 0.0
		for s in segments:
			var a := Vector2.from_angle(TAU * s / segments)
			var b := Vector2.from_angle(TAU * (s + 1) / segments)
			quad(Vector3(a.x * p.x, p.y, a.y * p.x), Vector3(b.x * p.x, p.y, b.y * p.x),
				Vector3(b.x * q.x, q.y, b.y * q.x), Vector3(a.x * q.x, q.y, a.y * q.x),
				[Vector3(a.x * np.x, np.y, a.y * np.x), Vector3(b.x * np.x, np.y, b.y * np.x),
				Vector3(b.x * nq.x, nq.y, b.y * nq.x), Vector3(a.x * nq.x, nq.y, a.y * nq.x)], look, edge)


func cylinder(radius: float, y0: float, y1: float, look: Look, segments := 14, bevel := 0.01) -> void:
	var c := minf(bevel, minf(radius, y1 - y0) * 0.45)
	lathe([Vector2(0, y0), Vector2(radius - c, y0), Vector2(radius, y0 + c), Vector2(radius, y1 - c),
		Vector2(radius - c, y1), Vector2(0, y1)], segments, look)


## Barrel with a visible bore at the +Y end.
func pipe(radius: float, bore: float, y0: float, y1: float, look: Look, dark: Look, segments := 12, depth := 0.06) -> void:
	var c := minf(0.008, (radius - bore) * 0.4)
	lathe([Vector2(radius, y0), Vector2(radius, y1 - c), Vector2(radius - c, y1), Vector2(bore, y1)], segments, look)
	lathe([Vector2(bore, y1), Vector2(bore * 0.95, y1 - depth), Vector2(0, y1 - depth)], segments, dark)


func torus(ring: float, thickness: float, look: Look, segments := 20, sides := 6) -> void:
	var profile := PackedVector2Array()
	for i in sides + 1:
		profile.append(Vector2(ring, 0) + Vector2.from_angle(TAU * i / sides) * thickness)
	lathe(profile, segments, look, true)


func sphere(radius: float, look: Look, segments := 14, rings := 8) -> void:
	var profile := PackedVector2Array()
	for i in rings + 1:
		profile.append(Vector2.from_angle(-PI / 2.0 + PI * i / rings) * radius)
	profile[0].x = 0.0
	profile[rings].x = 0.0
	lathe(profile, segments, look, true)


## Hose through the given points, rounded into a curve.
func hose(points: PackedVector3Array, radius: float, look: Look, steps := 8, sides := 6) -> void:
	var curve := Curve3D.new()
	for i in points.size():
		var tangent := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]) / 6.0
		curve.add_point(points[i], -tangent, tangent)
	var last_ring := PackedVector3Array()
	var last_normals := PackedVector3Array()
	var length := curve.get_baked_length()
	for i in steps + 1:
		var frame := curve.sample_baked_with_rotation(length * i / steps, true, false)
		var ring := PackedVector3Array()
		var normals := PackedVector3Array()
		for s in sides:
			var angle := TAU * s / sides
			var n := frame.basis.x * cos(angle) + frame.basis.y * sin(angle)
			normals.append(n)
			ring.append(frame.origin + n * radius)
		if i > 0:
			for s in sides:
				var t := (s + 1) % sides
				quad(last_ring[s], last_ring[t], ring[t], ring[s],
					[last_normals[s], last_normals[t], normals[t], normals[s]], look)
		last_ring = ring
		last_normals = normals


func bolt(pos: Vector3, normal: Vector3, look: Look, radius := 0.02, height := 0.012) -> void:
	var side := normal.cross(Vector3.RIGHT if absf(normal.x) < 0.9 else Vector3.UP).normalized()
	var other := normal.cross(side)
	var rim := PackedVector3Array()
	for i in 6:
		rim.append(side * cos(TAU * i / 6) + other * sin(TAU * i / 6))
	var top := normal * height
	for i in 6:
		var j := (i + 1) % 6
		var n := (rim[i] + rim[j]).normalized()
		flat_quad(pos + rim[i] * radius, pos + rim[j] * radius, pos + top + rim[j] * radius * 0.8,
			pos + top + rim[i] * radius * 0.8, (n + normal * 0.4).normalized(), look, 1.0)
	for i in range(1, 5):
		tri([pos + top + rim[0] * radius * 0.8, pos + top + rim[i] * radius * 0.8, pos + top + rim[i + 1] * radius * 0.8],
			[normal, normal, normal], look)


## Four bolts at (+-u, +-v) around `center`.
func bolts(center: Vector3, u: Vector3, v: Vector3, normal: Vector3, look: Look, radius := 0.02, height := 0.012) -> void:
	for a: float in [-1.0, 1.0]:
		for b: float in [-1.0, 1.0]:
			bolt(center + u * a + v * b, normal, look, radius, height)


static func regular(sides: int, radius: float, turn := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in sides:
		out.append(Vector2.from_angle(TAU * i / sides + turn) * radius)
	return out


## Cog or saw outline. `tooth` lists (share of the pitch 0..1, radius) points of one tooth.
static func cog(teeth: int, tooth: PackedVector2Array, turn := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in teeth:
		for p in tooth:
			out.append(Vector2.from_angle(TAU * (i + p.x) / teeth + turn) * p.y)
	return out
