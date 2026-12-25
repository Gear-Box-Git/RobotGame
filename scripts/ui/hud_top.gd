class_name HudTop
extends HudWidget
## Top centre: clock, round number and rounds won.

var _clock := -1.0


func _draw() -> void:
	if not hud.has_game():
		return
	var state := hud.state()
	if state == Match.State.FIGHT:
		_clock = hud.game.time_left
	elif state == Match.State.COUNTDOWN or _clock < 0.0:
		_clock = float(Net.config.get("time", 0))
	var middle := size.x * 0.5
	var hot := state == Match.State.FIGHT and _clock <= 15.5 and _clock > 0.0
	draw_colored_polygon(PackedVector2Array([Vector2(middle - 104, 0), Vector2(middle + 104, 0),
		Vector2(middle + 82, 76), Vector2(middle - 82, 76)]), Color(BACKING, 0.9))
	draw_rect(Rect2(middle - 82, 76, 164, 3), UiTheme.BAD if hot else UiTheme.ACCENT)
	var seconds := maxi(ceili(_clock), 0)
	var pulse := 1.0 if not hot else 1.0 + 0.12 * maxf(0.0, 1.0 - fmod(float(seconds) - _clock, 1.0) * 3.0)
	label(Vector2(middle, 42), "%d:%02d" % [seconds / 60, seconds % 60], &"digits", roundi(34 * pulse),
		UiTheme.BAD if hot else UiTheme.TEXT, 0)
	var target := int(Net.config.get("rounds", 1))
	label(Vector2(middle, 65), "ROUND %d" % maxi(hud.game.round_number, 1), &"display", 15, UiTheme.MUTED, 0)

	var me := hud.local_id()
	var left_name := ""
	var right_name := ""
	var left_wins := 0
	var right_wins := 0
	var left_color := UiTheme.ACCENT
	if hud.is_teams():
		var mine := hud.team_of(me) if Net.players.has(me) else 0
		left_name = "YOUR TEAM" if Net.players.has(me) else "TEAM 1"
		right_name = "ENEMY TEAM" if Net.players.has(me) else "TEAM 2"
		left_wins = hud.team_wins(mine)
		for team in 4:
			if team != mine:
				right_wins = maxi(right_wins, hud.team_wins(team))
		left_color = UiTheme.ENERGY
	else:
		var ranked := hud.ranking()
		if ranked.is_empty():
			return
		var left := me if ranked.has(me) else ranked[0]
		ranked.erase(left)
		left_name = hud.name_of(left)
		left_wins = int(hud.score(left, "wins"))
		if not ranked.is_empty():
			right_name = hud.name_of(ranked[0])
			right_wins = int(hud.score(ranked[0], "wins"))
	_side(Vector2(middle - 112, 0), -1, left_name, left_wins, target, left_color)
	if right_name != "":
		_side(Vector2(middle + 112, 0), 1, right_name, right_wins, target, Color("ff6b63"))

	if state == Match.State.FIGHT:
		var up := 0
		var total := 0
		for id: int in hud.game.robots:
			var robot := hud.robot(id)
			total += 1
			up += int(robot != null and robot.alive)
		if total > 2:
			label(Vector2(middle, 102), "%d OF %d STILL RUNNING" % [up, total], &"display", 15, UiTheme.TEXT, 0, 6)


func _side(at: Vector2, direction: int, title: String, wins: int, target: int, color: Color) -> void:
	var width := 212.0
	var lean := 15.0 * direction
	var outer := at.x + width * direction
	draw_colored_polygon(PackedVector2Array([at, Vector2(outer, 0), Vector2(outer - lean, 54), Vector2(at.x - lean, 54)]), BACKING)
	var x := at.x + 10.0 * direction
	label(Vector2(x, 24), title, &"bold", 17, UiTheme.TEXT, -direction, 0, width - 34.0)
	if target > 8:
		label(Vector2(x - lean * 0.6, 46), "%d / %d" % [wins, target], &"digits", 16, color, -direction)
		return
	for i in target:
		var pip := Rect2(x - lean * 0.6 + (i * 24.0 if direction > 0 else -(i + 1) * 24.0 + 4.0), 34, 20, 9)
		_slab(pip, 1.0, color if i < wins else UiTheme.LINE)
