extends RefCounted
## The shape of every part, one function each, as a list of rigid pieces (Kit).
## Origin and axes match PartDef; H is half a cell, so y = -H is the mounting surface.

const Kit := preload("res://scripts/parts/models/part_mesh_kit.gd")
const Look := Kit.Look
const TrackBelt := preload("res://scripts/parts/models/part_track_belt.gd")

const H := RobotBlueprint.CELL * 0.5
const TRACK_RADIUS := 0.3
const TRACK_END := 0.95
const TRACK_LINKS := 26
const TRACK_PITCH := (4.0 * TRACK_END + TAU * TRACK_RADIUS) / TRACK_LINKS
const BELT_FRAMES := 6

static var paint := Look.new(Color.WHITE, 0.15, 0.42, 0.0, 2)
static var trim := Look.new(Color.WHITE, 0.15, 0.42, 0.0, 1)
static var dark := Look.new(Color(0.36, 0.37, 0.41), 0.4, 0.55)
static var black := Look.new(Color(0.20, 0.20, 0.23), 0.2, 0.7)
static var gun := Look.new(Color(0.52, 0.53, 0.57), 0.45, 0.45)
static var steel := Look.new(Color(0.66, 0.68, 0.71), 0.55, 0.32)
static var rubber := Look.new(Color(0.23, 0.23, 0.24), 0.0, 0.92)
static var copper := Look.new(Color(0.80, 0.46, 0.26), 0.55, 0.38)
static var brass := Look.new(Color(0.85, 0.66, 0.28), 0.55, 0.35)
static var burnt := Look.new(Color(0.42, 0.34, 0.33), 0.5, 0.6)
static var white := Look.new(Color(0.86, 0.87, 0.86), 0.0, 0.45)
static var red := Look.new(Color(0.75, 0.10, 0.08), 0.05, 0.4)
static var cyan_glow := Look.new(Color(0.25, 0.85, 1.0), 0.0, 0.4, 2.4)
static var red_glow := Look.new(Color(1.0, 0.13, 0.10), 0.0, 0.4, 2.6)
static var orange_glow := Look.new(Color(1.0, 0.48, 0.10), 0.0, 0.4, 2.6)
static var green_glow := Look.new(Color(0.25, 1.0, 0.40), 0.0, 0.4, 1.8)
static var amber_glow := Look.new(Color(1.0, 0.80, 0.18), 0.0, 0.4, 2.0)
static var violet_glow := Look.new(Color(0.40, 0.38, 1.0), 0.0, 0.3, 1.8)

static var _belt: Array[ArrayMesh] = []


## Pieces of a part, parents before children. Empty when nobody has modelled it.
static func pieces(id: StringName) -> Array[Kit]:
	match id:
		&"core": return _core()
		&"block": return _block()
		&"armor_block": return _armor_block()
		&"beam": return _beam()
		&"wedge": return _wedge()
		&"wheel_small": return _wheel_small()
		&"wheel_large": return _wheel_large()
		&"track": return _track()
		&"hover_pad": return _hover_pad()
		&"thruster": return _thruster()
		&"machine_gun": return _machine_gun()
		&"shotgun": return _shotgun()
		&"laser": return _laser()
		&"cannon": return _cannon()
		&"rocket_pod": return _rocket_pod()
		&"flamethrower": return _flamethrower()
		&"saw": return _saw()
		&"drum": return _drum()
		&"hammer": return _hammer()
		&"flipper": return _flipper()
		&"spike": return _spike()
		&"battery": return _battery()
		&"shield": return _shield()
		&"repair": return _repair()
		&"gyro": return _gyro()
		&"slab": return _slab()
		&"plow": return _plow()
		&"lift_fan": return _lift_fan()
		&"railgun": return _railgun()
		&"plasma": return _plasma()
		&"mortar": return _mortar()
		&"mine_layer": return _mine_layer()
		&"tesla": return _tesla()
		&"blade": return _blade()
		&"reactor": return _reactor()
	return []


static func _v2(values: PackedFloat32Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, values.size(), 2):
		out.append(Vector2(values[i], values[i + 1]))
	return out


## Runs `draw` once per face of a cube, with +Y turned to that face.
static func _each_face(k: Kit, draw: Callable, skip_bottom := false) -> void:
	for turn: Vector3 in [Vector3.ZERO, Vector3(90, 0, 0), Vector3(-90, 0, 0), Vector3(0, 0, 90), Vector3(0, 0, -90), Vector3(180, 0, 0)]:
		if skip_bottom and turn.x == 180.0:
			continue
		k.at(Vector3.ZERO, turn)
		draw.call()
	k.at()


# --- Core and structure -------------------------------------------------------------------

static func _core() -> Array[Kit]:
	var k := Kit.new(&"Body")
	k.framed_box(Vector3.ZERO, Vector3.ONE * 0.496, paint, dark, 0.075, 0.03, 0.035)
	_each_face(k, func() -> void:
		k.lathe(_v2([0.165, 0.2, 0.165, 0.232, 0.15, 0.246, 0.118, 0.246, 0.1, 0.225]), 8, steel)
		k.lathe(_v2([0.1, 0.216, 0.085, 0.234, 0.045, 0.246, 0, 0.249]), 12, cyan_glow, true)
		for s: float in [-1.0, 1.0]:
			k.box(Vector3(0, 0.236, s * 0.108), Vector3(0.05, 0.026, 0.09), dark, 0.006)
			k.box(Vector3(s * 0.108, 0.236, 0), Vector3(0.09, 0.026, 0.05), dark, 0.006))
	return [k]


static func _block() -> Array[Kit]:
	var k := Kit.new(&"Body")
	k.framed_box(Vector3.ZERO, Vector3.ONE * 0.496, paint, dark, 0.07, 0.045, 0.022)
	_each_face(k, func() -> void:
		var a := Vector3(-0.17, 0.222, -0.17)
		var b := Vector3(0.17, 0.222, 0.17)
		var w := Vector3(0.022, 0, -0.022)
		k.flat_quad(a - w, a + w, b + w, b - w, Vector3.UP, gun, 0.4)
		k.flat_quad(a - w, b - w, b - w + Vector3.DOWN * 0.03, a - w + Vector3.DOWN * 0.03, -w.normalized(), gun)
		k.flat_quad(a + w, b + w, b + w + Vector3.DOWN * 0.03, a + w + Vector3.DOWN * 0.03, w.normalized(), gun)
		k.bolt(Vector3(0, 0.222, 0), Vector3.UP, steel, 0.035, 0.012))
	return [k]


static func _armor_block() -> Array[Kit]:
	var k := Kit.new(&"Body")
	k.box(Vector3.ZERO, Vector3.ONE * 0.452, black, 0.03)
	var plate := _v2([-0.225, -0.13, -0.13, -0.225, 0.13, -0.225, 0.225, -0.13, 0.225, 0.13, 0.13, 0.225, -0.13, 0.225, -0.225, 0.13])
	_each_face(k, func() -> void:
		k.prism(plate, 0.2, 0.247, paint, 0.022)
		k.bolts(Vector3(0, 0.243, 0), Vector3(0.145, 0, 0), Vector3(0, 0, 0.145), Vector3.UP, steel, 0.028, 0.007)
		k.flat_quad(Vector3(-0.09, 0.2485, 0.015), Vector3(0.09, 0.2485, 0.015), Vector3(0.09, 0.2485, -0.015),
			Vector3(-0.09, 0.2485, -0.015), Vector3.UP, black))
	return [k]


static func _beam() -> Array[Kit]:
	var k := Kit.new(&"Body")
	k.framed_box(Vector3.ZERO, Vector3(0.496, 0.496, 1.496), paint, black, 0.06, 0.07, 0.022)
	# Zigzag lacing down the four long sides.
	for turn in 4:
		k.at(Vector3.ZERO, Vector3(0, 0, 90 * turn))
		for i in 6:
			var z0 := -0.66 + 0.22 * i
			var s := 1.0 if i % 2 == 0 else -1.0
			var a := Vector3(-0.17 * s, 0.215, z0)
			var b := Vector3(0.17 * s, 0.215, z0 + 0.22)
			var w := (b - a).cross(Vector3.UP).normalized() * 0.02
			k.flat_quad(a - w, a + w, b + w, b - w, Vector3.UP, gun, 0.4)
			for side: float in [-1.0, 1.0]:
				var e := w * side
				k.flat_quad(a + e, b + e, b + e + Vector3.DOWN * 0.03, a + e + Vector3.DOWN * 0.03, e.normalized(), gun)
			k.bolt(b + Vector3(-0.02 * s, 0, 0), Vector3.UP, steel, 0.026, 0.01)
	k.at()
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(0, 0, s * 0.705), Vector3(0.3, 0.3, 0.07), trim, 0.03)
		k.bolts(Vector3(0, 0, s * 0.738), Vector3(0.095, 0, 0), Vector3(0, 0.095, 0), Vector3(0, 0, s), steel, 0.026, 0.01)
	return [k]


