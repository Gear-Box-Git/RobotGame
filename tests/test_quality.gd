extends TestCase

var _kept: Dictionary = {}


func _keep(keys: Array[String]) -> void:
	for key in keys:
		_kept[key] = Settings.value(key)


func _restore() -> void:
	for key: String in _kept:
		Settings.put(key, _kept[key])
	_kept.clear()


func test_every_level_applies_live_and_comes_back() -> void:
	_keep(["graphics", "shadows"])
	SettingsApply.install(get_tree())
	Settings.put("shadows", true)
	Settings.put("graphics", Quality.HIGH)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	add_child(world)
	# Arenas finish their environment after adding it.
	world.environment.ssao_enabled = true
	world.environment.glow_enabled = true
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)
	var lamp := SpotLight3D.new()
	lamp.shadow_enabled = true
	add_child(lamp)
	var dust := GPUParticles3D.new()
	add_child(dust)
	await get_tree().process_frame
	await get_tree().process_frame
	check(world.environment.ssao_enabled and world.environment.glow_enabled, "high keeps everything")
	Settings.put("graphics", Quality.LOW)
	check(not world.environment.ssao_enabled and not world.environment.glow_enabled, "low drops SSAO and glow")
	check(sun.shadow_enabled and not lamp.shadow_enabled, "only the sun casts shadows on low")
	check_eq(sun.directional_shadow_mode, DirectionalLight3D.SHADOW_ORTHOGONAL)
	check(is_equal_approx(sun.directional_shadow_max_distance, 54.0), "shorter shadows")
	check(is_equal_approx(dust.amount_ratio, 0.5), "fewer particles")
	check_eq(get_tree().root.msaa_3d, Viewport.MSAA_DISABLED)
	check(get_tree().root.scaling_3d_scale < 1.0, "smaller picture")
	var late := WorldEnvironment.new()
	late.environment = Environment.new()
	late.environment.glow_enabled = true
	add_child(late)
	await get_tree().process_frame
	await get_tree().process_frame
	check(not late.environment.glow_enabled, "an environment added later")
	Settings.put("graphics", Quality.HIGH)
	check(world.environment.ssao_enabled and late.environment.glow_enabled and not late.environment.ssao_enabled, "back as designed")
	check(lamp.shadow_enabled and is_equal_approx(sun.directional_shadow_max_distance, 90.0), "shadows are back")
	check_eq(sun.directional_shadow_mode, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
	check(is_equal_approx(dust.amount_ratio, 1.0), "particles are back")
	_restore()
	for node: Node in [world, late, sun, lamp, dust]:
		node.queue_free()


func test_a_damaged_setting_does_no_harm() -> void:
	_keep(["graphics"])
	Settings.put("graphics", 99)
	check_eq(Quality.level(), Quality.HIGH)
	Settings.put("graphics", -4)
	check_eq(Quality.level(), Quality.LOW)
	_restore()


func test_particle_share_limits_pools_and_amounts() -> void:
	var emitters := FxEmitters.new()
	add_child(emitters)
	emitters.set_share(0.5)
	for i in 20:
		emitters.burst(FxEmitters.FIRE, Vector3.ZERO)
	check_eq(emitters.active_count(), 4, "half of the eight emitters")
	emitters.set_share(1.0)
	for i in 20:
		emitters.burst(FxEmitters.FIRE, Vector3.ZERO)
	check_eq(emitters.active_count(), 8)
	emitters.queue_free()


func test_controls_card_lists_what_the_robot_has() -> void:
	var robot := Robot.create(Presets.all()[0], 1, "Robot", false)
	var texts := HudControls.rows(robot).map(func(row: Array) -> String: return row[1])
	check_eq(texts, ["Drive", "Aim", "Machine Gun", "Flip back upright"])
	robot.free()


func _camera_behind(wall_distance: float) -> OrbitCamera:
	var wall := StaticBody3D.new()
	wall.name = "Wall"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 40, 1)
	shape.shape = box
	wall.add_child(shape)
	wall.position.z = wall_distance + 0.5
	add_child(wall)
	var robot := Robot.create(Presets.all()[0], 1, "Robot", false)
	robot.name = "Target"
	add_child(robot)
	var camera := OrbitCamera.new()
	add_child(camera)
	await physics_frames(3)
	camera.attach(robot)
	for i in 90:
		camera.update(1.0 / 60.0)
	return camera


func test_camera_rises_over_the_robot_at_a_wall() -> void:
	var camera := await _camera_behind(1.6)
	check(camera.global_position.z < 1.6, "stays in front of the wall")
	var squeezed := camera.global_position.y
	get_node(^"Wall").free()
	await physics_frames(2)
	for i in 240:
		camera.update(1.0 / 60.0)
	check(camera._squeeze < 0.05, "comes back down")
	# Looking down from farther back is higher too, so compare the point it looks from.
	check(squeezed > camera._pivot.y + 0.5, "looks over the robot from above")
	get_node(^"Target").free()
	camera.free()
