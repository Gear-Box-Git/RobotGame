class_name WeaponSystem
extends Node
## Fires a robot's weapons. Child of Robot, which calls both functions.

var robot: Robot


## Server only, once per physics tick while the robot is alive with controls enabled.
func simulate_tick(_delta: float) -> void:
	pass


## Every machine, once per rendered frame: turrets follow robot.input.aim, saws spin.
func visual_tick(_delta: float) -> void:
	pass


## 0..1 readiness per weapon part index, for the HUD.
func readiness() -> Dictionary[int, float]:
	return {}