static func _wedge() -> Array[Kit]:
	var k := Kit.new(&"Body")
	# Outline in (z, y): full height at the back, a sharp lip at the front.
	k.at(Vector3.ZERO, Vector3(0, 0, 0))
	k.base = Transform3D(Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)), Vector3.ZERO)
	k.at()
	k.prism(_v2([0.248, -0.248, 0.248, 0.213, -0.213, -0.248]), -0.215, 0.215, dark, 0.01)
	for s: float in [-1.0, 1.0]:
		k.prism(_v2([0.248, -0.248, 0.248, 0.248, 0.215, 0.248, -0.248, -0.215, -0.248, -0.248]),
			minf(s * 0.248, s * 0.2), maxf(s * 0.248, s * 0.2), paint, 0.014)
		k.prism(_v2([0.19, -0.19, 0.19, 0.07, -0.07, -0.19]), minf(s * 0.2, s * 0.2495), maxf(s * 0.2, s * 0.2495), black, 0.004)
		k.bolt(Vector3(0.215, s * 0.247, 0.17), Vector3(0, s, 0), steel, 0.02, 0.003)
		k.bolt(Vector3(-0.17, s * 0.247, -0.218), Vector3(0, s, 0), steel, 0.02, 0.003)
	k.base = Transform3D(Basis.from_euler(Vector3(-PI / 4, 0, 0)), Vector3.ZERO)
	k.at()
	# Now +Y looks out of the slope and -Z runs down it.
	k.box(Vector3(0, -0.008, -0.265), Vector3(0.4, 0.034, 0.1), steel, 0.01)
	k.box(Vector3(0, -0.008, 0.055), Vector3(0.39, 0.036, 0.51), paint, 0.012)
	for i in 3:
		var z := -0.1 + 0.13 * i
		for s: float in [-1.0, 1.0]:
			k.flat_quad(Vector3(0, 0.0105, z), Vector3(0, 0.0105, z + 0.06), Vector3(s * 0.15, 0.0105, z + 0.15),
				Vector3(s * 0.15, 0.0105, z + 0.09), Vector3.UP, trim)
	for s: float in [-1.0, 1.0]:
		k.bolt(Vector3(s * 0.165, 0.009, 0.27), Vector3.UP, steel)
		k.bolt(Vector3(s * 0.165, 0.009, -0.16), Vector3.UP, steel)
	return [k]


# --- Mobility -------------------------------------------------------------------------------

## Two staggered rows of lugs whose tips lie exactly on `radius`.
static func _tyre(k: Kit, radius: float, rim: float, y0: float, y1: float, lugs: int, depth: float) -> void:
	var mid := (y0 + y1) * 0.5
	var low := radius - depth
	var bulge := minf(0.05, (y1 - y0) * 0.2)
	k.lathe(_v2([rim, y0 + 0.01, rim + 0.02, y0, low - bulge * 0.7, y0, low, y0 + bulge, low, y1 - bulge,
		low - bulge * 0.7, y1, rim + 0.02, y1, rim, y1 - 0.01]), lugs * 2, rubber)
	var tooth := _v2([0.0, low - 0.01, 0.10, radius, 0.52, radius, 0.62, low - 0.01])
	k.prism(Kit.cog(lugs, tooth), y0 + 0.012, mid + 0.012, rubber, 0.014, false, rim + 0.02)
	k.prism(Kit.cog(lugs, tooth, PI / lugs), mid - 0.012, y1 - 0.012, rubber, 0.014, false, rim + 0.02)


static func _wheel_small() -> Array[Kit]:
	var body := Kit.new(&"Body")
	body.box(Vector3(0, -0.232, 0), Vector3(0.36, 0.036, 0.36), dark)
	body.bolts(Vector3(0, -0.214, 0), Vector3(0.14, 0, 0), Vector3(0, 0, 0.14), Vector3.UP, steel)
	body.cylinder(0.1, -0.22, -0.1, gun, 12)
	var k := Kit.new(&"Spin")
	_tyre(k, 0.34, 0.2, -0.14, 0.2, 12, 0.035)
	k.lathe(_v2([0.05, -0.12, 0.2, -0.12]), 16, dark)
	k.lathe(_v2([0.212, 0.186, 0.212, 0.206, 0.2, 0.216, 0.178, 0.216, 0.16, 0.13, 0, 0.13]), 20, paint)
	for i in 5:
		k.at(Vector3.ZERO, Vector3(0, 72 * i, 0))
		k.box(Vector3(0.11, 0.155, 0), Vector3(0.13, 0.05, 0.05), paint, 0.012)
		k.at(Vector3.ZERO, Vector3(0, 72 * i + 36, 0))
		k.box(Vector3(0.115, 0.122, 0), Vector3(0.05, 0.025, 0.06), black, 0.0)
	k.at()
	k.cylinder(0.065, 0.12, 0.225, steel, 8)
	k.cylinder(0.035, 0.22, 0.24, trim, 8, 0.006)
	return [body, k]


static func _wheel_large() -> Array[Kit]:
	var body := Kit.new(&"Body")
	body.box(Vector3(0, -0.23, 0), Vector3(0.46, 0.04, 0.46), dark)
	body.bolts(Vector3(0, -0.21, 0), Vector3(0.185, 0, 0), Vector3(0, 0, 0.185), Vector3.UP, steel, 0.026)
	body.cylinder(0.17, -0.22, -0.12, gun, 14)
	var k := Kit.new(&"Spin")
	_tyre(k, 0.75, 0.45, -0.21, 0.2, 14, 0.075)
	k.lathe(_v2([0.05, -0.17, 0.45, -0.19]), 20, dark)
	# Bead-lock ring, deep dish, planetary hub.
	k.lathe(_v2([0.475, 0.18, 0.475, 0.212, 0.46, 0.226, 0.4, 0.226, 0.385, 0.21, 0.36, 0.02, 0, 0.02]), 28, paint)
	for i in 12:
		var d := Vector2.from_angle(TAU * i / 12)
		k.bolt(Vector3(d.x * 0.43, 0.225, d.y * 0.43), Vector3.UP, steel, 0.021, 0.014)
	for i in 6:
		k.at(Vector3.ZERO, Vector3(0, 60 * i, 0))
		k.prism(_v2([0.1, -0.075, 0.37, -0.045, 0.37, 0.045, 0.1, 0.075]), 0.02, 0.13, paint, 0.02)
		k.box(Vector3(0.25, 0.132, 0), Vector3(0.16, 0.012, 0.035), trim, 0.004)
		k.at(Vector3.ZERO, Vector3(0, 60 * i + 30, 0))
		k.cylinder(0.055, 0.015, 0.03, black, 8, 0.0)
		k.at(Vector3.ZERO, Vector3(0, 60 * i + 30, 0))
	k.at()
	k.lathe(_v2([0.17, 0.02, 0.17, 0.15, 0.15, 0.17, 0.11, 0.17, 0.11, 0.215, 0.095, 0.23, 0, 0.23]), 12, gun)
	for i in 6:
		var d := Vector2.from_angle(TAU * i / 6 + 0.26)
		k.bolt(Vector3(d.x * 0.14, 0.168, d.y * 0.14), Vector3.UP, steel, 0.018, 0.014)
	k.cylinder(0.06, 0.225, 0.246, trim, 6, 0.008)
	return [body, k]


static func _track() -> Array[Kit]:
	var body := Kit.new(&"Body")
	body.box(Vector3(0, -0.235, 0), Vector3(0.36, 0.03, 0.9), dark)
	body.box(Vector3(0, -0.18, 0), Vector3(0.3, 0.09, 1.7), gun, 0.03)
	for z: float in [-0.475, 0.0, 0.475]:
		body.at(Vector3(0, 0, z))
		_road_wheel(body)
	body.at(Vector3(0, 0, TRACK_END))
	_road_wheel(body)
	body.at()
	# Outer rail tying the axles together.
	body.prism(_v2([-0.045, -0.72, 0.045, -0.72, 0.085, -0.62, 0.085, 0.86, 0.045, 1.02, -0.045, 1.02, -0.085, 0.86, -0.085, -0.62]),
		0.2, 0.236, paint, 0.012)
	body.box(Vector3(0, 0.237, 0.2375), Vector3(0.05, 0.012, 0.32), trim, 0.004)
	body.box(Vector3(0, 0.237, -0.2375), Vector3(0.05, 0.012, 0.32), trim, 0.004)
	for z: float in [-0.475, 0.0, 0.475, 0.95]:
		body.bolt(Vector3(0, 0.234, z), Vector3.UP, steel, 0.04, 0.014)
	var belt := Kit.new(&"Belt")
	belt.behaviour = TrackBelt
	_belt_links(belt, 0.0)
	var k := Kit.new(&"Spin", null, Transform3D(Basis.IDENTITY, Vector3(0, 0, -TRACK_END)))
	var tooth := _v2([0.0, 0.2, 0.2, 0.243, 0.45, 0.243, 0.65, 0.2])
	k.prism(Kit.cog(11, tooth), 0.1, 0.16, steel, 0.008)
	k.prism(Kit.cog(11, tooth), -0.08, -0.02, steel, 0.008)
	k.cylinder(0.17, -0.1, 0.19, paint, 14, 0.02)
	for i in 5:
		var d := Vector2.from_angle(TAU * i / 5)
		k.at(Vector3(d.x * 0.11, 0, d.y * 0.11))
		k.cylinder(0.034, 0.18, 0.194, black, 8, 0.0)
	k.at()
	k.cylinder(0.06, 0.18, 0.235, steel, 8)
	return [body, belt, k]


