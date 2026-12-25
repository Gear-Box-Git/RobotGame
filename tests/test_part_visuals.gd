extends TestCase

const COLORS: Array[Color] = [Color.RED, Color.DIM_GRAY, Color.GOLD]
const Models := preload("res://scripts/parts/models/part_models.gd")


func _make(id: StringName, paint := 0) -> Node3D:
	var node := PartVisuals.build(id, COLORS, paint)
	add_child(node)
	return node


func _meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	out.assign(node.find_children("*", "MeshInstance3D", true, false))
	return out


func _find(node: Node, piece: String) -> Node3D:
	return node.find_child(piece, true, false) as Node3D


## Bounds of every vertex, which is tighter than merging rotated boxes.
func _bounds(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for instance in _meshes(node):
		var at := node.global_transform.affine_inverse() * instance.global_transform
		var points: PackedVector3Array = instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for p in points:
			box = AABB(at * p, Vector3.ZERO) if first else box.expand(at * p)
			first = false
	return box


func test_every_part_has_its_own_cheap_model() -> void:
	for def in PartCatalog.all():
		check(not Models.pieces(def.id).is_empty(), "%s has no model" % def.id)
		var node := _make(def.id)
		var draws := _meshes(node)
		check(draws.size() >= 1 and draws.size() <= 3, "%s uses %d draws" % [def.id, draws.size()])
		for instance in draws:
			check_eq(instance.mesh.get_surface_count(), 1, "%s surfaces" % def.id)
		node.free()


func test_moving_pieces_exist_at_rest() -> void:
	for def in PartCatalog.all():
		var names: Array = []
		match def.kind():
			&"hitscan", &"projectile", &"cone": names = ["Yaw", "Pitch", "Muzzle"]
			&"wheel", &"track", &"saw", &"drum": names = ["Spin"]
			&"hammer", &"flipper": names = ["Arm"]
		var node := _make(def.id)
		for piece: String in names:
			var found := _find(node, piece)
			check(found != null, "%s lacks %s" % [def.id, piece])
			if found != null:
				check(found.rotation.is_zero_approx(), "%s %s is turned at rest" % [def.id, piece])
		if names.has("Muzzle"):
			check(_find(node, "Yaw").is_ancestor_of(_find(node, "Pitch")), "%s Pitch under Yaw" % def.id)
			check(_find(node, "Pitch").is_ancestor_of(_find(node, "Muzzle")), "%s Muzzle under Pitch" % def.id)
		node.free()


func test_models_keep_to_their_cells() -> void:
	# Extra room, as [low, high], for what is meant to stick out.
	var extra := {
		&"wheel_small": [Vector3(0.1, 0, 0.1), Vector3(0.1, 0, 0.1)],
		&"track": [Vector3(0.06, 0, 0.01), Vector3(0.06, 0, 0.01)],
		&"saw": [Vector3(0, 0.01, 0.31), Vector3(0, 0.62, 0.31)],
		&"drum": [Vector3(0, 0, 0.21), Vector3(0, 0.48, 0.21)],
		&"hammer": [Vector3(0, 0, 0), Vector3(0, 1.0, 1.6)],
		&"blade": [Vector3(0.22, 0, 0), Vector3(0.22, 0, 0)],
		&"flipper": [Vector3(0, 0.01, 1.0), Vector3.ZERO],
	}
	for def in PartCatalog.all():
		var node := _make(def.id)
		var low: Vector3 = Vector3.ZERO
		var high: Vector3 = Vector3.ZERO
		if extra.has(def.id):
			low = extra[def.id][0]
			high = extra[def.id][1]
		elif _find(node, "Muzzle") != null:
			low.z = 0.75
		var cells := def.local_aabb()
		var allowed := AABB(cells.position - low, cells.size + low + high).grow(0.002)
		check(allowed.encloses(_bounds(node)), "%s fills %s, allowed %s" % [def.id, _bounds(node), allowed])
		node.free()


func test_wheels_match_their_radius_and_hub() -> void:
	for id: StringName in [&"wheel_small", &"wheel_large"]:
		var node := _make(id)
		var spin := _find(node, "Spin") as MeshInstance3D
		check(spin.position.is_zero_approx(), "%s hub" % id)
		var widest := 0.0
		for p: Vector3 in spin.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			widest = maxf(widest, Vector2(p.x, p.z).length())
		check(absf(widest - float(PartCatalog.get_def(id).stats.radius)) < 0.005, "%s radius is %f" % [id, widest])
		node.free()


func test_strikes_go_the_right_way() -> void:
	var node := _make(&"hammer")
	_find(node, "Arm").rotation.x = PartVisuals.HAMMER_SWING
	var box := _bounds(node)
	check(box.position.z < -1.5, "hammer ends in front: %s" % box)
	node.free()
	node = _make(&"flipper")
	var before := _bounds(node).end.y
	_find(node, "Arm").rotation.x = PartVisuals.FLIPPER_SWING
	check(_bounds(node).end.y > before + 0.8, "flipper lifts")
	node.free()


func test_meshes_and_materials_are_shared() -> void:
	var a := _meshes(_make(&"cannon"))
	var b := _meshes(_make(&"cannon"))
	var c := _meshes(_make(&"cannon", 1))
	check(a[0].mesh == b[0].mesh and a[0].mesh == c[0].mesh, "mesh shared")
	check(a[0].get_surface_override_material(0) == b[0].get_surface_override_material(0), "material shared")
	check(a[0].get_surface_override_material(0) != c[0].get_surface_override_material(0), "paint differs")


func test_damage_swaps_shared_materials() -> void:
	var one := _make(&"machine_gun")
	var two := _make(&"machine_gun")
	var clean := _meshes(one)[0].get_surface_override_material(0)
	PartVisuals.set_damage(one, 1.0)
	check(_meshes(one)[0].get_surface_override_material(0) == clean, "intact stays clean")
	PartVisuals.set_damage(one, 0.3)
	PartVisuals.set_damage(two, 0.29)
	var hurt := _meshes(one)[0].get_surface_override_material(0)
	check(hurt != clean, "damage shows")
	for instance in _meshes(one) + _meshes(two):
		check(instance.get_surface_override_material(0) == hurt, "one material per level")
	PartVisuals.set_damage(one, 1.0)
	check(_meshes(one)[0].get_surface_override_material(0) == clean, "repair cleans")


func test_track_belt_follows_the_sprocket() -> void:
	var node := _make(&"track")
	await get_tree().process_frame
	var belt := _find(node, "Belt") as MeshInstance3D
	var before := belt.mesh
	var material := belt.get_surface_override_material(0)
	_find(node, "Spin").rotation.y = 0.3
	await get_tree().process_frame
	await get_tree().process_frame
	check(belt.mesh != before, "belt moved")
	check(belt.get_surface_override_material(0) == material, "belt kept its paint")


func test_robot_children_follow_the_blueprint() -> void:
	var bp := Presets.all()[0]
	var robot := PartVisuals.build_robot(bp)
	check_eq(robot.get_child_count(), bp.parts.size())
	for i in bp.parts.size():
		check((robot.get_child(i) as Node3D).transform.is_equal_approx(bp.parts[i].transform()), "part %d" % i)
	robot.free()
