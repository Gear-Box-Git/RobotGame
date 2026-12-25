extends TestCase

const P := RobotBlueprint.Placement
const NAMES: Array[String] = ["Zz Test One", "Zz Test Two", "Zz Copy", "zz test one"]


func _exit_tree() -> void:
	for robot_name in NAMES:
		Garage.remove(robot_name)


func _side(x: int, spin := 0) -> int:
	return RobotBlueprint.rot_from_normal(Vector3i(x, 0, 0), spin)


## Core with wheels, everything legal.
func _car() -> BuilderModel:
	var model := BuilderModel.new()
	for z: int in [-1, 0, 1]:
		if z != 0:
			model.place(P.new(&"block", Vector3i(0, 2, z)))
	for z: int in [-1, 1]:
		model.place(P.new(&"wheel_small", Vector3i(1, 2, z), _side(1)))
	return model


func test_mirrored_orientation_is_a_reflection() -> void:
	for rot in 24:
		var twin := BuilderModel.mirror_rot(rot)
		check_eq(BuilderModel.mirror_rot(twin), rot, "twice is the same")
		var a := RobotBlueprint.orientation_basis(rot)
		var b := RobotBlueprint.orientation_basis(twin)
		for point: Vector3 in [Vector3(0.3, 0, 0), Vector3(0, 0.7, 0), Vector3(0, 0, -1), Vector3(1, 2, 3)]:
			var expected := (a * point) * Vector3(-1, 1, 1)
			var seen := b * (point * Vector3(-1, 1, 1))
			check(expected.is_equal_approx(seen), "rot %d" % rot)


func test_mirrored_cells_match_for_every_part() -> void:
	for def in PartCatalog.all():
		for rot in 24:
			var part := P.new(def.id, Vector3i(3, 2, -1), rot)
			var cells := part.world_cells()
			var twin := BuilderModel.mirrored(part).world_cells()
			check_eq(twin.size(), cells.size())
			for cell in cells:
				check(twin.has(cell * Vector3i(-1, 1, 1)), "%s rot %d" % [def.id, rot])


func test_mirror_places_both_sides_but_one_on_the_centre() -> void:
	var model := BuilderModel.new()
	check_eq(model.place(P.new(&"wheel_small", Vector3i(1, 2, 0), _side(1, 1))), "")
	check_eq(model.bp.parts.size(), 3)
	check_eq(model.bp.parts[2].cell, Vector3i(-1, 2, 0))
	check_eq(model.bp.parts[2].rot >> 2, 3, "outward on the other side")
	check_eq(model.place(P.new(&"block", Vector3i(0, 3, 0))), "")
	check_eq(model.bp.parts.size(), 4, "centre line")
	model.mirror = false
	model.place(P.new(&"block", Vector3i(1, 3, 0)))
	check_eq(model.bp.parts.size(), 5, "mirror off")
	check(model.bp.validate().is_empty(), "legal")


func test_mirror_when_the_other_side_is_blocked() -> void:
	var model := BuilderModel.new()
	model.mirror = false
	model.place(P.new(&"block", Vector3i(-1, 2, 0)))
	model.mirror = true
	var plan := model.plan(P.new(&"block", Vector3i(1, 2, 0)))
	check_eq(plan.error, "")
	check(plan.twin == null and plan.note != "", "falls back to one side")
	model = BuilderModel.new()
	model.place(P.new(&"block", Vector3i(0, 3, 0)))
	model.place(P.new(&"block", Vector3i(1, 3, 0)))
	check_eq(model.place(P.new(&"beam", Vector3i(1, 4, 0), 1)), "Overlaps its own mirror copy")


func test_mirror_needs_budget_for_two() -> void:
	var model := BuilderModel.new()
	model.mirror = false
	var y := 3
	for z in range(-5, 6):
		if z == 0:
			continue
		model.bp.parts.append(P.new(&"cannon" if model.bp.total_cost() <= 720 else &"block", Vector3i(0, y, z)))
	model.mirror = true
	while model.bp.total_cost() + 240 <= RobotBlueprint.BUDGET:
		model.bp.parts.append(P.new(&"battery", Vector3i(4, 6, model.bp.parts.size() - 12)))
	check_eq(model.plan(P.new(&"cannon", Vector3i(1, 2, 0), _side(1))).error, "Not enough budget for both sides")


