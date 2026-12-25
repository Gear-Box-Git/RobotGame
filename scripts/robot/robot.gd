class_name Robot
extends RigidBody3D
## A robot in the arena, built from a blueprint. The server creates it with
## simulate = true and owns all physics and damage. Clients create it with
## simulate = false: a kinematic puppet moved by apply_snapshot().

signal parts_lost(indices: PackedInt32Array)
signal died(killer_id: int)


class PartState:
	extends RefCounted
	var index: int
	var def: PartDef
	var placement: RobotBlueprint.Placement
	var hp: float
	var alive := true
	## Visual root from PartVisuals, child of the robot.
	var visual: Node3D
	var shape: CollisionShape3D


var robot_id := 0
var display_name := ""
var team := 0
var blueprint: RobotBlueprint
var simulate := false
var alive := true
## False during countdown: driving and weapons are ignored.
var controls_enabled := false
var input := RobotInput.new()
var parts: Array[PartState] = []
var energy := 0.0
var energy_max := 0.0
var energy_regen := 0.0
var shield := 0.0
var shield_max := 0.0
## Robot currently blamed for damage done by the arena.
var last_attacker_id := 0
var weapons: WeaponSystem


## The origin of the body is the blueprint origin (cell 0,0,0), not the core.
static func create(bp: RobotBlueprint, id: int, robot_name: String, simulated: bool) -> Robot:
	var robot := Robot.new()
	robot.name = "Robot_%d" % id if id >= 0 else "Bot_%d" % -id
	robot.blueprint = bp
	robot.robot_id = id
	robot.display_name = robot_name
	robot.simulate = simulated
	robot.collision_layer = Layers.ROBOTS
	robot.collision_mask = Layers.WORLD | Layers.ROBOTS
	robot.freeze = not simulated
	robot.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	robot.mass = maxf(bp.total_mass(), 1.0)
	for i in bp.parts.size():
		var state := PartState.new()
		state.index = i
		state.placement = bp.parts[i]
		state.def = state.placement.def()
		state.hp = state.def.hp
		state.visual = PartVisuals.build(state.placement.id, bp.colors, state.placement.paint)
		state.visual.transform = state.placement.transform()
		robot.add_child(state.visual)
		state.shape = CollisionShape3D.new()
		var box := BoxShape3D.new()
		var bounds := state.def.local_aabb()
		box.size = bounds.size * 0.96
		state.shape.shape = box
		state.shape.transform = state.visual.transform * Transform3D(Basis.IDENTITY, bounds.get_center())
		robot.add_child(state.shape)
		robot.parts.append(state)
	robot.weapons = WeaponSystem.new()
	robot.weapons.name = "Weapons"
	robot.weapons.robot = robot
	robot.add_child(robot.weapons)
	return robot


## World position of the core.
func core_position() -> Vector3:
	return global_transform * (Vector3(blueprint.parts[blueprint.core_index()].cell) * RobotBlueprint.CELL)


## Part index for the `shape` value of a ray, shape or contact query. -1 if none.
func part_from_shape(shape_index: int) -> int:
	var owner_node := shape_owner_get_owner(shape_find_owner(shape_index))
	for part in parts:
		if part.shape == owner_node:
			return part.index
	return -1


## Server only. Damages one part; shields absorb first. source_id 0 is the arena.
func apply_damage(_part_index: int, _amount: float, _source_id: int, _pos: Vector3) -> void:
	pass


## Server only. Damages every living part within radius, falling off with distance, and pushes.
func apply_blast(_pos: Vector3, _radius: float, _damage: float, _impulse: float, _source_id: int) -> void:
	pass


## Server only. Takes energy if there is enough and returns whether it did.
func use_energy(amount: float) -> bool:
	if energy < amount:
		return false
	energy -= amount
	return true


## Runs on every machine: removes the parts and throws debris. Must be safe to repeat.
func destroy_parts(_indices: PackedInt32Array) -> void:
	pass


## 0..1 share of starting hit points left, and the core's own share.
func health_fraction() -> float:
	return 1.0


func core_fraction() -> float:
	var core := parts[blueprint.core_index()]
	return core.hp / core.def.hp


## Compact state for the network: transform, velocities, energy, shield, aim, part health.
func get_snapshot() -> Array:
	return []


## Client only. `time` is the server time in seconds the snapshot was taken.
func apply_snapshot(_data: Array, _time: float) -> void:
	pass