static func _road_wheel(k: Kit) -> void:
	k.lathe(_v2([0.1, -0.12, 0.225, -0.12, 0.235, -0.11, 0.235, 0.15, 0.225, 0.16, 0.185, 0.16]), 18, rubber)
	k.lathe(_v2([0.187, 0.155, 0.187, 0.17, 0.175, 0.18, 0.155, 0.18, 0.13, 0.12, 0.09, 0.12, 0.07, 0.2, 0, 0.2]), 18, paint)


## Belt at `shift` metres along its path. Travel follows a positive turn of Spin around Y.
static func _belt_links(k: Kit, shift: float) -> void:
	var arc := PI * TRACK_RADIUS
	var straight := 2.0 * TRACK_END
	var bend := 0.0
	var pos := Vector3.ZERO
	for i in TRACK_LINKS:
		var s := fposmod(i * TRACK_PITCH + shift, 2.0 * (arc + straight))
		var far := s >= arc + straight
		var t := s - (arc + straight if far else 0.0)
		# `bend` turns +Z (outward at the rear end) towards the link's outward direction.
		if t < arc:
			bend = t / TRACK_RADIUS - PI / 2.0
			pos = Vector3(0, 0, TRACK_END)
		else:
			bend = PI / 2.0
			pos = Vector3(0, 0, TRACK_END - (t - arc))
		if far:
			bend += PI
			pos.z = -pos.z
		k.at(pos, Vector3(0, rad_to_deg(bend), 0))
		k.box(Vector3(0, 0.03, 0.262), Vector3(TRACK_PITCH * 0.93, 0.35, 0.034), dark, 0.01)
		k.box(Vector3(0, 0.03, 0.285), Vector3(0.05, 0.33, 0.026), rubber, 0.008)
		k.box(Vector3(0, 0.03, 0.235), Vector3(0.05, 0.04, 0.03), gun, 0.0)
	k.at()


## Belts shifted by equal steps over one link pitch, shared by every track.
static func belt_frames() -> Array[ArrayMesh]:
	if _belt.is_empty():
		for i in BELT_FRAMES:
			var k := Kit.new(&"Belt")
			_belt_links(k, TRACK_PITCH * i / BELT_FRAMES)
			_belt.append(k.commit())
	return _belt


static func _hover_pad() -> Array[Kit]:
	var k := Kit.new(&"Body")
	k.cylinder(0.11, -0.248, -0.1, gun, 12)
	k.box(Vector3(0, -0.23, 0), Vector3(0.3, 0.036, 0.3), dark)
	for i in 4:
		k.at(Vector3.ZERO, Vector3(0, 90 * i + 45, 0))
		k.prism(_v2([0.08, -0.02, 0.2, -0.02, 0.2, 0.02, 0.08, 0.02]), -0.2, -0.07, trim, 0.008)
	k.at()
	# Dish shell, light band, skirt, then the lit fan well on the exhaust side.
	k.lathe(_v2([0.05, -0.12, 0.13, -0.12, 0.215, -0.07, 0.238, -0.02, 0.238, 0.03]), 24, paint)
	k.lathe(_v2([0.238, 0.03, 0.226, 0.036, 0.226, 0.074, 0.238, 0.08]), 24, cyan_glow)
	k.lathe(_v2([0.238, 0.08, 0.248, 0.09, 0.248, 0.215, 0.235, 0.23, 0.205, 0.23, 0.19, 0.12]), 24, dark)
	k.lathe(_v2([0.19, 0.12, 0, 0.1]), 24, Look.new(Color(0.2, 0.7, 0.95), 0.0, 0.5, 1.6))
	for i in 7:
		k.at(Vector3(0, 0.15, 0), Vector3(0, 360.0 / 7 * i, 0))
		k.quad(Vector3(0.04, 0.02, -0.02), Vector3(0.185, 0.025, -0.045), Vector3(0.185, -0.015, 0.045), Vector3(0.04, -0.01, 0.02),
			[Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP], gun)
	k.at()
	k.cylinder(0.05, 0.1, 0.19, steel, 8)
	return [k]


static func _thruster() -> Array[Kit]:
	var k := Kit.new(&"Body")
	k.box(Vector3(0, -0.23, 0), Vector3(0.44, 0.036, 0.44), dark)
	k.bolts(Vector3(0, -0.212, 0), Vector3(0.185, 0, 0), Vector3(0, 0, 0.185), Vector3.UP, steel)
	k.prism(Kit.regular(8, 0.2, PI / 8), -0.215, -0.04, paint, 0.02)
	k.prism(Kit.regular(8, 0.207, PI / 8), -0.15, -0.11, trim, 0.004)
	k.lathe(_v2([0.1, -0.05, 0.1, -0.01, 0.13, 0.03, 0.17, 0.1, 0.2, 0.18, 0.21, 0.24, 0.195, 0.248,
		0.183, 0.235, 0.172, 0.18]), 20, burnt)
	k.lathe(_v2([0.172, 0.18, 0.13, 0.12, 0.05, 0.1, 0, 0.17]), 20, orange_glow)
	for y: float in [0.07, 0.14]:
		k.at(Vector3(0, y, 0))
		k.torus(0.155 if y < 0.1 else 0.186, 0.014, copper, 20, 5)
	k.at()
	for i in 4:
		var d := Vector2.from_angle(TAU * i / 4 + PI / 4)
		k.hose([Vector3(d.x * 0.225, -0.13, d.y * 0.225), Vector3(d.x * 0.228, -0.02, d.y * 0.228), Vector3(d.x * 0.17, 0.07, d.y * 0.17)],
			0.018, steel, 5, 5)
	return [k]


# --- Guns -----------------------------------------------------------------------------------

## Deck ring, turning yoke and pitching cradle. Returns [Body, Yaw, Pitch].
static func _turret(half_gap: float, pivot: float, heavy := false) -> Array[Kit]:
	var body := Kit.new(&"Body")
	body.box(Vector3(0, -0.23, 0), Vector3(0.46, 0.036, 0.46), dark)
	body.bolts(Vector3(0, -0.212, 0), Vector3(0.195, 0, 0), Vector3(0, 0, 0.195), Vector3.UP, steel)
	body.cylinder(0.205, -0.215, -0.185, gun, 20, 0.008)
	var yaw := Kit.new(&"Yaw", null, Transform3D(Basis.IDENTITY, Vector3(0, -0.185, 0)))
	yaw.cylinder(0.19, 0.0, 0.04, paint, 16)
	var top := pivot + 0.185
	var w := 0.07 if heavy else 0.05
	for s: float in [-1.0, 1.0]:
		# Cheek plates, modelled in (z, y) and stood up.
		yaw.base = Transform3D(Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)), Vector3(s * (half_gap + 0.022), 0, 0))
		yaw.at()
		yaw.prism(_v2([-0.13, 0.03, 0.13, 0.03, w, top + 0.03, w * 0.5, top + 0.055, -w * 0.5, top + 0.055, -w, top + 0.03]), -0.02, 0.02, paint, 0.008)
		yaw.base = Transform3D.IDENTITY
		yaw.at(Vector3(s * (half_gap + 0.04), top, 0), Vector3(0, 0, -90 * s))
		yaw.cylinder(0.034, -0.01, 0.014, steel, 8, 0.005)
	yaw.at()
	var pitch := Kit.new(&"Pitch", yaw, Transform3D(Basis.IDENTITY, Vector3(0, top, 0)))
	return [body, yaw, pitch]


static func _muzzle(pitch: Kit, offset: Vector3) -> Kit:
	return Kit.new(&"Muzzle", pitch, Transform3D(Basis.IDENTITY, offset))


