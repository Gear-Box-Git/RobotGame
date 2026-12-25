class_name Thumbnailer
extends Node
## Renders small pictures of parts and robots, one per frame, and keeps them for the whole run.

const SIZE := 256

static var _cache: Dictionary[String, Texture2D] = {}

var _jobs: Array[Dictionary] = []
var _busy := false
var _viewport: SubViewport
var _camera: Camera3D
var _enabled := DisplayServer.get_name() != "headless"


func _ready() -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i.ONE * SIZE
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_camera = Camera3D.new()
	_camera.fov = 28.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c4d0e8")
	env.ambient_light_energy = 1.15
	_camera.environment = env
	_viewport.add_child(_camera)
	for setup: Array in [[Vector3(-45, 160, 0), 1.5, Color("fff2e0")], [Vector3(-20, -70, 0), 0.9, Color("a9c4ff")],
			[Vector3(-35, 40, 0), 1.0, Color("dfe8ff")]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = setup[0]
		light.light_energy = setup[1]
		light.light_color = setup[2]
		_viewport.add_child(light)


## Puts the picture into `target`, now or as soon as it is rendered.
func part(id: StringName, target: TextureRect) -> void:
	_request(String(id), func() -> Node3D: return PartVisuals.build(id, RobotBlueprint.new().colors), target)


func robot(bp: RobotBlueprint, target: TextureRect) -> void:
	var look := bp.to_dict()
	look.erase("name")
	_request("robot %d" % look.hash(), func() -> Node3D: return PartVisuals.build_robot(bp), target, true)


func _request(key: String, maker: Callable, target: TextureRect, urgent := false) -> void:
	if _cache.has(key):
		target.texture = _cache[key]
	elif _enabled:
		# The list of robots covers the parts, so its pictures go first.
		var place := _jobs.size()
		while urgent and place > 0 and not _jobs[place - 1].urgent:
			place -= 1
		_jobs.insert(place, {key = key, maker = maker, target = target, urgent = urgent})


func _process(_delta: float) -> void:
	if not _busy and not _jobs.is_empty():
		_render(_jobs.pop_front())


func _render(job: Dictionary) -> void:
	# The list it was for may be closed by now.
	if not is_instance_valid(job.target):
		return
	if not _cache.has(job.key):
		_busy = true
		var model: Node3D = (job.maker as Callable).call()
		_viewport.add_child(model)
		_frame(model)
		# The new camera position reaches the renderer one frame later.
		await get_tree().process_frame
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var image := _viewport.get_texture().get_image()
		model.queue_free()
		_busy = false
		if image == null or image.is_empty():
			return
		image = _crop(image)
		image.generate_mipmaps()
		_cache[job.key] = ImageTexture.create_from_image(image)
	if is_instance_valid(job.target):
		(job.target as TextureRect).texture = _cache[job.key]


## Cuts away the empty border, because bounding boxes overestimate round parts.
static func _crop(image: Image) -> Image:
	var used := image.get_used_rect()
	if used.size.x < 8 or used.size.y < 8:
		return image
	var side := maxi(used.size.x, used.size.y) + 12
	var out := Image.create_empty(side, side, false, image.get_format())
	out.blit_rect(image, used, (Vector2i.ONE * side - used.size) / 2)
	return out


func _frame(model: Node3D) -> void:
	var points := PackedVector3Array()
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var bounds := mesh.get_aabb()
		var place := mesh.global_transform
		for i in 8:
			points.append(place * bounds.get_endpoint(i))
	if points.is_empty():
		points = [-Vector3.ONE * 0.25, Vector3.ONE * 0.25]
	# Front, right and above: the view the camera of the workshop starts from.
	var basis := Basis.looking_at(Vector3(-0.75, -0.55, 1.0))
	var low := Vector3.INF
	var high := -Vector3.INF
	for point in points:
		var seen := point * basis
		low = low.min(seen)
		high = high.max(seen)
	var size := maxf(high.x - low.x, high.y - low.y)
	var distance := size * 0.54 / tan(deg_to_rad(_camera.fov / 2.0)) + (high.z - low.z) * 0.5
	_camera.near = 0.02
	_camera.transform = Transform3D(basis, basis * ((low + high) * 0.5 + Vector3(0, 0, distance)))
