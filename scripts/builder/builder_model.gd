class_name BuilderModel
extends RefCounted
## Everything the builder does to a design, without any scene: mirrored edits, picking up
## parts, undo history and whether there is something to save.

## Parts or colours changed.
signal changed

const P := RobotBlueprint.Placement
const HISTORY := 200


## Where a part would go, with its mirror copy when there is one.
class Plan:
	extends RefCounted
	var main: RobotBlueprint.Placement
	var twin: RobotBlueprint.Placement
	## Not empty: nothing can be placed.
	var error := ""
	## Not empty: `main` fits but the mirror copy does not, so only `main` is placed.
	var note := ""


## A cell face under the cursor.
class Hit:
	extends RefCounted
	var index := -1
	var cell := Vector3i.ZERO
	var normal := Vector3i.UP
	var distance := INF


static var _mirror_rot := PackedInt32Array()

var bp := RobotBlueprint.create_default()
var mirror := true
## Parts in the hand after pick_up(). Null when nothing is held.
var held: RobotBlueprint.Placement
var held_twin: RobotBlueprint.Placement
## Name of the file this design lives in, "" when it was never saved.
var saved_name := ""

var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _before_hold: Dictionary = {}
var _clean: Dictionary = {}
## Consecutive edits with the same tag, such as dragging in a colour picker, are one undo step.
var _last_tag := ""


func _init() -> void:
	_clean = bp.to_dict()


## Starts over with this design. `file_name` is the save it came from, "" for presets and new robots.
func open(design: RobotBlueprint, file_name := "") -> void:
	bp = design.duplicate_blueprint()
	saved_name = file_name
	held = null
	held_twin = null
	_undo.clear()
	_redo.clear()
	_last_tag = ""
	_clean = bp.to_dict()
	changed.emit()


## Opens work that was never saved, so it counts as changed from the start.
func open_draft(design: RobotBlueprint, file_name: String) -> void:
	open(design, file_name)
	_clean = {}


## The save was deleted while its design is still open.
func forget_file() -> void:
	saved_name = ""
	_clean = {}


func mark_saved() -> void:
	saved_name = bp.name
	_clean = bp.to_dict()


func is_dirty() -> bool:
	return held != null or bp.to_dict() != _clean


# --- Mirroring -------------------------------------------------------------------------------

## The orientation seen in a mirror across the X axis. Every part is symmetric left to right,
## so reflecting it and flipping its own X gives a proper rotation again.
static func mirror_rot(rot: int) -> int:
	if _mirror_rot.is_empty():
		for i in 24:
			var basis := RobotBlueprint.orientation_basis(i)
			var up := basis.y * Vector3(-1, 1, 1)
			var back := basis.z * Vector3(-1, 1, 1)
			for j in 24:
				var other := RobotBlueprint.orientation_basis(j)
				if other.y.is_equal_approx(up) and other.z.is_equal_approx(back):
					_mirror_rot.append(j)
					break
	return _mirror_rot[rot]


static func mirrored(part: RobotBlueprint.Placement) -> RobotBlueprint.Placement:
	return P.new(part.id, part.cell * Vector3i(-1, 1, 1), mirror_rot(part.rot), part.paint)


## The part on the other side of the robot, or -1.
func twin_of(index: int) -> int:
	var part := bp.parts[index]
	if part.cell.x == 0:
		return -1
	for i in bp.parts.size():
		if bp.parts[i].id == part.id and bp.parts[i].cell == part.cell * Vector3i(-1, 1, 1):
			return i
	return -1


## The part itself and, in mirror mode, its twin. The core stands alone.
func group_of(index: int) -> PackedInt32Array:
	var out := PackedInt32Array([index])
	var twin := twin_of(index) if mirror else -1
	if twin >= 0:
		out.append(twin)
	return out


# --- Placing ---------------------------------------------------------------------------------

## Orientation and cell for putting a part against the face that was hit.
## Parts that join on every face keep `free_normal` as their up direction instead of leaning
## with the surface, and slide outward until they clear it.
static func snap(id: StringName, hit: Hit, spin: int, free_normal := Vector3i.UP) -> RobotBlueprint.Placement:
	var def := PartCatalog.get_def(id)
	if not def.all_faces:
		return P.new(id, hit.cell + hit.normal, RobotBlueprint.rot_from_normal(hit.normal, spin))
	var rot := RobotBlueprint.rot_from_normal(free_normal, spin)
	var basis := RobotBlueprint.orientation_basis(rot)
	var lowest := 0
	for local in def.cells:
		var offset := Vector3i((basis * Vector3(local)).round())
		var along := offset * hit.normal
		lowest = mini(lowest, along.x + along.y + along.z)
	return P.new(id, hit.cell + hit.normal * (1 - lowest), rot)


