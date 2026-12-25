class_name PartVisuals
## Builds the look of a part from code. Origin and axes match PartDef: +Y away from the
## mounting surface, -Z forward.
##
## Moving pieces are Node3D children found by name with find_child(name, true, false):
##   Yaw    turns around local Y (guns)       Pitch  under Yaw, turns around local X
##   Muzzle under Pitch, shots leave here along its -Z
##   Spin   turns around its own local Y (wheels, saw) or X (drum)
##   Arm    turns around its local X (hammer, flipper); rest pose is rotation.x = 0,
##          positive rotation.x is the strike direction

static func build(id: StringName, colors: Array[Color], paint := 0) -> Node3D:
	var def := PartCatalog.get_def(id)
	var root := Node3D.new()
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	var bounds := def.local_aabb()
	box.size = bounds.size * 0.96
	mesh.mesh = box
	mesh.position = bounds.get_center()
	var material := StandardMaterial3D.new()
	material.albedo_color = colors[paint]
	mesh.material_override = material
	root.add_child(mesh)
	return root


## Whole robot for menus, the builder and previews. Children are in blueprint order.
static func build_robot(bp: RobotBlueprint) -> Node3D:
	var root := Node3D.new()
	for part in bp.parts:
		var node := build(part.id, bp.colors, part.paint)
		node.transform = part.transform()
		root.add_child(node)
	return root
