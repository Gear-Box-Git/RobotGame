extends TestCase

func test_orientations_are_distinct_and_follow_the_normal() -> void:
	var seen: Array[Basis] = []
	for rot in 24:
		var basis := RobotBlueprint.orientation_basis(rot)
		check(basis.is_equal_approx(basis.orthonormalized()) and basis.determinant() > 0.99, "rot %d is a rotation" % rot)
		check((basis * Vector3.UP).is_equal_approx(Vector3(RobotBlueprint.NORMALS[rot >> 2])), "rot %d normal" % rot)
		for other in seen:
			check(not basis.is_equal_approx(other), "rot %d repeats" % rot)
		seen.append(basis)


func test_presets_are_legal() -> void:
	for bp in Presets.all():
		check_eq(bp.validate(), PackedStringArray(), bp.name)


func test_round_trip_through_json() -> void:
	var bp := Presets.all()[0]
	var copy := RobotBlueprint.from_dict(JSON.parse_string(JSON.stringify(bp.to_dict())))
	check_eq(copy.to_dict(), bp.to_dict())


func test_bad_data_is_rejected() -> void:
	for bad: Variant in [null, 3, {}, {parts = 1}, {parts = [["core", 0, 0]]}, {parts = [["nope", 0, 0, 0, 0, 0]]},
			{parts = [["core", 0, 0, 0, 99, 0]]}, {parts = [["core", NAN, 0, 0, 0, 0]]}]:
		check(RobotBlueprint.from_dict(bad) == null, "accepted %s" % [bad])


func test_placement_rules() -> void:
	var bp := RobotBlueprint.create_default()
	var P := RobotBlueprint.Placement
	check_eq(bp.placement_error(P.new(&"block", Vector3i(0, 3, 0))), "")
	check_eq(bp.placement_error(P.new(&"block", Vector3i(0, 2, 0))), "Space is taken")
	check_eq(bp.placement_error(P.new(&"block", Vector3i(2, 2, 0))), "Needs a surface to attach to")
	check_eq(bp.placement_error(P.new(&"core", Vector3i(0, 3, 0))), "Only one core allowed")
	var side := RobotBlueprint.rot_from_normal(Vector3i(1, 0, 0), 0)
	check_eq(bp.placement_error(P.new(&"wheel_small", Vector3i(1, 2, 0), side)), "")
	check_eq(bp.placement_error(P.new(&"wheel_small", Vector3i(1, 2, 0), 0)), "Needs a surface to attach to")


func test_losing_a_link_disconnects_what_hangs_from_it() -> void:
	var bp := RobotBlueprint.create_default()
	for y in [3, 4]:
		bp.parts.append(RobotBlueprint.Placement.new(&"block", Vector3i(0, y, 0)))
	check_eq(bp.connected_to_core().size(), 3)
	check_eq(bp.connected_to_core(PackedByteArray([1, 0, 1])), PackedInt32Array([0]))