func plan(part: RobotBlueprint.Placement) -> Plan:
	var out := Plan.new()
	out.main = part
	out.error = bp.placement_error(part)
	var moving := held != null
	var wants_twin := held_twin != null if moving else mirror
	if not wants_twin or part.id == &"core" or part.cell.x == 0:
		return out
	var twin := mirrored(part)
	if moving:
		twin.paint = held_twin.paint
	out.twin = twin
	if out.error != "":
		return out
	var own := part.world_cells()
	for cell in twin.world_cells():
		if own.has(cell):
			out.error = "Overlaps its own mirror copy"
			return out
	if bp.total_cost() + part.def().cost * 2 > RobotBlueprint.BUDGET:
		out.error = "Not enough budget for both sides"
		return out
	if bp.parts.size() + 2 > RobotBlueprint.MAX_PARTS:
		out.error = "Part limit reached"
		return out
	bp.parts.append(part)
	var twin_error := bp.placement_error(twin)
	bp.parts.pop_back()
	if twin_error == "":
		return out
	if moving:
		out.error = "Other side: " + twin_error.to_lower()
	else:
		out.note = "One side only: " + twin_error.to_lower()
		out.twin = null
	return out


## Places the part, its mirror copy too if it fits. Returns the reason when nothing was placed.
func place(part: RobotBlueprint.Placement) -> String:
	var what := plan(part)
	if what.error != "":
		return what.error
	if held != null:
		_push(_before_hold)
		held = null
		held_twin = null
	else:
		_push(_state())
	bp.parts.append(what.main)
	if what.twin != null:
		bp.parts.append(what.twin)
	changed.emit()
	return ""


# --- Changing what is there ------------------------------------------------------------------

func erase(index: int) -> String:
	if bp.parts[index].id == &"core":
		return "The core cannot be removed"
	_push(_state())
	_remove(group_of(index))
	changed.emit()
	return ""


## Takes a part off the robot. Finish with place(), cancel_hold() or drop_held().
func pick_up(index: int) -> void:
	cancel_hold()
	_before_hold = _state()
	var group := group_of(index)
	held = bp.parts[group[0]]
	held_twin = bp.parts[group[1]] if group.size() > 1 else null
	_remove(group)
	changed.emit()


func cancel_hold() -> void:
	if held == null:
		return
	held = null
	held_twin = null
	_restore(_before_hold)


## Deletes what is held. The core goes back to where it was.
func drop_held() -> String:
	if held == null:
		return ""
	if held.id == &"core":
		cancel_hold()
		return "The core cannot be removed"
	_push(_before_hold)
	held = null
	held_twin = null
	changed.emit()
	return ""


## Returns false when the part already has that colour.
func paint(index: int, slot: int) -> bool:
	var group := group_of(index)
	var differs := false
	for i in group:
		differs = differs or bp.parts[i].paint != slot
	if not differs:
		return false
	_push(_state())
	for i in group:
		bp.parts[i] = P.new(bp.parts[i].id, bp.parts[i].cell, bp.parts[i].rot, slot)
	changed.emit()
	return true


func set_color(slot: int, color: Color) -> void:
	cancel_hold()
	color.a = 1.0
	if bp.colors[slot] == color:
		return
	_push(_state(), "color%d" % slot)
	bp.colors[slot] = color
	changed.emit()


func set_colors(colors: Array[Color]) -> void:
	cancel_hold()
	_push(_state())
	bp.colors = colors.duplicate()
	changed.emit()


## Ends a drag so that the next colour change is a new undo step.
func end_drag() -> void:
	_last_tag = ""


## Moves the whole robot inside the build area.
func shift(offset: Vector3i) -> String:
	for part in bp.parts:
		for cell in part.world_cells():
			if not RobotBlueprint.in_bounds(cell + offset):
				return "The robot is at the edge of the build area"
	_push(_state())
	for i in bp.parts.size():
		var part := bp.parts[i]
		bp.parts[i] = P.new(part.id, part.cell + offset, part.rot, part.paint)
	changed.emit()
	return ""


