extends Node
## Autoload `GameEvents`: the bus between simulation and presentation.
## The server emits these while simulating. Match forwards them to clients, which
## re-emit them locally, so effects, sound and HUD work the same on every machine.
## Presentation code must only listen here and never change simulation state.

@warning_ignore_start("unused_signal")

## A hitscan weapon fired. `kind` is the part's stats.kind-specific fx name (stats.fx).
signal shot(robot_id: int, part_index: int, fx: StringName, from: Vector3, to: Vector3)
signal projectile_spawned(proj_id: int, owner_id: int, fx: StringName, pos: Vector3, vel: Vector3)
signal projectile_ended(proj_id: int, pos: Vector3, normal: Vector3)
## A non-shooting weapon acted: action is "flip", "swing", "shield_on", "shield_off", "repair", "self_right".
signal weapon_action(robot_id: int, part_index: int, action: StringName)
## source_id is the attacking robot, or 0 for the arena.
signal hit(target_id: int, part_index: int, amount: float, pos: Vector3, source_id: int)
signal parts_destroyed(robot_id: int, indices: PackedInt32Array, source_id: int)
signal robot_destroyed(robot_id: int, killer_id: int, pos: Vector3)
signal explosion(pos: Vector3, radius: float, fx: StringName)
signal arena_event(event_name: StringName, pos: Vector3)

## Match flow. Emitted by Match on every machine; not forwarded as raw events.
signal match_state_changed(state: int, info: Dictionary)
signal scores_changed(scores: Dictionary)
signal local_robot_changed(robot: Node3D)

## User interface sounds: "click", "hover", "place", "remove", "error", "ready".
signal ui_sound(sound: StringName)
