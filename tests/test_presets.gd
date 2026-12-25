extends TestCase

const FORWARD := Vector3.FORWARD
const CONTACT: Array[StringName] = [&"saw", &"drum", &"hammer", &"flipper", &"ram"]


func test_eleven_distinct_robots_with_the_starter_first() -> void:
	var presets := Presets.all()
	check_eq(presets.size(), 11, "count")
	check_eq(presets[0].name, "Starter")
	var names: Dictionary[String, bool] = {}
	var weapons: Dictionary[StringName, bool] = {}
	for bp in presets:
		check(not names.has(bp.name), "%s repeats" % bp.name)
		names[bp.name] = true
		check_eq(bp.name, RobotBlueprint.clean_name(bp.name))
		for part in bp.parts:
			weapons[part.id] = true
	for def in PartCatalog.by_category(PartDef.Category.WEAPON):
		check(weapons.has(def.id), "%s is never used" % def.id)


func test_legal_and_within_budget() -> void:
	for bp in Presets.all():
		check_eq(bp.validate(), PackedStringArray(), bp.name)
		var cost := bp.total_cost()
		if bp.name == "Starter":
			check(cost < 600, "the starter should be cheap, costs %d" % cost)
		else:
			check(cost >= 600 and cost <= RobotBlueprint.BUDGET, "%s costs %d" % [bp.name, cost])


func test_symmetry() -> void:
	for bp in Presets.all():
		var seen: Dictionary[String, bool] = {}
		for part in bp.parts:
			seen[_key(part)] = true
		for part in bp.parts:
			check(seen.has(_key(Presets.mirrored(part))), "%s: no mirror image of %s" % [bp.name, _key(part)])


## Compares what the part looks like, not its spin: middle parts must mirror onto themselves.
func _key(part: RobotBlueprint.Placement) -> String:
	return "%s %s %d %d" % [part.id, part.cell, part.rot, part.paint]


func test_mirrored_reflects_the_orientation() -> void:
	for rot in 24:
		var part := RobotBlueprint.Placement.new(&"saw", Vector3i(2, 1, 0), rot)
		var a := RobotBlueprint.orientation_basis(rot)
		var b := RobotBlueprint.orientation_basis(Presets.mirrored(part).rot)
		var flip := Vector3(-1, 1, 1)
		check((a.y * flip).is_equal_approx(b.y) and (a.z * flip).is_equal_approx(b.z), "rot %d" % rot)


func test_balance_and_drive() -> void:
	for bp in Presets.all():
		var com := Vector3.ZERO
		var feet: Array[Vector3] = []
		var load := 0.0
		var lowest_foot := INF
		var lowest_body := INF
		for part in bp.parts:
			var xform := part.transform()
			var def := part.def()
			var box := xform * def.local_aabb()
			com += box.get_center() * def.mass
			if def.category == PartDef.Category.MOBILITY and def.kind() != &"thruster":
				var pos := xform.origin
				load += def.stats.load
				if def.kind() == &"hover":
					check(xform.basis.y.is_equal_approx(Vector3.DOWN), "%s: a hover pad must face the ground" % bp.name)
					lowest_foot = minf(lowest_foot, pos.y - def.stats.height)
				else:
					check(xform.basis.y.is_equal_approx(Vector3(signf(pos.x), 0, 0)), "%s: an axle points inward" % bp.name)
					check(xform.basis.z.is_equal_approx(Vector3.BACK), "%s: a wheel is turned" % bp.name)
					lowest_foot = minf(lowest_foot, pos.y - def.stats.radius)
				if def.kind() == &"track":
					feet.append(pos + Vector3(0, 0, -1))
					feet.append(pos + Vector3(0, 0, 1))
				else:
					feet.append(pos)
			else:
				lowest_body = minf(lowest_body, box.position.y)
				# Upright discs and drums are rounder than the cells they fill.
				if def.id == &"drum" or (def.kind() == &"saw" and absf(xform.basis.y.y) < 0.5):
					lowest_body = minf(lowest_body, xform.origin.y - def.stats.radius)
		com /= bp.total_mass()
		var base := AABB(feet[0], Vector3.ZERO)
		for foot in feet:
			base = base.expand(foot)
		check(load >= bp.total_mass() * 1.2, "%s: load %d for %d kg" % [bp.name, load, bp.total_mass()])
		check(lowest_body - lowest_foot > 0.04, "%s: clearance %.2f" % [bp.name, lowest_body - lowest_foot])
		check(absf(com.x) < 0.01, "%s: leans sideways %.2f" % [bp.name, com.x])
		var margin := base.size.z * 0.2
		check(com.z > base.position.z + margin and com.z < base.end.z - margin,
			"%s: centre of mass z %.2f outside %.2f..%.2f" % [bp.name, com.z, base.position.z, base.end.z])
		check(com.y - lowest_foot < base.size.x * 0.65, "%s: too tall, %.2f over a %.2f base" % [bp.name, com.y - lowest_foot, base.size.x])


func test_weapons_face_forward_with_a_clear_path() -> void:
	for bp in Presets.all():
		var cells := bp.occupancy()
		var front := 99
		for part in bp.parts:
			if part.def().kind() != &"ram":
				for cell in part.world_cells():
					front = mini(front, cell.z)
		for i in bp.parts.size():
			var part := bp.parts[i]
			var def := part.def()
			if def.category != PartDef.Category.WEAPON:
				continue
			var basis := RobotBlueprint.orientation_basis(part.rot)
			if CONTACT.has(def.kind()):
				if def.kind() in [&"hammer", &"flipper"]:
					check((-basis.z).is_equal_approx(FORWARD) and basis.y.is_equal_approx(Vector3.UP), "%s: %s is turned" % [bp.name, part.id])
				if def.id in [&"drum", &"spike"]:
					check(basis.y.is_equal_approx(FORWARD), "%s: %s should point ahead" % [bp.name, part.id])
				if def.kind() != &"hammer":
					check(part.cell.z <= front + 2, "%s: %s is too far back" % [bp.name, part.id])
				continue
			if def.kind() == &"arc":
				continue # Finds its own way to the enemy.
			check((-basis.z).is_equal_approx(FORWARD) and basis.y.is_equal_approx(Vector3.UP), "%s: %s is turned" % [bp.name, part.id])
			for z in range(RobotBlueprint.BOUNDS_MIN.z, part.cell.z):
				check(not cells.has(Vector3i(part.cell.x, part.cell.y, z)), "%s: %s at %s is blocked" % [bp.name, part.id, part.cell])


func test_boosters_push_forward() -> void:
	for bp in Presets.all():
		for part in bp.parts:
			if part.def().kind() == &"thruster":
				check(part.transform().basis.y.is_equal_approx(Vector3.BACK), "%s: a thruster is turned" % bp.name)


func test_callers_get_their_own_copy() -> void:
	Presets.all()[0].parts.clear()
	check(Presets.all()[0].parts.size() > 5, "presets are shared")