static func _machine_gun() -> Array[Kit]:
	var out := _turret(0.115, 0.03)
	var k := out[2]
	k.box(Vector3(0, 0, 0.03), Vector3(0.19, 0.17, 0.32), paint, 0.02)
	k.box(Vector3(0, 0, 0.2), Vector3(0.13, 0.11, 0.05), dark)
	# Belt box and feed.
	k.box(Vector3(0, 0.135, 0.06), Vector3(0.17, 0.13, 0.24), trim, 0.018)
	k.box(Vector3(0, 0.135, 0.06), Vector3(0.176, 0.03, 0.18), dark, 0.0)
	for i in 5:
		k.at(Vector3(0.085, 0.045 - 0.022 * i, -0.095))
		k.cylinder(0.009, -0.0, 0.03, brass, 5, 0.0)
	k.at(Vector3.ZERO, Kit.FORWARD)
	k.cylinder(0.088, 0.1, 0.19, gun, 12)
	for i in 6:
		var d := Vector2.from_angle(TAU * i / 6) * 0.052
		k.at(Vector3(d.x, d.y, 0), Kit.FORWARD)
		k.pipe(0.021, 0.012, 0.15, 0.66, steel, black, 7, 0.03)
	k.at(Vector3.ZERO, Kit.FORWARD)
	k.cylinder(0.018, 0.15, 0.6, dark, 6, 0.0)
	k.cylinder(0.084, 0.34, 0.37, dark, 12, 0.006)
	k.cylinder(0.084, 0.57, 0.605, dark, 12, 0.006)
	k.at()
	out.append(_muzzle(k, Vector3(0, 0, -0.67)))
	return out


static func _shotgun() -> Array[Kit]:
	var out := _turret(0.15, 0.0, true)
	var k := out[2]
	k.box(Vector3(0, 0, 0.06), Vector3(0.25, 0.21, 0.3), paint, 0.028)
	k.box(Vector3(0, 0, 0.215), Vector3(0.18, 0.13, 0.04), dark)
	k.box(Vector3(0, 0.0, -0.13), Vector3(0.22, 0.15, 0.1), dark, 0.015)
	for s: float in [-1.0, 1.0]:
		k.at(Vector3(s * 0.066, 0.01, 0), Kit.FORWARD)
		k.pipe(0.062, 0.044, 0.15, 0.44, gun, black, 14, 0.08)
		k.lathe(_v2([0.062, 0.37, 0.076, 0.38, 0.076, 0.45, 0.066, 0.46, 0.044, 0.46]), 14, steel)
	k.at()
	# Pump grip with finger grooves, rib between the barrels.
	k.box(Vector3(0, -0.055, -0.27), Vector3(0.2, 0.06, 0.13), trim, 0.016)
	for i in 3:
		k.box(Vector3(0, -0.055, -0.23 - 0.04 * i), Vector3(0.206, 0.066, 0.012), black, 0.0)
	k.box(Vector3(0, 0.075, -0.24), Vector3(0.03, 0.02, 0.34), dark, 0.005)
	# Spare shells racked across the top.
	k.box(Vector3(0, 0.112, 0.06), Vector3(0.22, 0.02, 0.24), dark, 0.005)
	for i in 4:
		k.at(Vector3(-0.01, 0.142, -0.025 + 0.056 * i), Kit.RIGHT)
		k.cylinder(0.026, -0.085, 0.09, red, 8, 0.006)
		k.cylinder(0.028, -0.1, -0.05, brass, 8, 0.004)
	k.at()
	out.append(_muzzle(k, Vector3(0, 0.01, -0.47)))
	return out


static func _laser() -> Array[Kit]:
	var out := _turret(0.09, 0.03)
	var k := out[2]
	k.at(Vector3.ZERO, Kit.FORWARD)
	k.prism(Kit.regular(6, 0.095, 0.0), -0.2, 0.14, paint, 0.018)
	for i in 4:
		k.prism(Kit.regular(6, 0.118, 0.0), -0.19 + 0.045 * i, -0.17 + 0.045 * i, dark, 0.004)
	k.lathe(_v2([0.075, 0.14, 0.04, 0.2, 0.04, 0.56]), 12, gun)
	for i in 4:
		k.at(Vector3(0, 0, -0.235 - 0.075 * i), Kit.FORWARD)
		k.cylinder(0.072 - 0.006 * i, 0.0, 0.022, dark, 12, 0.005)
		k.cylinder(0.052, 0.022, 0.053, red_glow, 12, 0.004)
	k.at(Vector3.ZERO, Kit.FORWARD)
	# Lens hood.
	k.lathe(_v2([0.04, 0.53, 0.07, 0.56, 0.07, 0.65, 0.062, 0.658, 0.05, 0.658, 0.045, 0.61]), 12, steel)
	k.lathe(_v2([0.047, 0.61, 0.03, 0.625, 0, 0.63]), 12, red_glow, true)
	k.at()
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(s * 0.05, -0.04, -0.4), Vector3(0.016, 0.016, 0.42), trim, 0.004)
	k.box(Vector3(0, 0.1, -0.02), Vector3(0.05, 0.05, 0.2), dark, 0.01)
	k.box(Vector3(0, 0.127, -0.02), Vector3(0.024, 0.008, 0.15), red_glow, 0.0)
	out.append(_muzzle(k, Vector3(0, 0, -0.67)))
	return out


static func _cannon() -> Array[Kit]:
	var out := _turret(0.155, 0.02, true)
	var k := out[2]
	# Mantlet: a blunt armoured wedge around the breech.
	k.base = Transform3D(Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)), Vector3.ZERO)
	k.at()
	k.prism(_v2([0.2, -0.13, 0.23, -0.09, 0.23, 0.1, 0.16, 0.17, -0.06, 0.17, -0.2, 0.08, -0.2, -0.08, -0.12, -0.14]), -0.15, 0.15, paint, 0.022)
	k.base = Transform3D.IDENTITY
	k.at(Vector3.ZERO, Kit.FORWARD)
	k.lathe(_v2([0.135, 0.15, 0.135, 0.26, 0.12, 0.28, 0.1, 0.3, 0.1, 0.5, 0.085, 0.52, 0.08, 0.84]), 16, gun)
	k.lathe(_v2([0.1375, 0.215, 0.1375, 0.245]), 16, trim)
	# Muzzle brake with side ports.
	k.lathe(_v2([0.08, 0.78, 0.125, 0.8, 0.125, 0.96, 0.115, 0.972, 0.075, 0.972]), 16, dark)
	k.lathe(_v2([0.075, 0.972, 0.07, 0.86, 0, 0.86]), 16, black)
	k.at()
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(s * 0.112, 0, -0.85), Vector3(0.04, 0.1, 0.03), black, 0.0)
		k.box(Vector3(s * 0.112, 0, -0.91), Vector3(0.04, 0.1, 0.03), black, 0.0)
		# Recoil cylinders.
		k.at(Vector3(s * 0.075, 0.135, 0), Kit.FORWARD)
		k.cylinder(0.04, 0.0, 0.3, dark, 10)
		k.cylinder(0.02, 0.3, 0.46, steel, 8, 0.0)
		k.at()
	k.box(Vector3(0, 0.125, -0.455), Vector3(0.22, 0.07, 0.035), dark, 0.008)
	k.box(Vector3(0, 0.172, 0.05), Vector3(0.16, 0.012, 0.16), trim, 0.004)
	k.bolts(Vector3(0, 0.17, 0.05), Vector3(0.115, 0, 0), Vector3(0, 0, 0.08), Vector3.UP, steel)
	out.append(_muzzle(k, Vector3(0, 0, -0.98)))
	return out


static func _rocket_pod() -> Array[Kit]:
	var out := _turret(0.195, 0.04, true)
	var k := out[2]
	k.box(Vector3(0, 0.02, 0.0), Vector3(0.38, 0.3, 0.4), paint, 0.025)
	k.box(Vector3(0, 0.02, 0.1), Vector3(0.388, 0.308, 0.05), trim, 0.008)
	k.box(Vector3(0, 0.02, -0.2), Vector3(0.36, 0.28, 0.02), black, 0.0)
	for ix in 3:
		for iy in 2:
			var p := Vector3(-0.118 + 0.118 * ix, -0.046 + 0.132 * iy, 0)
			k.at(p, Kit.FORWARD)
			k.lathe(_v2([0.056, 0.18, 0.056, 0.242, 0.052, 0.248, 0.046, 0.248, 0.046, 0.21]), 12, dark)
			k.lathe(_v2([0.036, 0.205, 0.036, 0.226, 0.024, 0.258, 0, 0.285]), 10, red)
			k.at(p, Vector3(90, 0, 0))
			k.pipe(0.05, 0.036, 0.19, 0.225, dark, black, 10, 0.02)
	k.at()
	out.append(_muzzle(k, Vector3(0, 0.02, -0.3)))
	return out


