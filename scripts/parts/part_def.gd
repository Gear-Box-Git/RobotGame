class_name PartDef
extends RefCounted
## Static description of one kind of part. See docs/ARCHITECTURE.md for the axes.

enum Category { CORE, STRUCTURE, MOBILITY, WEAPON, UTILITY }

var id: StringName
var name: String
var category: Category
var description: String
## Cells filled, in part-local space. The origin cell is always included.
var cells: Array[Vector3i] = [Vector3i.ZERO]
## true: any face can join a neighbour. false: only the underside (local -Y) of the origin cell.
var all_faces := false
var mass := 10.0
var hp := 50.0
var cost := 10
## Behaviour numbers. stats.kind picks the behaviour.
var stats: Dictionary = {}


func kind() -> StringName:
	return stats.get("kind", &"")


## Local-space bounds in metres, relative to the origin cell's centre.
func local_aabb() -> AABB:
	var low := cells[0]
	var high := cells[0]
	for cell in cells:
		low = low.min(cell)
		high = high.max(cell)
	var size := Vector3(high - low + Vector3i.ONE) * RobotBlueprint.CELL
	return AABB((Vector3(low) - Vector3.ONE * 0.5) * RobotBlueprint.CELL, size)
