class_name BuilderView
extends Node3D
## Draws the design on the platform: parts, ghost, hover highlight and loose parts in red.

const GHOST_SHADER := """
shader_type spatial;
render_mode blend_mix, unshaded, shadows_disabled, cull_back;
uniform vec4 tint : source_color = vec4(0.3, 0.9, 0.5, 1.0);
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.5);
	float light = 0.55 + 0.45 * clamp(dot(NORMAL, normalize(vec3(0.4, 0.8, 0.5))), 0.0, 1.0);
	ALBEDO = tint.rgb * light + tint.rgb * rim * 0.6;
	ALPHA = 0.5 + rim * 0.4;
}
"""

var _nodes: Dictionary[String, Node3D] = {}
## Blueprint index -> node.
var _by_index: Array[Node3D] = []
var _colors: Array[Color] = []
var _loose := PackedInt32Array()
var _hovered := PackedInt32Array()
var _hover_overlay: StandardMaterial3D
var _loose_overlay: StandardMaterial3D
var _ghost_good: ShaderMaterial
var _ghost_bad: ShaderMaterial
var _ghosts: Array[Node3D] = [null, null]
var _ghost_id: StringName
var _outline: MeshInstance3D
var _outline_material: StandardMaterial3D
var _loose_outline: MeshInstance3D
var _time := 0.0


func _ready() -> void:
	_hover_overlay = _overlay(Color(1, 1, 1, 0.22))
	_loose_overlay = _overlay(Color(1.0, 0.0, 0.1, 0.6))
	var shader := Shader.new()
	shader.code = GHOST_SHADER
	_ghost_good = ShaderMaterial.new()
	_ghost_good.shader = shader
	_ghost_good.set_shader_parameter(&"tint", UiTheme.GOOD)
	_ghost_bad = ShaderMaterial.new()
	_ghost_bad.shader = shader
	_ghost_bad.set_shader_parameter(&"tint", UiTheme.BAD)
	_outline_material = StandardMaterial3D.new()
	_outline_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_outline_material.albedo_color = Color.WHITE
	_outline = MeshInstance3D.new()
	_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_outline)
	_loose_outline = MeshInstance3D.new()
	_loose_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var red := _outline_material.duplicate() as StandardMaterial3D
	red.albedo_color = UiTheme.BAD
	_loose_outline.material_override = red
	add_child(_loose_outline)


## Loose parts pulse, so they stand out on a red robot too.
func _process(delta: float) -> void:
	_time += delta
	if not _loose.is_empty():
		_loose_overlay.albedo_color.a = 0.55 + 0.3 * sin(_time * 5.0)


static func _overlay(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	return material


## Reuses the nodes of parts that did not change, so edits stay cheap on big robots.
func show_design(bp: RobotBlueprint, loose: PackedInt32Array, animate := true) -> void:
	if bp.colors != _colors:
		_colors = bp.colors.duplicate()
		for key in _nodes:
			_nodes[key].queue_free()
		_nodes.clear()
		animate = false
	var old := _nodes
	_nodes = {}
	_by_index.clear()
	_hovered.clear()
	_outline.mesh = null
	for part in bp.parts:
		var key := "%s %s %d %d" % [part.id, part.cell, part.rot, part.paint]
		var node: Node3D = old.get(key)
		if node == null:
			node = PartVisuals.build(part.id, bp.colors, part.paint)
			node.transform = part.transform()
			add_child(node)
			if animate:
				_pop(node)
		old.erase(key)
		_nodes[key] = node
		_by_index.append(node)
	for key in old:
		old[key].queue_free()
	_loose = loose
	for i in _by_index.size():
		_set_overlay(_by_index[i], _loose_overlay if loose.has(i) else null)
	_loose_outline.mesh = _boxes(bp, loose)


func highlight(bp: RobotBlueprint, indices: PackedInt32Array, color: Color) -> void:
	if indices == _hovered and _outline_material.albedo_color == color:
		return
	for i in _hovered:
		if i < _by_index.size():
			_set_overlay(_by_index[i], _loose_overlay if _loose.has(i) else null)
	_hovered = indices.duplicate()
	_outline_material.albedo_color = color
	_hover_overlay.albedo_color = Color(color, 0.2)
	if indices.is_empty():
		_outline.mesh = null
		return
	for i in indices:
		_set_overlay(_by_index[i], _hover_overlay)
	_outline.mesh = _boxes(bp, indices)
	_outline.material_override = _outline_material


## Wire boxes around the space these parts fill.
static func _boxes(bp: RobotBlueprint, indices: PackedInt32Array) -> Mesh:
	if indices.is_empty():
		return null
	var lines := SurfaceTool.new()
	lines.begin(Mesh.PRIMITIVE_LINES)
	for i in indices:
		var bounds := bp.parts[i].def().local_aabb().grow(0.01)
		var place := bp.parts[i].transform()
		for a in 8:
			for bit: int in [1, 2, 4]:
				if a & bit == 0:
					lines.add_vertex(place * bounds.get_endpoint(a))
					lines.add_vertex(place * bounds.get_endpoint(a | bit))
	return lines.commit()


## Null hides the ghost.
func show_ghost(plan: BuilderModel.Plan) -> void:
	if plan == null:
		for ghost in _ghosts:
			if ghost != null:
				ghost.visible = false
		return
	if _ghost_id != plan.main.id:
		_ghost_id = plan.main.id
		for i in 2:
			if _ghosts[i] != null:
				_ghosts[i].queue_free()
			_ghosts[i] = PartVisuals.build(_ghost_id, _white())
			_quiet(_ghosts[i])
			add_child(_ghosts[i])
	var material := _ghost_good if plan.error == "" else _ghost_bad
	var parts: Array[RobotBlueprint.Placement] = [plan.main, plan.twin]
	for i in 2:
		_ghosts[i].visible = parts[i] != null
		if parts[i] != null:
			# A hair larger than the real part, so that it shows where it overlaps one.
			_ghosts[i].transform = parts[i].transform().scaled_local(Vector3.ONE * 1.015)
			for mesh in _geometry(_ghosts[i]):
				mesh.material_override = material


static func _white() -> Array[Color]:
	return [Color.WHITE, Color.WHITE, Color.WHITE]


static func _geometry(node: Node3D) -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	if node is GeometryInstance3D:
		out.append(node)
	out.append_array(node.find_children("*", "GeometryInstance3D", true, false))
	return out


static func _quiet(node: Node3D) -> void:
	for mesh in _geometry(node):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mesh is GPUParticles3D or mesh is CPUParticles3D:
			mesh.visible = false
	for light in node.find_children("*", "Light3D", true, false):
		(light as Light3D).visible = false


static func _set_overlay(node: Node3D, material: Material) -> void:
	for mesh in _geometry(node):
		mesh.material_overlay = material


func _pop(node: Node3D) -> void:
	var full := node.transform
	node.transform = full.scaled_local(Vector3.ONE * 0.7)
	var tween := node.create_tween()
	tween.tween_method(func(size: float) -> void: node.transform = full.scaled_local(Vector3.ONE * size),
		0.7, 1.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
