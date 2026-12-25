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
## At rest these all have rotation zero, so setting `rotation.y` or `rotation.x` is enough.
## Saw and drum turn about local X, raised clear of the mount: use Spin's global_position as
## the centre of the cut. The hammer rests leaning back (+Z) and strikes over the top to -Z;
## the flipper plate lies towards -Z and lifts to +Y.
## On a track, Spin is the drive sprocket and the belt follows it.
##
## Meshes are shared by all robots and materials by all parts of one paint job, so change
## a part's look through material_override or material_overlay, never on the material itself.

const Models := preload("res://scripts/parts/models/part_models.gd")
const Kit := preload("res://scripts/parts/models/part_mesh_kit.gd")
const SURFACE := preload("res://scripts/parts/models/part_surface.gdshader")

## Full strike of an Arm in radians, also on the node as the meta value "swing".
const HAMMER_SWING := 2.2
const FLIPPER_SWING := 1.2

const DAMAGE_STEPS := 6
const MATERIAL_LIMIT := 256
const LOOK_META := &"part_look"
const DAMAGE_META := &"part_damage"


class Piece:
	extends RefCounted
	var name: StringName
	var parent := -1
	var transform: Transform3D
	var mesh: ArrayMesh
	var behaviour: Script


static var _models: Dictionary[StringName, Array] = {}
static var _materials: Dictionary[String, ShaderMaterial] = {}
static var _grime: ImageTexture


static func build(id: StringName, colors: Array[Color], paint := 0) -> Node3D:
	var root := Node3D.new()
	var look: Array[Color] = [_color(colors, paint), _color(colors, 0 if paint == 2 else 2)]
	root.set_meta(LOOK_META, look)
	root.set_meta(DAMAGE_META, 0)
	var material := _material(look, 0)
	var nodes: Array[Node3D] = []
	for piece: Piece in _pieces(id):
		var node: Node3D
		if piece.mesh == null:
			node = Node3D.new()
		else:
			var instance := MeshInstance3D.new()
			instance.mesh = piece.mesh
			instance.set_surface_override_material(0, material)
			node = instance
		node.name = piece.name
		node.transform = piece.transform
		if piece.name in [&"Yaw", &"Spin", &"Arm"]:
			# These are posed every rendered frame, not every physics tick.
			node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		if piece.name == &"Arm":
			node.set_meta(&"swing", HAMMER_SWING if id == &"hammer" else FLIPPER_SWING)
		if piece.behaviour != null:
			node.set_script(piece.behaviour)
		(root if piece.parent < 0 else nodes[piece.parent]).add_child(node)
		nodes.append(node)
	return root


## Whole robot for menus, the builder and previews. Children are in blueprint order.
static func build_robot(bp: RobotBlueprint) -> Node3D:
	var root := Node3D.new()
	for part in bp.parts:
		var node := build(part.id, bp.colors, part.paint)
		node.transform = part.transform()
		root.add_child(node)
	return root


## Scorches a part made by build(). 1 = intact, 0 = wrecked. Cheap to call every frame:
## nothing happens until the part crosses into the next of a few shared damage levels.
static func set_damage(node: Node3D, fraction: float) -> void:
	if not is_instance_valid(node) or not node.has_meta(LOOK_META):
		return
	var level := clampi(ceili((1.0 - fraction) * DAMAGE_STEPS - 0.001), 0, DAMAGE_STEPS)
	if node.get_meta(DAMAGE_META) == level:
		return
	node.set_meta(DAMAGE_META, level)
	var material := _material(node.get_meta(LOOK_META), level)
	for child: Node in node.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).set_surface_override_material(0, material)


## Camera orientation for part icons: a three-quarter view of the front, right and top.
## Put the camera at `centre + basis.z * distance`.
static func icon_camera_basis() -> Basis:
	return Basis.looking_at(Vector3(-1.0, -0.75, 1.25))


## Builds every model now, so that nothing hitches when the first robots appear.
static func warm_up() -> void:
	for def in PartCatalog.all():
		_pieces(def.id)
	Models.belt_frames()


static func _color(colors: Array[Color], index: int) -> Color:
	return Color.GRAY if colors.is_empty() else colors[clampi(index, 0, colors.size() - 1)]


static func _pieces(id: StringName) -> Array:
	if _models.has(id):
		return _models[id]
	var kits := Models.pieces(id)
	if kits.is_empty():
		var fallback := Kit.new(&"Body")
		var bounds := PartCatalog.get_def(id).local_aabb()
		fallback.box(bounds.get_center(), bounds.size * 0.96, Models.paint, 0.03)
		kits = [fallback]
	var out: Array[Piece] = []
	for kit in kits:
		var piece := Piece.new()
		piece.name = kit.piece_name
		piece.parent = kits.find(kit.parent) if kit.parent != null else -1
		piece.transform = kit.transform
		piece.mesh = Models.belt_frames()[0] if kit.behaviour != null else kit.commit()
		piece.behaviour = kit.behaviour
		out.append(piece)
	_models[id] = out
	return out


static func _material(look: Array[Color], level: int) -> ShaderMaterial:
	var key := "%s%s%d" % [look[0].to_html(false), look[1].to_html(false), level]
	var material: ShaderMaterial = _materials.get(key)
	if material == null:
		if _materials.size() >= MATERIAL_LIMIT:
			# Dragging a colour picker makes many; robots keep the ones they use.
			_materials.clear()
		material = ShaderMaterial.new()
		material.shader = SURFACE
		material.set_shader_parameter(&"main_color", look[0])
		material.set_shader_parameter(&"trim_color", look[1])
		material.set_shader_parameter(&"damage", float(level) / DAMAGE_STEPS)
		material.set_shader_parameter(&"grime", _grime_texture())
		_materials[key] = material
	return material


static func _grime_texture() -> ImageTexture:
	if _grime == null:
		const SIZE := 128
		var noise := FastNoiseLite.new()
		noise.seed = 7
		noise.frequency = 0.03
		noise.fractal_octaves = 4
		var broad := noise.get_seamless_image(SIZE, SIZE)
		noise.seed = 21
		noise.frequency = 0.16
		noise.fractal_octaves = 2
		var fine := noise.get_seamless_image(SIZE, SIZE)
		var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RG8)
		for y in SIZE:
			for x in SIZE:
				image.set_pixel(x, y, Color(broad.get_pixel(x, y).r, fine.get_pixel(x, y).r, 0))
		image.generate_mipmaps()
		_grime = ImageTexture.create_from_image(image)
	return _grime
