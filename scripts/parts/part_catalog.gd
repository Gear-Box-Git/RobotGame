class_name PartCatalog
## Every part in the game. Numbers live here and nowhere else.
##
## Shared stats keys:
##   kind     behaviour name          trigger  "primary", "secondary" or "passive"
##   fx       effect/sound name       energy   energy per shot (or per second when held)
## Units: metres, seconds, kilograms, newtons, hit points.

static var _defs: Dictionary = {}


static func all() -> Array[PartDef]:
	_ensure()
	var out: Array[PartDef] = []
	out.assign(_defs.values())
	return out


static func has(id: StringName) -> bool:
	_ensure()
	return _defs.has(id)


static func get_def(id: StringName) -> PartDef:
	_ensure()
	return _defs.get(id)


static func by_category(category: PartDef.Category) -> Array[PartDef]:
	return all().filter(func(d: PartDef) -> bool: return d.category == category)


static func _box(from: Vector3i, to: Vector3i) -> Array[Vector3i]:
	var out: Array[Vector3i] = [Vector3i.ZERO]
	for x in range(from.x, to.x + 1):
		for y in range(from.y, to.y + 1):
			for z in range(from.z, to.z + 1):
				var cell := Vector3i(x, y, z)
				if cell != Vector3i.ZERO:
					out.append(cell)
	return out


static func _add(id: StringName, name: String, category: PartDef.Category, mass: float, hp: float,
		cost: int, description: String, stats: Dictionary = {}, cells: Array[Vector3i] = [Vector3i.ZERO],
		all_faces := false) -> void:
	var def := PartDef.new()
	def.id = id
	def.name = name
	def.category = category
	def.mass = mass
	def.hp = hp
	def.cost = cost
	def.description = description
	def.stats = stats
	def.cells = cells
	def.all_faces = all_faces
	_defs[id] = def