func test_snap_follows_faces() -> void:
	var hit := BuilderModel.Hit.new()
	hit.cell = Vector3i(0, 2, 0)
	hit.normal = Vector3i.RIGHT
	var wheel := BuilderModel.snap(&"wheel_small", hit, 2)
	check_eq(wheel.cell, Vector3i(1, 2, 0))
	check_eq(wheel.rot, _side(1, 2))
	var beam := BuilderModel.snap(&"beam", hit, 1)
	check_eq(beam.cell, Vector3i(2, 2, 0), "slides out when it points at the face")
	check_eq(BuilderModel.snap(&"beam", hit, 0).cell, Vector3i(1, 2, 0))
	hit.normal = Vector3i.FORWARD
	check_eq(BuilderModel.snap(&"beam", hit, 0).cell, Vector3i(0, 2, -2), "a beam points out of the nose")
	var bp := RobotBlueprint.create_default()
	for normal in RobotBlueprint.NORMALS:
		hit.normal = normal
		for def in PartCatalog.all():
			if def.category == PartDef.Category.CORE:
				continue
			for spin in 4:
				var error := bp.placement_error(BuilderModel.snap(def.id, hit, spin))
				check(error == "" or error == "Outside the build area", "%s on %s: %s" % [def.id, normal, error])


func test_raycast_finds_the_nearest_face() -> void:
	var model := _car()
	var hit := model.raycast(Vector3(5, 1, 0), Vector3.LEFT)
	check_eq(hit.cell, Vector3i(0, 2, 0))
	check_eq(hit.normal, Vector3i.RIGHT)
	hit = model.raycast(Vector3(5, 1.05, -0.55), Vector3.LEFT)
	check_eq(model.bp.parts[hit.index].id, &"wheel_small")
	hit = model.raycast(Vector3(0.1, 9, 0.1), Vector3.DOWN)
	check_eq(hit.normal, Vector3i.UP)
	check(model.raycast(Vector3(0, 9, 0), Vector3.UP) == null, "behind")
	check(model.raycast(Vector3(3, 9, 0), Vector3.DOWN) == null, "miss")


func test_erase_undo_redo() -> void:
	var model := _car()
	var before := model.bp.to_dict()
	check_eq(model.bp.parts.size(), 7)
	check_eq(model.erase(0), "The core cannot be removed")
	check_eq(model.erase(3), "")
	check_eq(model.bp.parts.size(), 5, "twin goes too")
	var after := model.bp.to_dict()
	check(model.undo(), "undo")
	check_eq(model.bp.to_dict(), before)
	check(model.redo(), "redo")
	check_eq(model.bp.to_dict(), after)
	model.undo()
	model.paint(0, 2)
	check(not model.can_redo(), "a new edit drops the redo steps")
	while model.undo():
		pass
	check_eq(model.bp.parts.size(), 1, "back to the start")
	check(not model.is_dirty(), "undoing everything leaves nothing to save")


func test_erasing_a_link_leaves_loose_parts() -> void:
	var model := _car()
	model.erase(1)
	check_eq(model.loose_parts().size(), 2)
	check(not BuilderStats.of(model.bp).is_usable(), "refused")
	model.undo()
	check(BuilderStats.of(model.bp).is_usable(), "fine again")


func test_moving() -> void:
	var model := _car()
	var before := model.bp.to_dict()
	model.paint(3, 2)
	var painted := model.bp.to_dict()
	model.pick_up(3)
	check_eq(model.bp.parts.size(), 5)
	check(model.held_twin != null, "holds both")
	model.cancel_hold()
	check_eq(model.bp.to_dict(), painted, "cancel puts them back")
	model.pick_up(3)
	check(model.place(P.new(&"wheel_small", Vector3i(1, 5, 0), _side(1))) != "", "nothing there")
	check(model.held != null, "stays in the hand")
	check_eq(model.place(P.new(&"wheel_small", Vector3i(1, 2, 0), _side(1), model.held.paint)), "")
	check_eq(model.bp.parts.size(), 7)
	check_eq(model.bp.parts[6].paint, 2)
	model.undo()
	check_eq(model.bp.to_dict(), painted, "one undo step")
	model.pick_up(3)
	model.drop_held()
	check_eq(model.bp.parts.size(), 5)
	model.undo()
	model.undo()
	check_eq(model.bp.to_dict(), before)


func test_moving_one_side_only() -> void:
	var model := _car()
	model.mirror = false
	model.pick_up(3)
	model.mirror = true
	model.place(P.new(&"wheel_small", Vector3i(1, 2, 0), _side(1)))
	check_eq(model.bp.parts.size(), 7, "moving never makes copies")


func test_core_can_move_but_not_leave() -> void:
	var model := BuilderModel.new()
	model.pick_up(0)
	check(model.loose_parts().is_empty(), "no red without a core")
	check_eq(model.drop_held(), "The core cannot be removed")
	check_eq(model.bp.parts.size(), 1)
	model.pick_up(0)
	check_eq(model.place(P.new(&"core", Vector3i(1, 3, 0))), "")
	check_eq(model.bp.parts.size(), 1)


