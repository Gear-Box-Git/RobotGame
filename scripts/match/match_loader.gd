class_name MatchLoader
extends Node
## Gets this machine ready for a match in small steps with a drawn frame between them, so that the
## loading screen appears at once and keeps moving on slow computers.
##
## Most of the wait is the graphics driver building shaders, which happens when something is drawn
## for the first time. So the arena is drawn piece by piece behind the loading screen.

var game: Match
## 0 to 1.
var progress := 0.0
## What is being done now, for the player.
var step := ""
## This machine can start fighting.
var done := false

## Pieces of the arena that are not drawn yet, and the render layers to give back to them.
var _hidden: Dictionary[GeometryInstance3D, int] = {}


func run() -> void:
	step = "Assembling parts"
	# This frame may already have been drawn without the loading screen.
	await get_tree().process_frame
	if not await _next("Assembling parts", 0.05):
		return
	PartVisuals.warm_up()
	if not await _next("Building the arena", 0.15):
		return
	game.build_arena()
	var groups := _hide_by_look(game.arena)
	var view := Camera3D.new()
	view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	view.transform = game.arena.preview_camera()
	add_child(view)
	view.make_current()
	for i in groups.size():
		if not await _next("Lighting the arena", lerpf(0.25, 0.65, float(i) / groups.size())):
			return
		for piece: GeometryInstance3D in groups[i]:
			if is_instance_valid(piece):
				piece.layers = _hidden[piece]
	for part in Fx.WARM_UP_PARTS:
		if not await _next("Loading the weapons", lerpf(0.65, 0.9, float(part) / Fx.WARM_UP_PARTS)):
			return
		Fx.warm_up(part)
	if not await _next("Rolling out the robots", 0.9):
		return
	var model := PartVisuals.build_robot(game.blueprint_of(game.local_id))
	model.position = Vector3(0, 0, -8)
	view.add_child(model)
	if not await _next("Rolling out the robots", 0.95):
		return
	view.queue_free()
	game.player.camera.make_current()
	if not await _next("Rolling out the robots", 1.0):
		return
	done = true
	game.replicator.announce_loaded()


## Shows what comes next and returns once that has been drawn. False when the match is over already.
func _next(what: String, reached: float) -> bool:
	step = what
	progress = reached
	await get_tree().process_frame
	return not game.closing


## Pieces drawn by the same shader come together, because only the first of them takes long.
## Uses render layers, since hazards switch `visible` themselves.
func _hide_by_look(arena: Arena) -> Array:
	var groups: Dictionary[Array, Array] = {}
	for piece: GeometryInstance3D in arena.find_children("*", "GeometryInstance3D", true, false):
		_hidden[piece] = piece.layers
		piece.layers = 0
		groups.get_or_add([piece.get_class(), _look_of(piece)], []).append(piece)
	return groups.values()


static func _look_of(piece: GeometryInstance3D) -> Resource:
	var material := piece.material_override
	var mesh: Mesh = null
	if piece is MeshInstance3D:
		mesh = (piece as MeshInstance3D).mesh
		if material == null and mesh != null and mesh.get_surface_count() > 0:
			material = (piece as MeshInstance3D).get_active_material(0)
	elif piece is MultiMeshInstance3D and (piece as MultiMeshInstance3D).multimesh != null:
		mesh = (piece as MultiMeshInstance3D).multimesh.mesh
	if material == null and mesh != null and mesh.get_surface_count() > 0:
		material = mesh.surface_get_material(0)
	return (material as ShaderMaterial).shader if material is ShaderMaterial else material
