class_name BotBrain
extends Node
## Drives one server-side robot by writing to robot.input. Match adds it for bot players.

enum Difficulty { EASY, NORMAL, HARD }

var robot: Robot
var difficulty := Difficulty.NORMAL


## Match calls this every physics tick. `robots` holds everyone in the round.
func think(_delta: float, _robots: Array[Robot], _arena: Arena) -> void:
	pass
