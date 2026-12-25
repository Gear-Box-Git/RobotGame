class_name RobotBlueprint
extends RefCounted
## A robot design: plain data shared by the builder, saves, network and simulation.
## Data from files or the network must go through from_dict(), which rejects bad input.

const CELL := 0.5
const BOUNDS_MIN := Vector3i(-4, 0, -5)
const BOUNDS_MAX := Vector3i(4, 6, 5)
const MAX_PARTS := 90
const BUDGET := 1000
const NAME_LENGTH := 24
const VERSION := 1

## Mount normals. Orientation = normal index * 4 + spin.
const NORMALS: Array[Vector3i] = [
	Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(1, 0, 0),
	Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1),
]


class Placement:
	extends RefCounted
	var id: StringName
	var cell: Vector3i
	## 0..23, see orientation_basis().
	var rot: int
	## 0 primary, 1 secondary, 2 accent.
	var paint: int

	func _init(p_id: StringName = &"", p_cell := Vector3i.ZERO, p_rot := 0, p_paint := 0) -> void:
		id = p_id
		cell = p_cell
		rot = p_rot
		paint = p_paint

	func def() -> PartDef:
		return PartCatalog.get_def(id)

	## Robot-space transform of the part's origin cell centre.
	func transform() -> Transform3D:
		return Transform3D(RobotBlueprint.orientation_basis(rot), Vector3(cell) * RobotBlueprint.CELL)

	func world_cells() -> Array[Vector3i]:
		var basis := RobotBlueprint.orientation_basis(rot)
		var out: Array[Vector3i] = []
		for local in def().cells:
			out.append(cell + Vector3i((basis * Vector3(local)).round()))
		return out


var name := "New Robot"
var colors: Array[Color] = [Color("d9472b"), Color("2b2f36"), Color("f2b632")]
var parts: Array[Placement] = []


## A new design holding just the core.
static func create_default() -> RobotBlueprint:
	var bp := RobotBlueprint.new()
	bp.parts.append(Placement.new(&"core", Vector3i(0, 2, 0)))
	return bp


## Local +Y points along the mount normal, away from the surface it sits on.
## Local -Z is the part's forward. Spin turns it in quarter turns around the normal.
static func orientation_basis(rot: int) -> Basis:
	var normal := Vector3(NORMALS[(rot >> 2) % 6])
	var forward := Vector3.UP if absf(normal.z) > 0.5 else Vector3.FORWARD
	var z := -forward
	var basis := Basis(normal.cross(z), normal, z)
	return Basis(normal, (rot & 3) * PI / 2.0) * basis


static func rot_from_normal(normal: Vector3i, spin: int) -> int:
	return maxi(NORMALS.find(normal), 0) * 4 + posmod(spin, 4)


static func in_bounds(cell: Vector3i) -> bool:
	return cell == cell.clamp(BOUNDS_MIN, BOUNDS_MAX)


func occupancy() -> Dictionary[Vector3i, int]:
	var out: Dictionary[Vector3i, int] = {}
	for i in parts.size():
		for cell in parts[i].world_cells():
			out[cell] = i
	return out


## Part indices joined to each part. A joint needs both touching faces to accept it.
func neighbours() -> Array[PackedInt32Array]:
	var cells := occupancy()
	var out: Array[PackedInt32Array] = []
	for i in parts.size():
		var links := PackedInt32Array()
		for cell in parts[i].world_cells():
			for normal in NORMALS:
				var other: int = cells.get(cell + normal, -1)
				if other >= 0 and other != i and not links.has(other) \
						and _face_joins(i, cell, normal) and _face_joins(other, cell + normal, -normal):
					links.append(other)
		out.append(links)
	return out


func _face_joins(index: int, cell: Vector3i, direction: Vector3i) -> bool:
	var part := parts[index]
	return part.def().all_faces or (cell == part.cell and direction == -NORMALS[(part.rot >> 2) % 6])


## Indices still joined to the core when only parts with alive[i] != 0 remain.
## Pass an empty array to treat every part as alive.
func connected_to_core(alive := PackedByteArray(), links: Array[PackedInt32Array] = []) -> PackedInt32Array:
	var core := core_index()
	var out := PackedInt32Array()
	if core < 0 or (not alive.is_empty() and alive[core] == 0):
		return out
	if links.is_empty():
		links = neighbours()
	var seen := PackedByteArray()
	seen.resize(parts.size())
	seen[core] = 1
	out.append(core)
	var head := 0
	while head < out.size():
		for other in links[out[head]]:
			if seen[other] == 0 and (alive.is_empty() or alive[other] != 0):
				seen[other] = 1
				out.append(other)
		head += 1
	return out


