extends RefCounted
## Compares what the guests of journey.gd saw with what the host knew.

const CLIENTS: Array[String] = ["alice", "bob", "carol"]
## Puppets may be this far from where the robot really was at the moment they show, in metres.
const NEAR := 0.35
## The same for the player's own robot, which runs ahead of the news: usually, and in the middle of
## a collision, which only the host can work out.
const OWN_USUAL := 0.25
const OWN_WORST := 1.6
## Share of cosmetic events that may get lost on a good line and on the bad one.
const LOSSY_SHARE := {alice = 0.88, bob = 0.97, carol = 0.97}

var _lines := PackedStringArray()


static func compare(folder: String) -> PackedStringArray:
	var check := new()
	check._run(folder)
	return check._lines


func _expect(condition: bool, message: String) -> void:
	_lines.append("%s %s" % ["ok  " if condition else "FAIL", message])


func _run(folder: String) -> void:
	var reports: Dictionary[String, Dictionary] = {}
	for role: String in ["host", "relay"] + CLIENTS:
		var file := FileAccess.open(folder.path_join(role + ".report"), FileAccess.READ)
		if file == null:
			_expect(false, "%s left no report" % role)
			continue
		reports[role] = file.get_var()
		_expect(reports[role].failures.is_empty(), "%s: every step worked %s" % [role, reports[role].failures])
		if reports[role].has("errors"):
			_expect(reports[role].errors.is_empty(), "%s: no script errors %s" % [role, "\n     ".join(reports[role].errors)])
	if not reports.has("host") or not reports.host.facts.has("epoch3"):
		return
	var host := reports.host
	var facts: Dictionary = host.facts
	_lines.append("ok   8 robots: %.1f kB/s to each guest, %.1f kB/s from each" % [facts.sent_per_client / 1000.0, facts.received_per_client / 1000.0])
	_expect(facts.sent_per_client < 100000.0, "bandwidth is modest")
	if reports.has("relay"):
		_expect(reports.relay.facts.get("dropped", 0) > 50, "the bad line lost %s of %s packets" % [reports.relay.facts.get("dropped"), reports.relay.facts.get("passed")])
	for role in CLIENTS:
		if not reports.has(role):
			continue
		var guest := reports[role]
		_smooth(role, guest)
		for key: String in ["epoch1", "epoch2", "epoch3"]:
			var epoch: int = facts[key]
			_same_events(role, key, host, guest, epoch, key == "epoch1")
			_same_states(role, key, host, guest, epoch, key == "epoch1")
			_expect(host.blueprints[epoch] == guest.blueprints.get(epoch), "%s %s: everyone's robot is the right one" % [role, key])
			_same_world(role, key, host.ticks[epoch], guest.samples.get(epoch, []))


func _smooth(role: String, guest: Dictionary) -> void:
	# A blast can throw a robot harder than the two speeds around it explain.
	_expect(guest.frames > 1000 and guest.jumps.size() <= guest.frames / 500, "%s: puppets move smoothly, %d jumps in %d frames, %d frames without news %s" % [
		role, guest.jumps.size(), guest.frames, guest.starved, guest.jumps.slice(0, 5)])
	_expect(guest.own_jumps.size() <= guest.frames / 500, "%s: the own robot moves smoothly, %d jumps %s" % [
		role, guest.own_jumps.size(), guest.own_jumps.slice(0, 5)])


## Unless `whole`, the guest may miss the end, because it or the host left.
func _same_events(role: String, key: String, host: Dictionary, guest: Dictionary, epoch: int, whole: bool) -> void:
	var sent: Array = host.events.get(epoch, [])
	var got: Array = guest.events.get(epoch, [])
	var same := 0
	while same < mini(sent.size(), got.size()) and _alike(sent[same], got[same]):
		same += 1
	var kinds := {}
	for event: Array in got:
		kinds[String(event[0])] = kinds.get(String(event[0]), 0) + 1
	_expect(same == got.size() and (same == sent.size() if whole else same > 0),
		"%s %s: %d of %d events in the same order %s%s" % [role, key, same, sent.size(), kinds,
		"" if same == got.size() else " first other: %s, not %s" % [got[same], sent[same] if same < sent.size() else null]])
	if whole:
		for kind: StringName in [&"shot", &"hit"]:
			var fired: int = host.lossy.get(epoch, {}).get(kind, 0)
			var seen: int = guest.lossy.get(epoch, {}).get(kind, 0)
			_expect(seen <= fired and seen >= fired * float(LOSSY_SHARE[role]), "%s %s: saw %d of %d x %s" % [role, key, seen, fired, kind])


static func _alike(a: Array, b: Array) -> bool:
	if a[0] != b[0] or a[1].size() != b[1].size():
		return false
	for i in a[1].size():
		if a[1][i] != b[1][i] and not (a[1][i] is Vector3 and b[1][i] is Vector3 and a[1][i].distance_to(b[1][i]) < 1.5):
			return false
	return true


func _same_states(role: String, key: String, host: Dictionary, guest: Dictionary, epoch: int, whole: bool) -> void:
	var of_round := func(entry: Array) -> bool: return entry[0] == epoch and entry[1] > 0
	var theirs: Array = guest.states.filter(of_round)
	var ours: Array = host.states.filter(of_round)
	_expect(not theirs.is_empty() and theirs == ours.slice(0, theirs.size()) and (not whole or theirs.size() == ours.size()),
		"%s %s: the same %d states with the same scores and winner" % [role, key, theirs.size()])
	if whole:
		_expect(host.scores[epoch] == guest.scores.get(epoch) and ours[-1][1] == 4,
			"%s %s: the same final scores, winner %s" % [role, key, ours[-1][2].winner_name])