func test_colours() -> void:
	var model := _car()
	var original := model.bp.colors[0]
	model.set_color(0, Color.RED)
	model.set_color(0, Color.BLUE)
	model.end_drag()
	model.set_color(0, Color.GREEN)
	model.undo()
	check_eq(model.bp.colors[0], Color.BLUE)
	model.undo()
	check(model.bp.colors[0].is_equal_approx(original), "a drag is one step")
	check(model.paint(3, 2), "paints")
	check_eq(model.bp.parts[4].paint, 2, "twin too")
	check(not model.paint(3, 2), "already that colour")


func test_shift_stays_inside() -> void:
	var model := _car()
	check_eq(model.shift(Vector3i.DOWN), "")
	check_eq(model.bp.parts[0].cell, Vector3i(0, 1, 0))
	model.shift(Vector3i.DOWN)
	check(model.shift(Vector3i.DOWN) != "", "floor")
	check_eq(model.bp.parts[0].cell, Vector3i.ZERO)


func test_saving_and_names() -> void:
	DirAccess.make_dir_recursive_absolute(Garage.DIR)
	var preset := Presets.all()[0]
	var model := BuilderModel.new()
	model.open(preset)
	check(not model.is_dirty(), "clean")
	var unique := BuilderModel.unique_name(preset.name)
	check_eq(model.save(preset.name), OK)
	check_eq(model.bp.name, unique, "presets are never overwritten")
	Garage.remove(unique)
	model.open(preset)
	check_eq(model.save("Zz Test One", true), OK)
	check(not model.is_dirty(), "saved")
	model.save("Zz Test Two", true)
	check(Garage.find("Zz Test One") == null, "renamed")
	check(Garage.find("Zz Test Two") != null, "new name")
	model.save("Zz Copy")
	check(Garage.find("Zz Test Two") != null, "save as keeps the original")
	check_eq(BuilderModel.existing_save("zz COPY"), "Zz Copy")


func test_warnings() -> void:
	var texts := func(model: BuilderModel) -> String:
		return "\n".join(BuilderStats.of(model.bp).notes.map(func(n: BuilderStats.Note) -> String: return n.text))
	var model := BuilderModel.new()
	check(texts.call(model).contains("No wheels"), "no wheels")
	check(texts.call(model).contains("No weapon"), "no weapon")
	model = _car()
	check(not texts.call(model).contains("wheels"), texts.call(model))
	check_eq(BuilderStats.of(model.bp).capacity, 640.0)
	for z: int in [2, 3, 4]:
		model.place(P.new(&"armor_block", Vector3i(0, 2, z)))
		model.place(P.new(&"armor_block", Vector3i(1, 2, z)))
	check(texts.call(model).contains("Tail-heavy"), texts.call(model))
	for part in model.bp.parts:
		part.cell.z *= -1
	check(texts.call(model).contains("Nose-heavy"), "nose")
	model = BuilderModel.new()
	model.place(P.new(&"wheel_small", Vector3i(0, 3, 0)))
	check(texts.call(model).contains("reach the ground"), "wheel on the roof")


func test_every_part_can_be_described() -> void:
	for def in PartCatalog.all():
		var pairs := BuilderStats.describe(def)
		check(pairs.size() >= 2 and pairs.size() <= 10, "%s has %d" % [def.id, pairs.size()])


func test_screen_runs() -> void:
	var before: String = Settings.value("robot")
	DirAccess.remove_absolute("user://test_draft.json")
	var script: GDScript = load("res://scripts/builder/builder.gd")
	script.set(&"draft_path", "user://test_draft.json")
	App.args = {}
	var scene: Node3D = (load("res://scenes/builder.tscn") as PackedScene).instantiate()
	add_child(scene)
	await get_tree().process_frame
	var model: BuilderModel = scene.model
	model.open(RobotBlueprint.create_default())
	scene.choose_part(&"block")
	model.place(P.new(&"block", Vector3i(1, 2, 0)))
	model.place(P.new(&"block", Vector3i(2, 2, 0)))
	await get_tree().process_frame
	model.erase(1)
	await get_tree().process_frame
	check_eq(model.bp.parts.size(), 3)
	scene.ui.command.emit(&"load")
	check(scene.ui.has_modal(), "list opens")
	scene.ui.close_modal()
	scene.ui.command.emit(&"back")
	check(scene.ui.has_modal(), "asks before leaving")
	scene.free()
	check(FileAccess.file_exists("user://test_draft.json"), "unsaved work is kept")
	scene = (load("res://scenes/builder.tscn") as PackedScene).instantiate()
	add_child(scene)
	check_eq((scene.model as BuilderModel).bp.parts.size(), 3, "and comes back")
	check((scene.model as BuilderModel).is_dirty(), "still unsaved")
	scene.set(&"_abandoned", true)
	scene.free()
	check(not FileAccess.file_exists("user://test_draft.json"), "gone")
	Settings.put("robot", before)
