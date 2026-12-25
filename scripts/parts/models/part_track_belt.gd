extends MeshInstance3D
## Runs a track's belt round as its drive sprocket ("Spin") turns, by stepping through
## copies of the belt shifted by a fraction of one link.

const PartModels := preload("res://scripts/parts/models/part_models.gd")

var _spin: Node3D
var _angle := 0.0
var _travel := 0.0
var _frame := 0


func _ready() -> void:
	_spin = get_parent().find_child("Spin", true, false)
	if _spin == null:
		set_process(false)
	else:
		_angle = _spin.rotation.y


func _process(_delta: float) -> void:
	if not is_instance_valid(_spin):
		set_process(false)
		return
	var angle := _spin.rotation.y
	if angle == _angle:
		return
	_travel = fposmod(_travel + angle_difference(_angle, angle) * PartModels.TRACK_RADIUS, PartModels.TRACK_PITCH)
	_angle = angle
	var frames := PartModels.belt_frames()
	var frame := int(_travel / PartModels.TRACK_PITCH * frames.size()) % frames.size()
	if frame != _frame:
		_frame = frame
		var look := get_surface_override_material(0)
		mesh = frames[frame]
		set_surface_override_material(0, look)