func _same_world(role: String, key: String, ticks: Array, samples: Array) -> void:
	var compared := 0
	var off := PackedFloat32Array()
	var own_off := PackedFloat32Array()
	var wrong: Dictionary[String, Array] = {parts = [], health = [], energy = [], shield = [], boost = []}
	var boosts := 0
	var shields := 0
	var clock_error := 0.0
	var hazard_error := 0.0
	var time_error := 0.0
	for sample: Array in samples:
		var now := _tick_at(ticks, sample[0])
		var shown := _tick_at(ticks, sample[4])
		if now < 0 or shown < 0 or sample[5] != 2 or ticks[now][5] != 2:
			continue
		for id: int in sample[2]:
			var theirs: Array = sample[2][id]
			var ours: Array = ticks[now][2].get(id, [])
			if ours.is_empty():
				continue
			compared += 1
			# News of lost parts travels faster than the snapshots, so the guest may be ahead a little.
			var fits := false
			for ahead in 16:
				var later: Array = ticks[mini(now + ahead, ticks.size() - 1)][2].get(id, ours)
				fits = fits or _same_parts(later[2], theirs[2])
			if not fits:
				wrong.parts.append(id)
			if not theirs[6] or not ours[6]:
				continue
			var own: bool = not sample[7].is_empty() and sample[7][0] == id
			var at := shown
			if own:
				at = _tick_at(ticks, sample[7][1])
				if at < 0:
					continue
			var truth := _position_at(ticks, at, sample[7][1] if own else sample[4], id)
			if truth.is_finite():
				(own_off if own else off).append(truth.distance_to(theirs[0]))
			var least := 0
			for i in theirs[2].size():
				if theirs[2][i] > 0 and ours[2][i] > 0:
					least = maxi(least, absi(theirs[2][i] - ours[2][i]))
			if least > 1:
				wrong.health.append(least)
			# A lost battery or shield is such news as well.
			var after: Array = ticks[mini(now + 15, ticks.size() - 1)][2].get(id, ours)
			if theirs[3] < minf(ours[3], after[3]) - 0.3 or theirs[3] > ours[3] + 0.3:
				wrong.energy.append([snappedf(theirs[3], 0.1), snappedf(ours[3], 0.1)])
			if theirs[4] < minf(ours[4], after[4]) - 0.2 or theirs[4] > ours[4] + 0.2:
				wrong.shield.append([snappedf(theirs[4], 0.1), snappedf(ours[4], 0.1)])
			if theirs[5] != (ticks[at][2].get(id, ours)[5] if own else ours[5]):
				wrong.boost.append(id)
			boosts += int(theirs[5])
			shields += int(theirs[4] > 0.0)
		clock_error = maxf(clock_error, absf(sample[1] - ticks[shown][1]))
		time_error = maxf(time_error, absf(sample[6] - ticks[now][6]))
		for i in mini(sample[3].size(), ticks[shown][3].size()):
			hazard_error = maxf(hazard_error, sample[3][i].distance_to(ticks[shown][3][i]))
	off.sort()
	var worst := off[off.size() - 1] if not off.is_empty() else INF
	var usual := off[off.size() * 95 / 100] if not off.is_empty() else INF
	for what: String in wrong:
		_expect(compared > 30 and wrong[what].size() <= compared / 100, "%s %s: %s right in %d of %d looks %s" % [
			role, key, what, compared - wrong[what].size(), compared, wrong[what].slice(0, 4)])
	_lines.append("ok   %s %s: %d looks at burning thrusters, %d at shields" % [role, key, boosts, shields])
	_expect(usual < NEAR, "%s %s: puppets are within %.2f m (95 %%), %.2f m at worst" % [role, key, usual, worst])
	own_off.sort()
	if not own_off.is_empty():
		var usually := own_off[own_off.size() / 2]
		var mostly := own_off[own_off.size() * 95 / 100]
		_expect(usually < OWN_USUAL and mostly < OWN_WORST, "%s %s: the own robot is predicted within %.2f m (half), %.2f m (95 %%), %.2f m at worst, %d looks" % [
			role, key, usually, mostly, own_off[-1], own_off.size()])
	_expect(clock_error < 0.12, "%s %s: arena clock within %.3f s, hazards within %.2f m" % [role, key, clock_error, hazard_error])
	_expect(time_error < 0.35, "%s %s: round clock within %.2f s" % [role, key, time_error])


static func _same_parts(a: PackedByteArray, b: PackedByteArray) -> bool:
	for i in a.size():
		if (a[i] > 0) != (b[i] > 0):
			return false
	return a.size() == b.size()


static func _tick_at(ticks: Array, time: float) -> int:
	var index := ticks.bsearch_custom([time], func(a: Array, b: Array) -> bool: return a[0] < b[0] - 0.001)
	return index if index < ticks.size() and time >= ticks[0][0] - 0.001 else -1


static func _position_at(ticks: Array, index: int, time: float, id: int) -> Vector3:
	var b: Array = ticks[index]
	var a: Array = ticks[maxi(index - 1, 0)]
	if not a[2].has(id) or not b[2].has(id):
		return Vector3.INF
	var span: float = b[0] - a[0]
	return (a[2][id][0] as Vector3).lerp(b[2][id][0], clampf((time - a[0]) / span, 0.0, 1.0) if span > 0.0 else 1.0)
