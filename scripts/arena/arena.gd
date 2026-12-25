class_name Arena
extends Node3D
## A battle arena built from code. Moving hazards must depend only on `clock`, so that
## server and clients agree. Hazards deal damage only when `simulate` is true.

## Seconds since the round began. Match advances it on every machine.
var clock := 0.0
var simulate := false
## Falling below this height destroys a robot.
var kill_height := -15.0


## [{id: StringName, name: String, description: String}]
static func list() -> Array[Dictionary]:
	return [{id = &"foundry", name = "Foundry", description = "Flat steel floor."}]


## Unknown ids fall back to the first arena.
static func create(_id: StringName) -> Arena:
	var arena := Arena.new()
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	shape.shape = box
	body.position.y = -0.5
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = box.size
	mesh.mesh = box_mesh
	body.add_child(mesh)
	arena.add_child(body)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	arena.add_child(sun)
	return arena


## At least 8, on the floor, facing the middle (-Z forward).
func spawn_points() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in 8:
		var pos := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0) * 18.0
		out.append(Transform3D(Basis.looking_at(-pos), pos))
	return out
