class_name PartCatalog
## Every part in the game. Numbers live here and nowhere else.
##
## Shared stats keys:
##   kind     behaviour name          trigger  "primary", "secondary" or "passive"
##   fx       effect/sound name       energy   energy per shot (or per second when held)
## Some weapons: pierce = parts one shot can break through, lob = fires in a high arc,
## drain = energy taken from the target, flat = a drum lying down. A projectile with `sense` is a
## mine: it sticks where it lands, arms after `arming` seconds, goes off when an enemy comes that
## close and lasts `lasts` seconds. One launcher keeps at most `limit` of them.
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
		{kind = &"structure", sloped = true})

	_add(&"slab", "Armor Slab", C.STRUCTURE, 100, 400, 60, "Three cells of solid plate. Blows stop here.",
		{kind = &"structure"}, _box(Vector3i(-1, 0, 0), Vector3i(1, 0, 0)), true)
	_add(&"plow", "Plow", C.STRUCTURE, 58, 310, 46, "A wedge three cells wide. Mount it on the nose.",
		{kind = &"structure", sloped = true}, _box(Vector3i(-1, 0, 0), Vector3i(1, 0, 0)))

	_add(&"wheel_small", "Small Wheel", C.MOBILITY, 12, 80, 30, "Quick and light.",
		{kind = &"wheel", radius = 0.34, force = 1500.0, speed = 17.0, grip = 1.0, load = 160.0})
	_add(&"wheel_large", "Large Wheel", C.MOBILITY, 34, 170, 60, "Climbs over debris and carries weight.",
		{kind = &"wheel", radius = 0.75, force = 2800.0, speed = 14.0, grip = 1.15, load = 340.0},
		_box(Vector3i(-1, 0, -1), Vector3i(1, 0, 1)))
	_add(&"track", "Track", C.MOBILITY, 70, 240, 95, "Slow, tough, very strong grip.",
		{kind = &"track", radius = 0.3, force = 4800.0, speed = 9.5, grip = 1.6, load = 600.0},
		_box(Vector3i(0, 0, -2), Vector3i(0, 0, 2)))
	_add(&"hover_pad", "Hover Pad", C.MOBILITY, 16, 65, 50, "Floats. Mount it facing the ground.",
		{kind = &"hover", height = 0.9, force = 950.0, speed = 19.0, load = 170.0})
	_add(&"lift_fan", "Lift Fan", C.MOBILITY, 46, 180, 115, "Floats heavy robots. Mount it facing the ground.",
		{kind = &"hover", height = 1.0, force = 2500.0, speed = 16.0, load = 480.0},
		_box(Vector3i(-1, 0, -1), Vector3i(1, 0, 1)))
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
		{kind = &"projectile", trigger = &"primary", fx = &"shell", damage = 54.0, interval = 1.6,
		spread = 0.4, speed = 55.0, gravity = 9.8, radius = 2.0, energy = 22.0, impulse = 700.0, homing = 0.0})
	_add(&"rocket_pod", "Rocket Pod", C.WEAPON, 32, 85, 110, "Seeks a little. Secondary fire.",
		{kind = &"projectile", trigger = &"secondary", fx = &"rocket", damage = 36.0, interval = 1.1,
		spread = 1.5, speed = 30.0, gravity = 0.0, radius = 2.6, energy = 20.0, impulse = 500.0, homing = 1.4})
	_add(&"railgun", "Railgun", C.WEAPON, 52, 95, 150, "Punches through everything in line. Secondary zooms if it is your only weapon.",
		{kind = &"hitscan", trigger = &"primary", fx = &"rail", damage = 165.0, interval = 2.2,
		spread = 0.0, pellets = 1, range = 120.0, energy = 30.0, impulse = 600.0, pierce = 5, turn = 110.0,
		scope = true})
	_add(&"plasma", "Plasma Repeater", C.WEAPON, 26, 80, 90, "Slow bolts that splash. Lead your target.",
		{kind = &"projectile", trigger = &"primary", fx = &"plasma", damage = 19.0, interval = 0.35,
		spread = 1.0, speed = 42.0, gravity = 0.0, radius = 1.2, energy = 4.5, impulse = 60.0, homing = 0.0})
	_add(&"mortar", "Mortar", C.WEAPON, 46, 120, 110, "Lobs bombs over cover. Secondary fire.",
		{kind = &"projectile", trigger = &"secondary", fx = &"mortar", damage = 130.0, interval = 2.0,
		spread = 1.0, speed = 30.0, gravity = 30.0, lob = true, radius = 3.6, energy = 16.0, impulse = 800.0, homing = 0.0})
	_add(&"mine_layer", "Mine Layer", C.WEAPON, 34, 110, 85, "Throws mines that wait for a visitor. Secondary fire.",
		{kind = &"projectile", trigger = &"secondary", fx = &"mine", damage = 110.0, interval = 1.8,
		spread = 2.0, speed = 13.0, gravity = 14.0, radius = 2.6, energy = 16.0, impulse = 900.0, homing = 0.0,
		sense = 1.2, arming = 0.7, lasts = 25.0, limit = 5})
	_add(&"tesla", "Tesla Coil", C.WEAPON, 30, 95, 95, "Arcs to anything close, no aiming. Drains energy too.",
		{kind = &"arc", trigger = &"primary", fx = &"arc", damage = 17.0, interval = 0.4,
		range = 5.5, energy = 7.5, drain = 3.0})
	_add(&"flamethrower", "Flamethrower", C.WEAPON, 26, 80, 80, "Short range, burns through many parts.",
		{kind = &"cone", trigger = &"primary", fx = &"flame", damage = 6.0, interval = 0.1,
		angle = 14.0, range = 7.0, energy = 1.8})
	_add(&"saw", "Buzz Saw", C.WEAPON, 26, 130, 70, "Always spinning. Shreds on contact.",
		{kind = &"saw", trigger = &"passive", fx = &"saw", damage = 360.0, radius = 0.55})
	_add(&"drum", "Spinner Drum", C.WEAPON, 60, 220, 130, "Hold secondary to spin up, then hit something.",
		{kind = &"drum", trigger = &"secondary", fx = &"drum", damage = 150.0, spinup = 2.5, cooldown = 0.6,
		impulse = 2600.0, energy = 7.0, radius = 0.45}, _box(Vector3i(-1, 0, 0), Vector3i(1, 0, 0)))
	_add(&"blade", "Spinner Blade", C.WEAPON, 64, 210, 140, "A flat bar that hits all around. Hold secondary to spin it.",
		{kind = &"drum", trigger = &"secondary", fx = &"blade", damage = 160.0, spinup = 3.0, cooldown = 0.6,
		impulse = 2400.0, energy = 7.0, radius = 0.95, flat = true}, _box(Vector3i(-1, 0, -1), Vector3i(1, 0, 1)))
	_add(&"hammer", "Hammer", C.WEAPON, 44, 150, 95, "Swings overhead on secondary and smashes through several parts.",
		{kind = &"hammer", trigger = &"secondary", fx = &"hammer", damage = 260.0, interval = 1.0,
		reach = 2.0, impulse = 1200.0, energy = 12.0})
	_add(&"flipper", "Flipper", C.WEAPON, 40, 150, 90, "Launches whatever sits on it.",
		{kind = &"flipper", trigger = &"secondary", fx = &"flipper", damage = 150.0, interval = 1.4,
		reach = 1.5, impulse = 3800.0, energy = 14.0})
	_add(&"spike", "Ram Spike", C.WEAPON, 16, 110, 30, "Damage grows with impact speed.",
		{kind = &"ram", trigger = &"passive", fx = &"ram", damage = 18.0})

	_add(&"battery", "Battery", C.UTILITY, 24, 60, 40, "More energy, faster recharge.",
		{kind = &"battery", energy_max = 60.0, energy_regen = 8.0})
	_add(&"reactor", "Reactor", C.UTILITY, 48, 85, 90, "Recharges very fast but stores little.",
		{kind = &"battery", energy_max = 20.0, energy_regen = 21.0})
	_add(&"shield", "Shield Emitter", C.UTILITY, 28, 70, 110, "Absorbs damage, then has to recharge.",
		{kind = &"shield", capacity = 120.0, recharge = 12.0, delay = 4.0})
	_add(&"repair", "Repair Unit", C.UTILITY, 22, 60, 90, "Slowly mends surviving parts.",
		{kind = &"repair", rate = 7.0, energy = 4.0})
	_add(&"gyro", "Gyro", C.UTILITY, 20, 60, 35, "Resists tipping and rights you faster.",
		{kind = &"gyro", torque = 2500.0})
