class_name Match
extends Node3D
## Runs a match: builds the arena, spawns robots, counts rounds, replicates state.
## Works from Net.players and Net.config on every machine.

enum State { LOADING, COUNTDOWN, FIGHT, ROUND_END, MATCH_END }

var state := State.LOADING
## Seconds left in the current state.
var time_left := 0.0
var round_number := 0
var arena: Arena
var robots: Dictionary[int, Robot] = {}
## id -> {wins: int, kills: int, deaths: int, damage: float}
var scores: Dictionary = {}
var local_robot: Robot


func _ready() -> void:
	arena = Arena.create(Net.config.arena)
	add_child(arena)
