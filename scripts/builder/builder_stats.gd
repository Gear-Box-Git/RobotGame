class_name BuilderStats
extends RefCounted
## What the builder tells the player about a design or a single part.

enum Level { BAD, WARN, TIP }

const TIP_MARGIN := 0.12


class Note:
	extends RefCounted
	var level: Level
	var text: String

	func _init(p_level: Level, p_text: String) -> void:
		level = p_level
		text = p_text


var cost := 0
var part_count := 0
var mass := 0.0
var hp := 0.0
var energy_max := 0.0
var energy_regen := 0.0
## Energy per second with every weapon firing.
var drain := 0.0
## Hit points of damage per second with every ranged weapon firing.
var firepower := 0.0
## Mass that the wheels, tracks and hover pads can carry.
var capacity := 0.0
var top_speed := 0.0
var weapons := 0
var centre_of_mass := Vector3.ZERO
var notes: Array[Note] = []


static func of(bp: RobotBlueprint) -> BuilderStats:
	var out := BuilderStats.new()
	out._measure(bp)
	return out


func is_usable() -> bool:
	return not notes.any(func(n: Note) -> bool: return n.level == Level.BAD)


func _measure(bp: RobotBlueprint) -> void:
	cost = bp.total_cost()
	part_count = bp.parts.size()
	mass = bp.total_mass()
	# x and z extents of what touches the ground, and how low it reaches.
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	var wheel_bottom := INF
	var body_bottom := INF
	var sideways := 0
	var flat_wheels := 0
	var bad_hover := 0
	var movers := 0
	var thrusters := 0
	var core := bp.core_index()
	var core_links := 0
	for i in bp.parts.size():
		var part := bp.parts[i]
		var def := part.def()
		var stats := def.stats
		var kind := def.kind()
		hp += def.hp
		var centre := part.transform() * def.local_aabb().get_center()
		centre_of_mass += centre * def.mass
		var bottom := INF
		for cell in part.world_cells():
			bottom = minf(bottom, (cell.y - 0.5) * RobotBlueprint.CELL)
		energy_max += float(stats.get("energy_max", 0.0))
		energy_regen += float(stats.get("energy_regen", 0.0))
		if def.category == PartDef.Category.WEAPON:
			weapons += 1
			var per_second := 1.0 / float(stats.get("interval", 1.0))
			drain += float(stats.get("energy", 0.0)) * per_second
			if stats.has("interval") and kind != &"flipper":
				firepower += float(stats.get("damage", 0.0)) * int(stats.get("pellets", 1)) * per_second
		var normal := RobotBlueprint.NORMALS[part.rot >> 2]
		var works := false
		match kind:
			&"wheel", &"track":
				movers += 1
				works = normal.x != 0
				flat_wheels += int(normal.y != 0)
				sideways += int(normal.z != 0)
				if works:
					bottom = part.cell.y * RobotBlueprint.CELL - float(stats.radius)
			&"hover":
				movers += 1
				works = normal.y < 0
				bad_hover += int(not works)
				if works:
					bottom -= float(stats.height) * 0.5
			&"thruster":
				thrusters += 1
		if works:
			wheel_bottom = minf(wheel_bottom, bottom)
			capacity += float(stats.load)
			top_speed += float(stats.speed) * float(stats.load)
			var reach := Vector2.ZERO
			if kind == &"track":
				reach = Vector2(0.0, 1.0)
				if absf((part.transform().basis * Vector3.FORWARD).z) < 0.5:
					reach = Vector2.ZERO
			var spot := Vector2(centre.x, centre.z)
			low = low.min(spot - reach)
			high = high.max(spot + reach)
		else:
			body_bottom = minf(body_bottom, bottom)
	if mass > 0.0:
		centre_of_mass /= mass
	if capacity > 0.0:
		top_speed /= capacity

	for problem in bp.validate():
		notes.append(Note.new(Level.BAD, problem))
	if capacity <= 0.0:
		if movers > 0:
			_warn("None of the wheels can reach the ground")
		elif thrusters > 0:
			_warn("No wheels: thrusters alone are hard to steer")
		else:
			_warn("No wheels, tracks or hover pads")
	else:
		if mass > capacity:
			_warn("Overloaded by %d kg: add wheels or drop weight" % ceili(mass - capacity))
		if high.y - low.y < 0.3:
			_warn("Everything rolls on one axle: it will tip over")
		elif centre_of_mass.z > high.y - TIP_MARGIN:
			_warn("Tail-heavy: move weight forward or wheels back")
		elif centre_of_mass.z < low.y + TIP_MARGIN:
			_warn("Nose-heavy: move weight back or wheels forward")
		if high.x - low.x < 0.3:
			_warn("Wheels on one line only: it will fall sideways")
		elif centre_of_mass.x > high.x - TIP_MARGIN or centre_of_mass.x < low.x + TIP_MARGIN:
			_warn("Leans to the %s" % ("right" if centre_of_mass.x > (high.x + low.x) * 0.5 else "left"))
		if body_bottom < wheel_bottom - 0.01:
			_warn("Something hangs lower than the wheels")
	if flat_wheels > 0 and capacity > 0.0:
		_warn("%s flat: mount wheels on the sides" % _count(flat_wheels, "wheel lies", "wheels lie"))
	if sideways > 0:
		_warn("%s sideways: mount on the left or right" % _count(sideways, "wheel rolls", "wheels roll"))
	if bad_hover > 0:
		_warn("%s not face the ground" % _count(bad_hover, "hover pad does", "hover pads do"))
	if weapons == 0:
		_warn("No weapon")
	elif drain > (energy_regen * 3.0) + 1.0:
		notes.append(Note.new(Level.TIP, "Weapons drain energy fast: a battery helps"))
	if core >= 0:
		core_links = bp.neighbours()[core].size()
		if core_links > 0 and _exposed_faces(bp, core) >= 4:
			notes.append(Note.new(Level.TIP, "The core is exposed: cover it with armor"))