## Parts that no longer hang on the core.
func loose_parts() -> PackedInt32Array:
	var out := PackedInt32Array()
	if bp.core_index() < 0:
		return out
	var joined := bp.connected_to_core()
	for i in bp.parts.size():
		if not joined.has(i):
			out.append(i)
	return out


func _remove(indices: PackedInt32Array) -> void:
	indices = indices.duplicate()
	indices.sort()
	indices.reverse()
	for i in indices:
		bp.parts.remove_at(i)


# --- Undo ------------------------------------------------------------------------------------

func can_undo() -> bool:
	return held != null or not _undo.is_empty()


func can_redo() -> bool:
	return held == null and not _redo.is_empty()


## While a part is held this puts it back.
func undo() -> bool:
	if held != null:
		cancel_hold()
		return true
	if _undo.is_empty():
		return false
	_redo.append(_state())
	_restore(_undo.pop_back())
	return true


func redo() -> bool:
	if not can_redo():
		return false
	_undo.append(_state())
	_restore(_redo.pop_back())
	return true


func _state() -> Dictionary:
	return bp.to_dict()


func _push(state: Dictionary, tag := "") -> void:
	_redo.clear()
	if tag != "" and tag == _last_tag:
		return
	_last_tag = tag
	_undo.append(state)
	if _undo.size() > HISTORY:
		_undo.pop_front()


func _restore(state: Dictionary) -> void:
	_last_tag = ""
	var old := RobotBlueprint.from_dict(state)
	bp.parts = old.parts
	bp.colors = old.colors
	changed.emit()


# --- Pointing --------------------------------------------------------------------------------

## The nearest cell face along a ray in robot space. Null when it misses.
func raycast(from: Vector3, direction: Vector3) -> Hit:
	var best := Hit.new()
	for i in bp.parts.size():
		for cell in bp.parts[i].world_cells():
			_ray_cell(from, direction, cell, i, best)
	return best if best.index >= 0 else null


static func _ray_cell(from: Vector3, direction: Vector3, cell: Vector3i, index: int, best: Hit) -> void:
	var half := RobotBlueprint.CELL * 0.5
	var centre := Vector3(cell) * RobotBlueprint.CELL
	var enter := -INF
	var leave := INF
	var normal := Vector3i.ZERO
	for axis in 3:
		var offset := centre[axis] - from[axis]
		if absf(direction[axis]) < 1e-6:
			if absf(offset) > half:
				return
			continue
		var side := signf(direction[axis])
		var near := (offset - half * side) / direction[axis]
		if near > enter:
			enter = near
			normal = Vector3i.ZERO
			normal[axis] = -int(side)
		leave = minf(leave, (offset + half * side) / direction[axis])
	if enter > leave or enter < 0.0 or enter >= best.distance:
		return
	best.index = index
	best.cell = cell
	best.normal = normal
	best.distance = enter


# --- Names -----------------------------------------------------------------------------------

static func is_preset_name(robot_name: String) -> bool:
	return Presets.all().any(func(p: RobotBlueprint) -> bool: return p.name.to_lower() == robot_name.to_lower())


## The save that already uses this name. File names ignore case on Windows, so this does too.
static func existing_save(robot_name: String) -> String:
	for saved in Garage.list():
		if saved.name.to_lower() == robot_name.to_lower():
			return saved.name
	return ""


static func unique_name(base: String) -> String:
	var candidate := base
	var number := 2
	while is_preset_name(candidate) or existing_save(candidate) != "":
		var suffix := " %d" % number
		candidate = base.left(RobotBlueprint.NAME_LENGTH - suffix.length()).strip_edges() + suffix
		number += 1
	return candidate


## Writes the design. Presets are read-only, so their names are never used for a save.
## With `rename` the file it was loaded from goes away when the name differs.
func save(robot_name: String, rename := false) -> Error:
	cancel_hold()
	var target := RobotBlueprint.clean_name(robot_name)
	if is_preset_name(target):
		target = unique_name(target)
	var copy := bp.duplicate_blueprint()
	copy.name = target
	var clash := existing_save(target)
	# Same name in different case is the same file on Windows but not elsewhere.
	if clash != "" and clash != target:
		Garage.remove(clash)
	var error := Garage.save(copy)
	if error != OK:
		return error
	if rename and saved_name != "" and saved_name.to_lower() != target.to_lower():
		Garage.remove(saved_name)
	bp.name = target
	mark_saved()
	return OK