static func _flamethrower() -> Array[Kit]:
	var out := _turret(0.1, -0.02)
	var k := out[2]
	k.box(Vector3(0, 0, 0.02), Vector3(0.16, 0.13, 0.28), dark, 0.018)
	# Twin fuel bottles riding on top.
	for s: float in [-1.0, 1.0]:
		k.at(Vector3(s * 0.088, 0.135, 0.02), Kit.FORWARD)
		k.lathe(_v2([0, -0.215, 0.045, -0.205, 0.072, -0.17, 0.082, -0.13]), 14, paint, true)
		k.lathe(_v2([0.082, -0.13, 0.082, 0.12]), 14, paint)
		k.lathe(_v2([0.082, 0.12, 0.07, 0.165, 0.04, 0.19, 0, 0.195]), 14, paint, true)
		k.lathe(_v2([0.0835, -0.05, 0.0835, 0.04]), 14, trim)
		k.torus(0.082, 0.009, dark, 14, 4)
		k.cylinder(0.02, 0.19, 0.225, brass, 6, 0.004)
		k.at()
		k.hose([Vector3(s * 0.088, 0.135, -0.2), Vector3(s * 0.085, 0.12, -0.28), Vector3(s * 0.04, 0.02, -0.3)], 0.014, copper, 6, 5)
	k.at(Vector3.ZERO, Kit.FORWARD)
	k.cylinder(0.05, 0.1, 0.42, gun, 10)
	k.cylinder(0.062, 0.27, 0.33, brass, 8)
	# Scorched horn with the pilot light under it.
	k.lathe(_v2([0.045, 0.4, 0.06, 0.42, 0.105, 0.55, 0.105, 0.575, 0.092, 0.575, 0.05, 0.46]), 14, burnt)
	k.lathe(_v2([0.05, 0.46, 0, 0.45]), 14, orange_glow)
	k.at(Vector3(0, -0.085, 0), Kit.FORWARD)
	k.cylinder(0.014, 0.1, 0.53, copper, 6, 0.0)
	k.lathe(_v2([0.018, 0.53, 0.024, 0.55, 0, 0.61]), 6, orange_glow, true)
	k.at()
	out.append(_muzzle(k, Vector3(0, 0, -0.58)))
	return out


# --- Melee ------------------------------------------------------------------------------------

static func _saw() -> Array[Kit]:
	var body := Kit.new(&"Body")
	body.box(Vector3(0, -0.23, 0), Vector3(0.46, 0.036, 0.46), dark)
	body.bolts(Vector3(0, -0.212, 0), Vector3(0.195, 0, 0), Vector3(0, 0, 0.195), Vector3.UP, steel)
	for s: float in [-1.0, 1.0]:
		body.base = Transform3D(Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)), Vector3(s * 0.1, 0, 0))
		body.at()
		body.prism(_v2([-0.2, -0.215, 0.2, -0.215, 0.07, 0.34, 0.035, 0.375, -0.035, 0.375, -0.07, 0.34]), -0.025, 0.025, paint, 0.012)
		body.prism(_v2([-0.12, -0.17, 0.12, -0.17, 0.04, 0.17, -0.04, 0.17]), -0.028, 0.028, black, 0.0)
	body.base = Transform3D.IDENTITY
	body.at(Vector3(0, 0.31, 0), Kit.RIGHT)
	body.cylinder(0.085, 0.12, 0.235, trim, 12, 0.015)
	body.cylinder(0.05, 0.23, 0.248, steel, 8)
	body.cylinder(0.05, -0.15, -0.12, steel, 8)
	body.at()
	var axle := Kit.new(&"Axle", null, Transform3D(Basis.from_euler(Vector3(0, 0, -PI / 2)), Vector3(0, 0.31, 0)))
	var k := Kit.new(&"Spin", axle)
	k.prism(Kit.cog(18, _v2([0.0, 0.455, 0.15, 0.55, 0.32, 0.545, 0.55, 0.47])), -0.014, 0.014, steel, 0.008)
	k.cylinder(0.4, -0.017, 0.017, gun, 24, 0.0)
	k.cylinder(0.2, -0.032, 0.032, paint, 16, 0.01)
	k.cylinder(0.08, -0.07, 0.07, steel, 10, 0.0)
	# Vents make the turning visible.
	for i in 6:
		k.at(Vector3.ZERO, Vector3(0, 60 * i, 0))
		k.box(Vector3(0.3, 0, 0), Vector3(0.12, 0.038, 0.05), black, 0.0)
		k.box(Vector3(0.14, 0, 0), Vector3(0.05, 0.07, 0.03), trim, 0.0)
	k.at()
	return [body, axle, k]


static func _drum() -> Array[Kit]:
	var body := Kit.new(&"Body")
	body.box(Vector3(0, -0.225, 0), Vector3(1.44, 0.048, 0.34), dark, 0.014)
	for s: float in [-1.0, 1.0]:
		body.base = Transform3D(Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)), Vector3(s * 0.705, 0, 0))
		body.at()
		body.prism(_v2([-0.235, -0.248, 0.235, -0.248, 0.235, -0.12, 0.12, 0.32, 0.06, 0.38, -0.06, 0.38, -0.12, 0.32, -0.235, -0.12]),
			-0.042, 0.042, paint, 0.018)
		body.base = Transform3D.IDENTITY
		body.at(Vector3(s * 0.73, 0.27, 0), Vector3(0, 0, -90 * s))
		body.cylinder(0.085, -0.01, 0.018, steel, 10, 0.006)
		body.at()
		for z: float in [-0.15, 0.15]:
			body.bolt(Vector3(s * 0.745, -0.17, z), Vector3(s, 0, 0), steel, 0.026, 0.005)
	var k := Kit.new(&"Spin", null, Transform3D(Basis.IDENTITY, Vector3(0, 0.27, 0)))
	k.at(Vector3.ZERO, Kit.RIGHT)
	k.lathe(_v2([0, -0.645, 0.09, -0.645, 0.09, -0.63, 0.29, -0.63, 0.32, -0.6, 0.32, 0.6, 0.29, 0.63, 0.09, 0.63, 0.09, 0.645, 0, 0.645]), 18, gun)
	for x: float in [-0.52, -0.26, 0.0, 0.26, 0.52]:
		k.lathe(_v2([0.32, x - 0.045, 0.334, x - 0.035, 0.334, x + 0.035, 0.32, x + 0.045]), 18, trim if x == 0.0 else paint)
	# Hooked beater teeth, spiralling round the drum.
	for i in 9:
		for half in 2:
			k.at(Vector3(-0.52 + 0.13 * i, 0, 0), Vector3(180.0 * half + 40.0 * i, 0, 0))
			k.base = Transform3D.IDENTITY
			var stand := Transform3D(Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)), Vector3.ZERO)
			k.base = k._local * stand
			k.at()
			k.prism(_v2([-0.09, 0.3, 0.075, 0.3, 0.06, 0.446, 0.02, 0.446]), -0.04, 0.04, steel, 0.012)
			k.base = Transform3D.IDENTITY
	k.at()
	return [body, k]


static func _hammer() -> Array[Kit]:
	var body := Kit.new(&"Body")
	body.box(Vector3(0, -0.23, 0), Vector3(0.48, 0.036, 0.48), dark)
	body.bolts(Vector3(0, -0.212, 0), Vector3(0.205, 0, 0), Vector3(0, 0, 0.205), Vector3.UP, steel)
	for s: float in [-1.0, 1.0]:
		body.base = Transform3D(Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)), Vector3(s * 0.15, 0, 0))
		body.at()
		body.prism(_v2([-0.22, -0.215, 0.22, -0.215, 0.09, 0.15, 0.045, 0.2, -0.045, 0.2, -0.09, 0.15]), -0.032, 0.032, paint, 0.014)
		body.base = Transform3D.IDENTITY
		body.at(Vector3(s * 0.18, 0.1, 0), Vector3(0, 0, -90 * s))
		body.cylinder(0.07, -0.01, 0.045, steel, 10)
		body.at()
	# Facing backwards, so that a positive turn swings the head over the top to the front.
	var hinge := Kit.new(&"Hinge", null, Transform3D(Basis.from_euler(Vector3(0, PI, 0)), Vector3(0, 0.1, 0)))
	var k := Kit.new(&"Arm", hinge)
	k.base = Transform3D(Basis.from_euler(Vector3(deg_to_rad(-60), 0, 0)), Vector3.ZERO)
	k.at(Vector3.ZERO, Kit.RIGHT)
	k.cylinder(0.105, -0.11, 0.11, gun, 14, 0.015)
	k.at()
	k.box(Vector3(0, 0.2, 0), Vector3(0.15, 0.3, 0.16), dark, 0.02)
	k.box(Vector3(0, 0.78, 0), Vector3(0.095, 1.3, 0.13), paint, 0.02)
	for i in 4:
		k.box(Vector3(0, 0.5 + 0.2 * i, 0), Vector3(0.1, 0.09, 0.07), black, 0.0)
	k.box(Vector3(0, 1.36, 0), Vector3(0.15, 0.14, 0.17), dark, 0.02)
	# Head: heavy block, coloured collar, studded steel face on the striking side.
	k.at(Vector3(0, 1.55, 0), Vector3(90, 0, 0))
	var outline := _v2([-0.2, -0.13, -0.15, -0.18, 0.15, -0.18, 0.2, -0.13, 0.2, 0.13, 0.15, 0.18, -0.15, 0.18, -0.2, 0.13])
	k.prism(outline, -0.2, 0.17, gun, 0.025)
	var collar := PackedVector2Array()
	for p in outline:
		collar.append(p * 1.05)
	k.prism(collar, -0.08, 0.05, trim, 0.012)
	k.prism(outline, 0.185, 0.27, steel, 0.02)
	for ix: float in [-0.1, 0.1]:
		for iz: float in [-0.09, 0.09]:
			k.at(Vector3(ix, 1.55 - iz, 0.265), Vector3(90, 45, 0))
			k.lathe(_v2([0.075, 0.0, 0.0, 0.085]), 4, steel)
	k.at()
	return [body, hinge, k]