func core_index() -> int:
	for i in parts.size():
		if parts[i].id == &"core":
			return i
	return -1


## "" when the part fits, otherwise a message for the player.
func placement_error(part: Placement) -> String:
	if part.def() == null:
		return "Unknown part"
	if part.id == &"core" and core_index() >= 0:
		return "Only one core allowed"
	if parts.size() >= MAX_PARTS:
		return "Part limit reached"
	if total_cost() + part.def().cost > BUDGET:
		return "Not enough budget"
	var cells := occupancy()
	for cell in part.world_cells():
		if not in_bounds(cell):
			return "Outside the build area"
		if cells.has(cell):
			return "Space is taken"
	parts.append(part)
	var joined := not neighbours()[parts.size() - 1].is_empty()
	parts.pop_back()
	return "" if joined or parts.is_empty() else "Needs a surface to attach to"


## Every reason the design cannot fight. Empty means it is legal.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	var cores := 0
	var seen: Dictionary[Vector3i, bool] = {}
	var overlap := false
	var outside := false
	for part in parts:
		if part.def() == null:
			return PackedStringArray(["Unknown part %s" % part.id])
		cores += int(part.id == &"core")
		for cell in part.world_cells():
			overlap = overlap or seen.has(cell)
			outside = outside or not in_bounds(cell)
			seen[cell] = true
	if cores != 1:
		errors.append("Needs exactly one core")
	if overlap:
		errors.append("Parts overlap")
	if outside:
		errors.append("Parts are outside the build area")
	if parts.size() > MAX_PARTS:
		errors.append("Too many parts")
	if total_cost() > BUDGET:
		errors.append("Over budget")
	if errors.is_empty() and connected_to_core().size() != parts.size():
		errors.append("Some parts are not attached")
	return errors


func total_cost() -> int:
	var sum := 0
	for part in parts:
		sum += part.def().cost
	return sum


func total_mass() -> float:
	var sum := 0.0
	for part in parts:
		sum += part.def().mass
	return sum


func duplicate_blueprint() -> RobotBlueprint:
	return from_dict(to_dict())


func to_dict() -> Dictionary:
	var list: Array = []
	for part in parts:
		list.append([String(part.id), part.cell.x, part.cell.y, part.cell.z, part.rot, part.paint])
	return {
		"version": VERSION,
		"name": name,
		"colors": colors.map(func(c: Color) -> String: return c.to_html(false)),
		"parts": list,
	}


## Returns null when the data is malformed. Legal designs also pass validate().
static func from_dict(data: Variant) -> RobotBlueprint:
	if not data is Dictionary or not (data as Dictionary).get("parts") is Array:
		return null
	var bp := RobotBlueprint.new()
	if data.get("name") is String:
		bp.name = clean_name(data["name"])
	if data.get("colors") is Array:
		for i in mini(3, (data["colors"] as Array).size()):
			var html: Variant = data["colors"][i]
			if html is String and Color.html_is_valid(html):
				bp.colors[i] = Color.html(html)
				bp.colors[i].a = 1.0
	var list: Array = data["parts"]
	if list.size() > MAX_PARTS:
		return null
	for entry: Variant in list:
		if not entry is Array or (entry as Array).size() != 6 or not entry[0] is String:
			return null
		for i in range(1, 6):
			if not (entry[i] is int or entry[i] is float) or not absf(entry[i]) <= 100.0:
				return null
		if not PartCatalog.has(StringName(entry[0])):
			return null
		var rot := int(entry[4])
		if rot < 0 or rot > 23:
			return null
		bp.parts.append(Placement.new(StringName(entry[0]),
			Vector3i(int(entry[1]), int(entry[2]), int(entry[3])), rot, clampi(int(entry[5]), 0, 2)))
	return bp


static func clean_name(raw: String) -> String:
	var text := raw.strip_edges().strip_escapes().left(NAME_LENGTH)
	return text if text != "" else "Unnamed"