static func _ensure() -> void:
	if not _defs.is_empty():
		return
	const C := PartDef.Category
	var one: Array[Vector3i] = [Vector3i.ZERO]

	_add(&"core", "Core", C.CORE, 80, 320, 0, "The brain. Lose it and you are out.",
		{kind = &"core", energy_max = 100.0, energy_regen = 14.0}, one, true)

	_add(&"block", "Frame Block", C.STRUCTURE, 14, 70, 8, "Light, cheap frame.",
		{kind = &"structure"}, one, true)
	_add(&"armor_block", "Armor Block", C.STRUCTURE, 38, 155, 22, "Heavy plating.",
		{kind = &"structure"}, one, true)
	_add(&"beam", "Beam", C.STRUCTURE, 30, 130, 20, "Three cells long.",
		{kind = &"structure"}, _box(Vector3i(0, 0, -1), Vector3i(0, 0, 1)), true)
	_add(&"wedge", "Wedge", C.STRUCTURE, 22, 120, 16, "Sloped face that gets under other robots.",
		{kind = &"structure"})

	_add(&"wheel_small", "Small Wheel", C.MOBILITY, 12, 80, 30, "Quick and light.",
		{kind = &"wheel", radius = 0.34, force = 1500.0, speed = 17.0, grip = 1.0, load = 160.0})
	_add(&"wheel_large", "Large Wheel", C.MOBILITY, 34, 170, 60, "Climbs over debris and carries weight.",
		{kind = &"wheel", radius = 0.75, force = 2800.0, speed = 14.0, grip = 1.15, load = 340.0},
		_box(Vector3i(-1, 0, -1), Vector3i(1, 0, 1)))
	_add(&"track", "Track", C.MOBILITY, 70, 280, 95, "Slow, tough, very strong grip.",
		{kind = &"track", radius = 0.3, force = 4800.0, speed = 9.5, grip = 1.6, load = 600.0},
		_box(Vector3i(0, 0, -2), Vector3i(0, 0, 2)))
	_add(&"hover_pad", "Hover Pad", C.MOBILITY, 16, 65, 50, "Floats. Mount it facing the ground.",
		{kind = &"hover", height = 0.9, force = 950.0, speed = 19.0, load = 170.0})
	_add(&"thruster", "Thruster", C.MOBILITY, 18, 70, 45, "Hold boost to push away from the nozzle.",
		{kind = &"thruster", force = 4200.0, energy = 28.0, fx = &"thruster"})

	_add(&"machine_gun", "Machine Gun", C.WEAPON, 18, 75, 60, "Steady, accurate fire.",
		{kind = &"hitscan", trigger = &"primary", fx = &"bullet", damage = 4.8, interval = 0.1,
		spread = 1.2, pellets = 1, range = 70.0, energy = 1.6, impulse = 12.0})
	_add(&"shotgun", "Scattergun", C.WEAPON, 24, 90, 75, "Brutal up close.",
		{kind = &"hitscan", trigger = &"primary", fx = &"pellet", damage = 8.0, interval = 0.9,
		spread = 6.0, pellets = 9, range = 24.0, energy = 14.0, impulse = 45.0})
	_add(&"laser", "Laser", C.WEAPON, 20, 65, 85, "Pinpoint beam that eats energy.",
		{kind = &"hitscan", trigger = &"primary", fx = &"laser", damage = 21.0, interval = 0.35,
		spread = 0.0, pellets = 1, range = 100.0, energy = 7.5, impulse = 0.0})
	_add(&"cannon", "Cannon", C.WEAPON, 48, 130, 120, "Explosive shells with a heavy kick.",
		{kind = &"projectile", trigger = &"primary", fx = &"shell", damage = 60.0, interval = 1.6,
		spread = 0.4, speed = 55.0, gravity = 9.8, radius = 2.0, energy = 22.0, impulse = 700.0, homing = 0.0})
	_add(&"rocket_pod", "Rocket Pod", C.WEAPON, 32, 85, 110, "Seeks a little. Secondary fire.",
		{kind = &"projectile", trigger = &"secondary", fx = &"rocket", damage = 36.0, interval = 1.1,
		spread = 1.5, speed = 30.0, gravity = 0.0, radius = 2.6, energy = 20.0, impulse = 500.0, homing = 1.4})
	_add(&"flamethrower", "Flamethrower", C.WEAPON, 26, 80, 80, "Short range, burns through many parts.",
		{kind = &"cone", trigger = &"primary", fx = &"flame", damage = 6.0, interval = 0.1,
		angle = 14.0, range = 7.0, energy = 1.8})
	_add(&"saw", "Buzz Saw", C.WEAPON, 26, 130, 70, "Always spinning. Shreds on contact.",
		{kind = &"saw", trigger = &"passive", fx = &"saw", damage = 320.0, radius = 0.55})
	_add(&"drum", "Spinner Drum", C.WEAPON, 60, 220, 130, "Hold secondary to spin up, then hit something.",
		{kind = &"drum", trigger = &"secondary", fx = &"drum", damage = 130.0, spinup = 2.5, cooldown = 0.6,
		impulse = 2600.0, energy = 9.0, radius = 0.45}, _box(Vector3i(-1, 0, 0), Vector3i(1, 0, 0)))
	_add(&"hammer", "Hammer", C.WEAPON, 44, 150, 95, "Swings overhead on secondary and smashes through several parts.",
		{kind = &"hammer", trigger = &"secondary", fx = &"hammer", damage = 210.0, interval = 1.2,
		reach = 1.9, impulse = 1200.0, energy = 14.0})
	_add(&"flipper", "Flipper", C.WEAPON, 40, 150, 90, "Launches whatever sits on it.",
		{kind = &"flipper", trigger = &"secondary", fx = &"flipper", damage = 90.0, interval = 1.6,
		reach = 1.4, impulse = 3800.0, energy = 18.0})
	_add(&"spike", "Ram Spike", C.WEAPON, 16, 110, 30, "Damage grows with impact speed.",
		{kind = &"ram", trigger = &"passive", fx = &"ram", damage = 18.0})

	_add(&"battery", "Battery", C.UTILITY, 24, 60, 40, "More energy, faster recharge.",
		{kind = &"battery", energy_max = 60.0, energy_regen = 8.0})
	_add(&"shield", "Shield Emitter", C.UTILITY, 28, 70, 110, "Absorbs damage, then has to recharge.",
		{kind = &"shield", capacity = 120.0, recharge = 12.0, delay = 4.0})
	_add(&"repair", "Repair Unit", C.UTILITY, 22, 60, 90, "Slowly mends surviving parts.",
		{kind = &"repair", rate = 7.0, energy = 4.0})
	_add(&"gyro", "Gyro", C.UTILITY, 20, 60, 35, "Resists tipping and rights you faster.",
		{kind = &"gyro", torque = 2500.0})