static func _flipper() -> Array[Kit]:
	var body := Kit.new(&"Body")
	body.box(Vector3(0, -0.23, 0), Vector3(0.48, 0.036, 0.48), dark)
	body.box(Vector3(0, -0.15, 0.1), Vector3(0.34, 0.14, 0.26), gun, 0.02)
	for s: float in [-1.0, 1.0]:
		body.base = Transform3D(Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)), Vector3(s * 0.222, 0, 0))
		body.at()
		body.prism(_v2([-0.06, -0.215, 0.245, -0.215, 0.245, 0.12, 0.2, 0.17, 0.14, 0.17, 0.1, 0.12]), -0.024, 0.024, paint, 0.012)
		body.base = Transform3D.IDENTITY
		body.at(Vector3(s * 0.235, 0.09, 0.165), Vector3(0, 0, -90 * s))
		body.cylinder(0.045, -0.02, 0.013, steel, 8, 0.004)
	body.at(Vector3(0, -0.16, 0.1), Vector3(-40, 0, 0))
	body.cylinder(0.05, 0.0, 0.17, steel, 10, 0.0)
	body.at()
	var k := Kit.new(&"Arm", null, Transform3D(Basis.IDENTITY, Vector3(0, 0.09, 0.165)))
	k.at(Vector3.ZERO, Kit.RIGHT)
	k.cylinder(0.055, -0.19, 0.19, gun, 12)
	k.at()
	k.base = Transform3D(Basis.from_euler(Vector3(deg_to_rad(-13.5), 0, 0)), Vector3.ZERO)
	k.at()
	k.box(Vector3(0, 0.02, -0.56), Vector3(0.38, 0.045, 1.1), paint, 0.014)
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(s * 0.2, 0.005, -0.58), Vector3(0.05, 0.1, 1.06), dark, 0.014)
		k.bolt(Vector3(s * 0.2, 0.054, -0.1), Vector3.UP, steel, 0.018)
		k.bolt(Vector3(s * 0.2, 0.054, -1.05), Vector3.UP, steel, 0.018)
	for i in 5:
		var z := -0.95 + 0.17 * i
		for s: float in [-1.0, 1.0]:
			k.flat_quad(Vector3(0, 0.0435, z), Vector3(0, 0.0435, z + 0.07), Vector3(s * 0.165, 0.0435, z + 0.16),
				Vector3(s * 0.165, 0.0435, z + 0.09), Vector3.UP, trim)
	# Sharpened lip.
	k.base *= Transform3D(Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)), Vector3.ZERO)
	k.at()
	k.prism(_v2([-1.08, -0.034, -1.08, 0.05, -1.16, 0.045, -1.33, -0.01, -1.33, -0.034]), -0.235, 0.235, steel, 0.004)
	return [body, k]


static func _spike() -> Array[Kit]:
	var k := Kit.new(&"Body")
	k.box(Vector3(0, -0.225, 0), Vector3(0.48, 0.046, 0.48), dark, 0.014)
	k.bolts(Vector3(0, -0.202, 0), Vector3(0.195, 0, 0), Vector3(0, 0, 0.195), Vector3.UP, steel, 0.026)
	k.prism(Kit.regular(8, 0.2, PI / 8), -0.205, -0.14, paint, 0.02)
	k.cylinder(0.155, -0.15, -0.115, trim, 12, 0.008)
	k.lathe(_v2([0.135, -0.13, 0.115, -0.04, 0.075, 0.09, 0.03, 0.21, 0, 0.249]), 8, steel)
	for i in 4:
		k.base = Transform3D(Basis.from_euler(Vector3(0, PI / 2 * i, 0)) * Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)), Vector3.ZERO)
		k.at()
		k.prism(_v2([0.05, -0.2, 0.225, -0.2, 0.225, -0.16, 0.1, 0.06, 0.05, 0.06]), -0.02, 0.02, paint, 0.008)
	return [k]


# --- Utility ----------------------------------------------------------------------------------

static func _battery() -> Array[Kit]:
	var k := Kit.new(&"Body")
	k.box(Vector3(0, -0.225, 0), Vector3(0.48, 0.046, 0.48), dark, 0.014)
	k.box(Vector3(0, -0.03, 0), Vector3(0.42, 0.36, 0.42), black, 0.02)
	k.box(Vector3(0, 0.125, 0), Vector3(0.46, 0.07, 0.46), paint, 0.02)
	k.box(Vector3(0, -0.17, 0), Vector3(0.45, 0.08, 0.45), paint, 0.02)
	for s: float in [-1.0, 1.0]:
		k.at(Vector3(s * 0.11, 0, 0.0))
		k.cylinder(0.075, 0.15, 0.19, dark, 12)
		k.cylinder(0.05, 0.185, 0.246, red if s > 0.0 else steel, 10)
		k.at()
		# Lightning on front and back, charge bars on the flanks.
		k.base = Transform3D(Basis(Vector3(s, 0, 0), Vector3(0, 0, s), Vector3(0, -1, 0)), Vector3.ZERO)
		k.at()
		k.prism(_v2([0.045, -0.085, -0.075, 0.035, -0.012, 0.035, -0.045, 0.125, 0.075, 0.0, 0.012, 0.0]), 0.205, 0.226, amber_glow, 0.003)
		k.base = Transform3D.IDENTITY
		k.at()
		for i in 4:
			k.box(Vector3(s * 0.212, -0.095 + 0.052 * i, 0), Vector3(0.02, 0.034, 0.26), amber_glow, 0.004)
	k.box(Vector3(0, 0.17, 0.15), Vector3(0.3, 0.03, 0.05), trim, 0.01)
	k.hose([Vector3(0.11, 0.23, 0), Vector3(0.12, 0.225, 0.13), Vector3(0.16, 0.14, 0.2)], 0.02, red, 6, 6)
	k.hose([Vector3(-0.11, 0.23, 0), Vector3(-0.12, 0.225, 0.13), Vector3(-0.16, 0.14, 0.2)], 0.02, black, 6, 6)
	return [k]


static func _shield() -> Array[Kit]:
	var k := Kit.new(&"Body")
	k.box(Vector3(0, -0.23, 0), Vector3(0.46, 0.036, 0.46), dark)
	k.prism(Kit.regular(8, 0.235, PI / 8), -0.215, -0.13, paint, 0.022)
	k.lathe(_v2([0.16, -0.14, 0.15, -0.1, 0.07, -0.07, 0.05, -0.01, 0, -0.01]), 14, gun)
	k.at(Vector3(0, -0.128, 0))
	k.torus(0.178, 0.012, violet_glow, 20, 5)
	k.at(Vector3(0, 0.075, 0))
	k.sphere(0.105, violet_glow, 14, 8)
	k.at()
	for i in 3:
		k.base = Transform3D(Basis.from_euler(Vector3(0, TAU * i / 3 + PI / 2, 0)) * Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)), Vector3.ZERO)
		k.at()
		k.prism(_v2([0.15, -0.16, 0.225, -0.16, 0.245, 0.02, 0.215, 0.16, 0.12, 0.245, 0.09, 0.215, 0.165, 0.13, 0.185, 0.02]), -0.03, 0.03, paint, 0.01)
		k.prism(_v2([0.12, 0.245, 0.09, 0.215, 0.07, 0.19, 0.1, 0.24]), -0.018, 0.018, steel, 0.004)
		k.base = Transform3D.IDENTITY
	k.at()
	return [k]


static func _repair() -> Array[Kit]:
	var k := Kit.new(&"Body")
	k.box(Vector3(0, -0.225, 0), Vector3(0.46, 0.046, 0.46), dark, 0.014)
	k.framed_box(Vector3(0, -0.005, 0), Vector3(0.46, 0.41, 0.46), paint, white, 0.05, 0.012, 0.03)
	var c := 0.042
	var d := 0.125
	var cross := _v2([-c, -d, c, -d, c, -c, d, -c, d, c, c, c, c, d, -c, d, -c, c, -d, c, -d, -c, -c, -c])
	k.at()
	k.prism(cross, 0.18, 0.212, green_glow, 0.006)
	for i in 4:
		k.at(Vector3(0, -0.005, 0), Vector3(90, 90 * i, 0))
		k.prism(cross, 0.2, 0.236, green_glow, 0.006)
	k.at()
	# Folded welding arms along two edges.
	for s: float in [-1.0, 1.0]:
		k.at(Vector3(s * 0.185, 0.2, s * 0.185))
		k.cylinder(0.034, 0.0, 0.035, steel, 8)
		k.at()
		k.box(Vector3(s * 0.185, 0.222, s * 0.05), Vector3(0.028, 0.026, 0.24), trim, 0.006)
		k.box(Vector3(s * 0.185, 0.222, s * -0.1), Vector3(0.04, 0.036, 0.06), steel, 0.008)
	return [k]


