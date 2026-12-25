class_name HudTop
extends HudWidget
## Top centre: clock, round number and rounds won.

## Seconds between looks at the scores.
const SCORE_INTERVAL := 0.2

var _clock := -1.0
var _score_wait := 0.0
var _time: HudLayer
var _sides: HudLayer
var _running: HudLayer


func _ready() -> void:
	_time = add_layer(_paint_time)
	_sides = add_layer(_paint_sides)
	_running = add_layer(_paint_running)
	GameEvents.robot_destroyed.connect(func(_id: int, _killer: int, _pos: Vector3) -> void: _score_wait = 0.0)
	GameEvents.match_state_changed.connect(func(_state: int, _info: Dictionary) -> void: _score_wait = 0.0)


func _advance(delta: float) -> void:
	_score_wait -= delta


func _refresh() -> void:
	if not hud.has_game():
		blank()
		return
	var state := hud.state()
	if state == Match.State.FIGHT:
		_clock = hud.game.time_left
	elif state == Match.State.COUNTDOWN or _clock < 0.0:
		_clock = float(Net.config.get("time", 0))
	var hot := state == Match.State.FIGHT and _clock <= 15.5 and _clock > 0.0
	redraw_for([hot, maxi(hud.game.round_number, 1)])
	var seconds := maxi(ceili(_clock), 0)
	var pulse := 1.0 if not hot else 1.0 + 0.12 * maxf(0.0, 1.0 - fmod(float(seconds) - _clock, 1.0) * 3.0)
	_time.redraw_for([hot, seconds, roundi(34 * pulse)])
	if _score_wait <= 0.0:
		_score_wait = SCORE_INTERVAL
		_sides.redraw_for(_standings())
		_running.redraw_for(_count_running() if state == Match.State.FIGHT else [])


## [rounds to win, left name, left wins, left colour, right name, right wins], or empty.
func _standings() -> Array:
	var me := hud.local_id()
	var target := int(Net.config.get("rounds", 1))
	if hud.is_teams():
		var playing := Net.players.has(me)
		var mine := hud.team_of(me) if playing else 0
		var best := 0
		for team in 4:
			if team != mine:
				best = maxi(best, hud.team_wins(team))
		return [target, "YOUR TEAM" if playing else "TEAM 1", hud.team_wins(mine), UiTheme.ENERGY,
			"ENEMY TEAM" if playing else "TEAM 2", best]
	var ranked := hud.ranking()
	if ranked.is_empty():
		return []
	var left := me if ranked.has(me) else ranked[0]
	ranked.erase(left)
	var out := [target, hud.name_of(left), int(hud.score(left, "wins")), UiTheme.ACCENT]
	out.append_array([hud.name_of(ranked[0]), int(hud.score(ranked[0], "wins"))] if not ranked.is_empty() else ["", 0])
	return out


## [still running, all], or empty in a duel.
func _count_running() -> Array:
	var up := 0
	for id: int in hud.game.robots:
		var robot := hud.robot(id)
		up += int(robot != null and robot.alive)
	return [up, hud.game.robots.size()] if hud.game.robots.size() > 2 else []


func _draw() -> void:
	if look.is_empty():
		return
	var middle := size.x * 0.5
	draw_colored_polygon(PackedVector2Array([Vector2(middle - 104, 0), Vector2(middle + 104, 0),
		Vector2(middle + 82, 76), Vector2(middle - 82, 76)]), Color(BACKING, 0.9))
	draw_rect(Rect2(middle - 82, 76, 164, 3), UiTheme.BAD if look[0] else UiTheme.ACCENT)
	label(Vector2(middle, 65), "ROUND %d" % look[1], &"display", 15, UiTheme.MUTED, 0)


func _paint_time(on: HudLayer) -> void:
	var seconds: int = on.look[1]
	on.label(Vector2(size.x * 0.5, 42), "%d:%02d" % [seconds / 60, seconds % 60], &"digits", on.look[2],
		UiTheme.BAD if on.look[0] else UiTheme.TEXT, 0)


func _paint_sides(on: HudLayer) -> void:
	var middle := size.x * 0.5
	_side(on, Vector2(middle - 112, 0), -1, on.look[1], on.look[2], on.look[0], on.look[3])
	if on.look[4] != "":
		_side(on, Vector2(middle + 112, 0), 1, on.look[4], on.look[5], on.look[0], Color("ff6b63"))


func _paint_running(on: HudLayer) -> void:
	on.label(Vector2(size.x * 0.5, 102), "%d OF %d STILL RUNNING" % on.look, &"display", 15, UiTheme.TEXT, 0, 6)


func _side(on: HudLayer, at: Vector2, direction: int, title: String, wins: int, target: int, color: Color) -> void:
	var width := 212.0
	var lean := 15.0 * direction
	var outer := at.x + width * direction
	on.draw_colored_polygon(PackedVector2Array([at, Vector2(outer, 0), Vector2(outer - lean, 54), Vector2(at.x - lean, 54)]), BACKING)
	var x := at.x + 10.0 * direction
	on.label(Vector2(x, 24), title, &"bold", 17, UiTheme.TEXT, -direction, 0, width - 34.0)
	if target > 8:
		on.label(Vector2(x - lean * 0.6, 46), "%d / %d" % [wins, target], &"digits", 16, color, -direction)
		return
	for i in target:
		var pip := Rect2(x - lean * 0.6 + (i * 24.0 if direction > 0 else -(i + 1) * 24.0 + 4.0), 34, 20, 9)
		on._slab(pip, 1.0, color if i < wins else UiTheme.LINE)
