class_name HudScoreboard
extends HudWidget
## The score table: shown while Tab is held and after each round.

const ROW_HEIGHT := 38.0
## Seconds between looks at the numbers.
const INTERVAL := 0.2
const WIDTH := 900.0
const COLUMNS: Array[Array] = [["WINS", 500.0], ["KILLS", 590.0], ["LOSSES", 690.0], ["DAMAGE", 800.0]]


## Where the table sits, so that the results buttons can go below it.
func table_rect() -> Rect2:
	var rows := hud.fighter_ids().size() + (2 if hud.is_teams() else 0)
	var height := 64.0 + rows * ROW_HEIGHT + 16.0
	return Rect2((size.x - WIDTH) * 0.5, size.y * 0.29, WIDTH, height)


func _refresh() -> void:
	redraw_for([hud.state(), hud.fighter_ids().size(), floori(Time.get_ticks_msec() * 0.001 / INTERVAL)])


func _draw() -> void:
	if look.is_empty():
		return
	var rect := table_rect()
	plate(rect.grow(1.0), UiTheme.LINE, 17.0)
	plate(rect, Color(UiTheme.PANEL, 0.97), 16.0)
	var online := not hud.is_offline()
	var shift := -82.0 if online else 0.0
	var y := rect.position.y + 36.0
	label(Vector2(rect.position.x + 26, y), "SCOREBOARD", &"display", 18, UiTheme.ACCENT)
	for column in COLUMNS:
		label(Vector2(rect.position.x + column[1] + 74.0 + shift, y), column[0], &"display", 15, UiTheme.MUTED, 1)
	if online:
		label(Vector2(rect.end.x - 26, y), "PING", &"display", 15, UiTheme.MUTED, 1)
	y += 14.0
	var ranked := hud.ranking()
	if not hud.is_teams():
		for i in ranked.size():
			_row(rect, y, ranked[i], str(i + 1), shift, online)
			y += ROW_HEIGHT
		return
	var teams: Array[int] = []
	for id in ranked:
		if not teams.has(hud.team_of(id)):
			teams.append(hud.team_of(id))
	for team in teams:
		var members := ranked.filter(func(id: int) -> bool: return hud.team_of(id) == team)
		var color := hud.color_of(members[0]) if not hud.is_ally(members[0]) else UiTheme.ENERGY
		draw_rect(Rect2(rect.position.x + 14, y + 4, WIDTH - 28, ROW_HEIGHT - 8), Color(color, 0.16))
		label(Vector2(rect.position.x + 26, y + 26), "TEAM %d" % (team + 1), &"display", 17, color)
		y += ROW_HEIGHT
		for id: int in members:
			_row(rect, y, id, "", shift, online)
			y += ROW_HEIGHT


func _row(rect: Rect2, y: float, id: int, rank: String, shift: float, online: bool) -> void:
	var base := y + 26.0
	var x := rect.position.x
	if id == hud.local_id():
		draw_rect(Rect2(x + 14, y + 2, WIDTH - 28, ROW_HEIGHT - 4), Color(UiTheme.ACCENT, 0.16))
		draw_rect(Rect2(x + 14, y + 2, 4, ROW_HEIGHT - 4), UiTheme.ACCENT)
	draw_line(Vector2(x + 14, y + ROW_HEIGHT), Vector2(rect.end.x - 14, y + ROW_HEIGHT), Color(UiTheme.LINE, 0.6), 1.0)
	label(Vector2(x + 34, base), rank, &"digits", 17, UiTheme.MUTED)
	var robot := hud.robot(id)
	var down := hud.state() == Match.State.FIGHT and (robot == null or not robot.alive)
	var color := hud.color_of(id) if id == hud.local_id() else UiTheme.TEXT
	var width := label(Vector2(x + 66, base), hud.name_of(id), &"bold", 18, UiTheme.FAINT if down else color, -1, 0, 260.0)
	var data: Dictionary = Net.players.get(id, {})
	var tag := "DOWN" if down else ("BOT" if data.get("bot", id < 0) else "")
	if tag != "":
		label(Vector2(x + 66 + width + 12, base), tag, &"display", 13, UiTheme.BAD if down else UiTheme.FAINT)
	for i in COLUMNS.size():
		var value := hud.score(id, ["wins", "kills", "deaths", "damage"][i])
		label(Vector2(x + COLUMNS[i][1] + 74.0 + shift, base), str(roundi(value)), &"digits", 18, UiTheme.TEXT if i < 2 else UiTheme.MUTED, 1)
	if online:
		var ping := int(data.get("ping", 0))
		label(Vector2(rect.end.x - 26, base), "%d ms" % ping if ping > 0 else "-", &"digits", 16,
			UiTheme.MUTED if ping < 120 else UiTheme.BAD, 1)