static func _gyro() -> Array[Kit]:
	var k := Kit.new(&"Body")
	k.box(Vector3(0, -0.225, 0), Vector3(0.44, 0.046, 0.44), dark, 0.014)
	k.bolts(Vector3(0, -0.202, 0), Vector3(0.18, 0, 0), Vector3(0, 0, 0.18), Vector3.UP, steel)
	k.cylinder(0.09, -0.21, -0.17, trim, 12)
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(s * 0.225, -0.09, 0), Vector3(0.036, 0.25, 0.09), paint, 0.01)
	# Nested gimbal rings around a heavy flywheel.
	k.at(Vector3(0, 0.02, 0), Vector3(90, 0, 0))
	k.lathe(_v2([0.19, -0.022, 0.215, -0.022, 0.224, -0.013, 0.224, 0.013, 0.215, 0.022, 0.19, 0.022, 0.19, -0.022]), 24, paint)
	k.at(Vector3(0, 0.02, 0), Vector3(25, 0, 20))
	k.lathe(_v2([0.158, -0.016, 0.182, -0.016, 0.182, 0.016, 0.158, 0.016, 0.158, -0.016]), 24, brass)
	k.lathe(_v2([0, -0.035, 0.05, -0.035, 0.06, -0.015, 0.1, -0.015, 0.105, -0.035, 0.14, -0.035, 0.146, -0.025,
		0.146, 0.025, 0.14, 0.035, 0.105, 0.035, 0.1, 0.015, 0.06, 0.015, 0.05, 0.035, 0, 0.035]), 20, steel)
	k.lathe(_v2([0.1475, -0.008, 0.1475, 0.008]), 20, cyan_glow)
	k.cylinder(0.018, -0.155, 0.155, copper, 8, 0.004)
	k.at()
	return [k]


# --- Second wave --------------------------------------------------------------------------------

## Shapes drawn in (z, y) and stretched along X.
static func _side_on(x := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)), Vector3(x, 0, 0))


static func _slab() -> Array[Kit]:
	var k := Kit.new(&"Body")
	k.box(Vector3.ZERO, Vector3(1.46, 0.452, 0.452), black, 0.03)
	var plate := _v2([-0.725, -0.13, -0.63, -0.225, 0.63, -0.225, 0.725, -0.13, 0.725, 0.13, 0.63, 0.225, -0.63, 0.225, -0.725, 0.13])
	for turn in 4:
		k.at(Vector3.ZERO, Vector3(90 * turn, 0, 0))
		k.prism(plate, 0.2, 0.247, paint, 0.022)
		for x: float in [-0.5, 0.0, 0.5]:
			k.bolts(Vector3(x, 0.243, 0), Vector3(0.13, 0, 0), Vector3(0, 0, 0.15), Vector3.UP, steel, 0.026, 0.006)
		for x: float in [-0.25, 0.25]:
			k.box(Vector3(x, 0.24, 0), Vector3(0.05, 0.016, 0.36), trim, 0.004)
	for s: float in [-1.0, 1.0]:
		k.at(Vector3.ZERO, Vector3(0, 0, -90 * s))
		k.prism(_v2([-0.2, -0.13, -0.13, -0.2, 0.13, -0.2, 0.2, -0.13, 0.2, 0.13, 0.13, 0.2, -0.13, 0.2, -0.2, 0.13]), 0.7, 0.747, paint, 0.02)
	k.at()
	return [k]


static func _plow() -> Array[Kit]:
	var k := Kit.new(&"Body")
	k.base = _side_on()
	k.at()
	k.prism(_v2([0.248, -0.248, 0.248, 0.213, -0.213, -0.248]), -0.7, 0.7, dark, 0.01)
	for x: float in [-0.72, -0.25, 0.25, 0.72]:
		k.prism(_v2([0.248, -0.248, 0.248, 0.248, 0.215, 0.248, -0.248, -0.215, -0.248, -0.248]), x - 0.026, x + 0.026, paint, 0.012)
	k.base = Transform3D(Basis.from_euler(Vector3(-PI / 4, 0, 0)), Vector3.ZERO)
	k.at()
	# Now +Y looks out of the slope and -Z runs down it.
	k.box(Vector3(0, -0.008, -0.265), Vector3(1.4, 0.034, 0.1), steel, 0.01)
	for i in 3:
		var x := -0.485 + 0.485 * i
		k.box(Vector3(x, -0.01, 0.055), Vector3(0.41, 0.036, 0.51), paint, 0.012)
		for s: float in [-1.0, 1.0]:
			k.flat_quad(Vector3(x, 0.0095, -0.06), Vector3(x, 0.0095, 0.02), Vector3(x + s * 0.16, 0.0095, 0.16),
				Vector3(x + s * 0.16, 0.0095, 0.08), Vector3.UP, trim)
			k.bolt(Vector3(x + s * 0.165, 0.007, 0.27), Vector3.UP, steel, 0.02, 0.008)
	return [k]


static func _lift_fan() -> Array[Kit]:
	var k := Kit.new(&"Body")
	k.box(Vector3(0, -0.23, 0), Vector3(0.44, 0.036, 0.44), dark)
	k.cylinder(0.17, -0.22, 0.1, gun, 14, 0.02)
	for i in 4:
		k.at(Vector3.ZERO, Vector3(0, 90 * i + 45, 0))
		k.box(Vector3(0.38, -0.12, 0), Vector3(0.5, 0.09, 0.07), trim, 0.014)
	k.at()
	# Duct: outer shell, light band, rolled lip and the inner wall.
	k.lathe(_v2([0.6, -0.2, 0.68, -0.18, 0.725, -0.1, 0.725, 0.02]), 32, paint)
	k.lathe(_v2([0.725, 0.02, 0.712, 0.028, 0.712, 0.072, 0.725, 0.08]), 32, cyan_glow)
	k.lathe(_v2([0.725, 0.08, 0.742, 0.1, 0.742, 0.21, 0.72, 0.235, 0.67, 0.235, 0.64, 0.1, 0.6, -0.2]), 32, dark)
	k.lathe(_v2([0.62, 0.0, 0, -0.04]), 32, Look.new(Color(0.2, 0.7, 0.95), 0.0, 0.5, 1.2))
	for i in 9:
		k.at(Vector3(0, 0.1, 0), Vector3(0, 40.0 * i, 0))
		k.quad(Vector3(0.15, 0.03, -0.05), Vector3(0.62, 0.03, -0.1), Vector3(0.62, -0.03, 0.1), Vector3(0.15, -0.03, 0.05),
			[Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP], gun)
	k.at()
	k.lathe(_v2([0.17, 0.08, 0.15, 0.15, 0.08, 0.2, 0, 0.215]), 14, trim, true)
	return [k]


static func _railgun() -> Array[Kit]:
	var out := _turret(0.13, 0.02, true)
	var k := out[2]
	k.box(Vector3(0, 0, 0.05), Vector3(0.23, 0.2, 0.34), paint, 0.024)
	k.box(Vector3(0, 0.115, 0.05), Vector3(0.14, 0.05, 0.26), dark, 0.012)
	k.box(Vector3(0, 0.142, 0.05), Vector3(0.05, 0.01, 0.2), cyan_glow, 0.0)
	# Two rails with the lit gap between them, clamped by coils.
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(0, s * 0.058, -0.54), Vector3(0.1, 0.05, 0.86), steel, 0.01)
		k.box(Vector3(0, s * 0.088, -0.4), Vector3(0.05, 0.02, 0.5), copper, 0.004)
	k.box(Vector3(0, 0, -0.5), Vector3(0.03, 0.05, 0.76), cyan_glow, 0.0)
	for i in 4:
		k.box(Vector3(0, 0, -0.22 - 0.17 * i), Vector3(0.17, 0.23 - 0.012 * i, 0.055), dark, 0.014)
		for s: float in [-1.0, 1.0]:
			k.box(Vector3(s * 0.087, 0, -0.22 - 0.17 * i), Vector3(0.006, 0.09, 0.03), cyan_glow, 0.0)
	k.box(Vector3(0, 0, -0.94), Vector3(0.13, 0.19, 0.05), trim, 0.012)
	k.hose([Vector3(0.1, -0.06, 0.16), Vector3(0.14, -0.1, 0.02), Vector3(0.1, -0.09, -0.16)], 0.018, copper, 6, 6)
	out.append(_muzzle(k, Vector3(0, 0, -0.97)))
	return out