func _warn(text: String) -> void:
	notes.append(Note.new(Level.WARN, text))


static func _count(number: int, one: String, many: String) -> String:
	return "%d %s" % [number, one if number == 1 else many]


static func _exposed_faces(bp: RobotBlueprint, index: int) -> int:
	var cells := bp.occupancy()
	var open := 0
	for normal in RobotBlueprint.NORMALS:
		open += int(not cells.has(bp.parts[index].cell + normal))
	return open


static func number(amount: float) -> String:
	return String.num(amount, 0 if absf(amount - roundf(amount)) < 0.05 else 1)


## Label and value pairs for the details panel.
static func describe(def: PartDef) -> Array[PackedStringArray]:
	var s := def.stats
	var out: Array[PackedStringArray] = []
	var add := func(label: String, text: String) -> void: out.append(PackedStringArray([label, text]))
	add.call("Mass", "%s kg" % number(def.mass))
	add.call("Hit points", number(def.hp))
	if s.has("interval") and s.has("damage"):
		var pellets := int(s.get("pellets", 1))
		add.call("Damage", "%d × %s" % [pellets, number(s.damage)] if pellets > 1 else number(s.damage))
		if float(s.interval) < 0.5:
			add.call("Damage / s", number(float(s.damage) * pellets / float(s.interval)))
		add.call("Reload", "%s s" % number(s.interval) if float(s.interval) >= 0.5 else "%s / s" % number(1.0 / float(s.interval)))
	elif s.has("damage"):
		add.call("Damage / s" if def.kind() == &"saw" else "Damage", "%s × speed" % number(s.damage) if def.kind() == &"ram" else number(s.damage))
	if s.has("range"):
		add.call("Range", "%s m" % number(s.range))
	if s.has("reach"):
		add.call("Reach", "%s m" % number(s.reach))
	if s.has("speed"):
		add.call("Top speed" if s.has("load") else "Shot speed", "%s m/s" % number(s.speed))
	if s.has("load"):
		add.call("Carries", "%s kg" % number(s.load))
	if s.has("grip"):
		add.call("Grip", "%s%%" % number(float(s.grip) * 100.0))
	if s.has("force"):
		add.call("Push", "%s kN" % number(float(s.force) / 1000.0))
	if def.kind() == &"projectile":
		add.call("Blast", "%s m" % number(s.radius))
	if s.has("spinup"):
		add.call("Spin-up", "%s s" % number(s.spinup))
	if s.has("capacity"):
		add.call("Absorbs", number(s.capacity))
		add.call("Recharge", "%s / s" % number(s.recharge))
	if s.has("rate"):
		add.call("Repairs", "%s hp / s" % number(s.rate))
	if s.has("energy_max"):
		add.call("Energy", "+%s" % number(s.energy_max))
		add.call("Recharge", "+%s / s" % number(s.energy_regen))
	if s.has("energy"):
		add.call("Energy use", "%s / shot" % number(s.energy) if s.has("interval") and float(s.interval) >= 0.5 \
			else "%s / s" % number(float(s.energy) / float(s.get("interval", 1.0))))
	if s.has("trigger"):
		add.call("Fires with", {&"primary": "Left click", &"secondary": "Right click", &"passive": "Always on"}.get(s.trigger, ""))
	if def.kind() == &"thruster":
		add.call("Fires with", "Shift")
	return out


## How the player should mount it.
static func mounting_hint(def: PartDef) -> String:
	match def.kind():
		&"wheel", &"track":
			return "Mount on the left and right sides."
	return "Press T to tip it over." if def.cells.size() > 1 and def.all_faces else ""