static func _plasma() -> Array[Kit]:
	var out := _turret(0.115, 0.03)
	var k := out[2]
	k.box(Vector3(0, 0, 0.09), Vector3(0.19, 0.18, 0.22), paint, 0.024)
	k.box(Vector3(0, 0.105, 0.09), Vector3(0.1, 0.04, 0.16), dark, 0.01)
	k.at(Vector3.ZERO, Kit.FORWARD)
	# Glowing chamber in a cage.
	k.lathe(_v2([0.06, 0.02, 0.078, 0.05, 0.078, 0.22, 0.06, 0.25]), 14, violet_glow, true)
	k.cylinder(0.098, 0.0, 0.035, dark, 14)
	k.cylinder(0.098, 0.235, 0.275, dark, 14)
	k.lathe(_v2([0.07, 0.275, 0.05, 0.32, 0.05, 0.52, 0.075, 0.55, 0.075, 0.62, 0.05, 0.62]), 14, gun)
	k.lathe(_v2([0.05, 0.62, 0.044, 0.57, 0, 0.57]), 14, violet_glow)
	for y: float in [0.37, 0.43, 0.49]:
		k.cylinder(0.064, y, y + 0.022, trim, 12, 0.005)
	k.at()
	for i in 4:
		var d := Vector2.from_angle(TAU * i / 4 + PI / 4) * 0.092
		k.box(Vector3(d.x, d.y, -0.135), Vector3(0.022, 0.022, 0.22), steel, 0.005)
	out.append(_muzzle(k, Vector3(0, 0, -0.63)))
	return out


static func _mortar() -> Array[Kit]:
	var out := _turret(0.175, 0.0, true)
	var k := out[2]
	k.at(Vector3.ZERO, Kit.FORWARD)
	k.lathe(_v2([0, -0.2, 0.08, -0.19, 0.135, -0.13, 0.15, -0.05]), 16, dark, true)
	k.lathe(_v2([0.15, -0.05, 0.15, 0.1, 0.13, 0.12, 0.13, 0.36]), 16, paint)
	k.lathe(_v2([0.13, 0.36, 0.158, 0.375, 0.158, 0.45, 0.148, 0.46, 0.108, 0.46]), 16, steel)
	k.lathe(_v2([0.108, 0.46, 0.1, 0.24, 0, 0.24]), 16, black)
	k.lathe(_v2([0.1525, 0.0, 0.1525, 0.05]), 16, trim)
	k.lathe(_v2([0.1325, 0.2, 0.1325, 0.225]), 16, trim)
	k.at()
	# Bombs waiting on the deck beside the barrel.
	var body := out[0]
	for s: float in [-1.0, 1.0]:
		body.at(Vector3(s * 0.19, -0.2, 0.17))
		body.cylinder(0.045, 0.0, 0.1, dark, 10)
		body.lathe(_v2([0.045, 0.1, 0.03, 0.14, 0, 0.155]), 10, orange_glow, true)
	body.at()
	out.append(_muzzle(k, Vector3(0, 0, -0.47)))
	return out


static func _mine_layer() -> Array[Kit]:
	var out := _turret(0.175, 0.0, true)
	var k := out[2]
	# A drum of mines feeding a flat launching chute.
	k.at(Vector3(0, 0.02, 0.05), Kit.RIGHT)
	k.cylinder(0.17, -0.145, 0.145, paint, 18, 0.02)
	k.cylinder(0.174, -0.05, 0.05, trim, 18, 0.004)
	k.cylinder(0.07, -0.158, 0.158, steel, 8)
	k.at()
	k.box(Vector3(0, -0.075, -0.2), Vector3(0.3, 0.03, 0.42), gun, 0.008)
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(s * 0.143, -0.03, -0.2), Vector3(0.026, 0.12, 0.42), dark, 0.01)
		k.box(Vector3(s * 0.143, 0.034, -0.2), Vector3(0.03, 0.012, 0.36), amber_glow, 0.0)
	k.at(Vector3(0, -0.055, -0.25))
	k.cylinder(0.11, 0.0, 0.05, dark, 14, 0.015)
	k.cylinder(0.035, 0.05, 0.07, red_glow, 8, 0.008)
	k.at()
	out.append(_muzzle(k, Vector3(0, -0.02, -0.42)))
	return out


static func _tesla() -> Array[Kit]:
	var k := Kit.new(&"Body")
	k.box(Vector3(0, -0.23, 0), Vector3(0.46, 0.036, 0.46), dark)
	k.bolts(Vector3(0, -0.212, 0), Vector3(0.195, 0, 0), Vector3(0, 0, 0.195), Vector3.UP, steel)
	k.prism(Kit.regular(8, 0.2, PI / 8), -0.215, -0.15, paint, 0.016)
	k.cylinder(0.07, -0.15, 0.12, white, 12, 0.0)
	for i in 6:
		k.at(Vector3(0, -0.125 + 0.036 * i, 0))
		k.torus(0.083 - 0.003 * i, 0.016, copper, 16, 6)
	k.at(Vector3(0, 0.155, 0))
	k.torus(0.135, 0.05, steel, 22, 8)
	k.cylinder(0.1, -0.03, 0.03, trim, 16)
	k.sphere(0.075, cyan_glow, 14, 8)
	k.at()
	for i in 4:
		k.at(Vector3.ZERO, Vector3(0, 90 * i + 45, 0))
		k.box(Vector3(0.21, -0.12, 0), Vector3(0.035, 0.2, 0.035), paint, 0.008)
		k.at(Vector3.ZERO, Vector3(0, 90 * i + 45, 0))
		k.box(Vector3(0.21, -0.01, 0), Vector3(0.04, 0.025, 0.04), cyan_glow, 0.004)
	k.at()
	return [k, Kit.new(&"Muzzle", null, Transform3D(Basis.IDENTITY, Vector3(0, 0.2, 0)))]


static func _blade() -> Array[Kit]:
	var body := Kit.new(&"Body")
	body.box(Vector3(0, -0.225, 0), Vector3(0.48, 0.046, 0.48), dark, 0.014)
	body.bolts(Vector3(0, -0.202, 0), Vector3(0.2, 0, 0), Vector3(0, 0, 0.2), Vector3.UP, steel)
	body.prism(Kit.regular(8, 0.21, PI / 8), -0.205, -0.08, paint, 0.022)
	body.cylinder(0.12, -0.08, 0.0, steel, 14)
	var k := Kit.new(&"Spin", null, Transform3D(Basis.IDENTITY, Vector3(0, 0.07, 0)))
	# The bar, thinning towards hooked steel tips.
	k.prism(_v2([-0.72, -0.075, -0.2, -0.13, 0.2, -0.13, 0.72, -0.075, 0.72, 0.075, 0.2, 0.13, -0.2, 0.13, -0.72, 0.075]), -0.05, 0.05, paint, 0.018)
	for half in 2:
		k.at(Vector3.ZERO, Vector3(0, 180 * half, 0))
		k.prism(_v2([0.66, -0.1, 0.9, -0.13, 0.94, -0.06, 0.9, 0.09, 0.66, 0.1]), -0.075, 0.075, steel, 0.02)
		k.box(Vector3(0.46, 0, 0), Vector3(0.09, 0.112, 0.13), trim, 0.006)
		k.box(Vector3(0.31, 0, 0), Vector3(0.05, 0.106, 0.15), black, 0.0)
	k.at()
	k.cylinder(0.15, -0.07, 0.09, gun, 16, 0.02)
	k.cylinder(0.07, 0.09, 0.125, trim, 6, 0.01)
	for i in 6:
		var d := Vector2.from_angle(TAU * i / 6) * 0.11
		k.bolt(Vector3(d.x, 0.09, d.y), Vector3.UP, steel, 0.018, 0.014)
	return [body, k]


static func _reactor() -> Array[Kit]:
	var k := Kit.new(&"Body")
	k.box(Vector3(0, -0.225, 0), Vector3(0.48, 0.046, 0.48), dark, 0.014)
	k.lathe(_v2([0.2, -0.205, 0.215, -0.19, 0.215, -0.13, 0.19, -0.11]), 18, paint)
	k.lathe(_v2([0.135, -0.13, 0.15, -0.09, 0.15, 0.09, 0.135, 0.13]), 18, green_glow, true)
	k.lathe(_v2([0.19, 0.11, 0.215, 0.13, 0.215, 0.18, 0.18, 0.22, 0.09, 0.225, 0.08, 0.245, 0, 0.245]), 18, paint)
	k.lathe(_v2([0.135, -0.112, 0.19, -0.112]), 18, dark)
	k.lathe(_v2([0.19, 0.112, 0.135, 0.112]), 18, dark)
	for i in 6:
		var d := Vector2.from_angle(TAU * i / 6)
		k.at(Vector3(d.x * 0.175, 0, d.y * 0.175))
		k.cylinder(0.018, -0.12, 0.12, steel, 6, 0.0)
	k.at()
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(s * 0.2, -0.02, s * 0.2), Vector3(0.05, 0.38, 0.05), trim, 0.01)
		k.hose([Vector3(s * 0.2, 0.15, -s * 0.14), Vector3(s * 0.225, 0.0, -s * 0.18), Vector3(s * 0.2, -0.19, -s * 0.17)], 0.018, copper, 6, 6)
	return [k]
