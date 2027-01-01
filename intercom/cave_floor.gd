extends MeshInstance3D

# Reuse the translucent plan meshes as a low-resolution light mask.
# Draw it once after a change, never once per eye or per camera movement.
@onready var _view := $"../SpatialView"
@onready var _mask: SubViewport = $Footprint
@onready var _camera: Camera3D = $Footprint/Projection/Camera
var _revision := -1
var _build := -1
var _next_update := 0
var _baked_bounds := AABB()
var _baked_points := 0
var _baked_groups: Array[AABB] = []

func _ready() -> void:
	process_priority = 20
	$Footprint/Glow.texture = $Footprint/Projection.get_texture()
	material_override.set_shader_parameter("footprint", _mask.get_texture())

func _process(_delta: float) -> void:
	if _build == _view._builds and _revision == _view._revision:
		return
	var now := Time.get_ticks_msec()
	if _build == _view._builds and now < _next_update:
		return
	var rebuild: bool = _build != _view._builds
	_build = _view._builds
	_revision = _view._revision
	_next_update = now + 500
	var box: AABB = _view._bounds()
	visible = box.size != Vector3.ZERO
	if not visible:
		_baked_groups.clear()
		return
	# Compare against the last bake so small edits can accumulate. Read only
	# the existing group bounds and vertex counts, never the triangle arrays.
	var groups: Array[AABB] = []
	var points := 0
	for layer in _view._layers:
		for group in layer._surfaces._groups:
			points += group.count
			if group.node.mesh:
				groups.append(group.node.global_transform * group.node.mesh.get_aabb())
	var threshold := _camera.size / float(_mask.size.x)
	# Master controls centreline masking. A master can also contain passages.
	# Count hidden detail too, but exclude centreline-only layers and the
	# diagnostic plane used for geometry without a known height.
	var low := INF
	for layer in _view._layers:
		if not is_instance_valid(layer._source):
			continue
		if layer._paths._by_id.is_empty() and layer._surfaces._by_id.is_empty():
			continue
		var heights: Dictionary = layer._source._state.doc.heights
		if not heights.is_empty():
			low = minf(low, layer.global_position.y + heights.values().min() * 0.1)
	if not is_finite(low):
		low = _view.global_position.y + minf(_view._low, box.position.y)
	var bounds: AABB = _view.global_transform * box
	if not rebuild and groups.size() == _baked_groups.size() and abs(points - _baked_points) < 120 \
			and low - global_position.y >= 16.0 and not _moved(bounds, _baked_bounds, threshold):
		var changed := false
		for i in groups.size():
			if _moved(groups[i], _baked_groups[i], threshold):
				changed = true
				break
		if not changed:
			return
	_baked_groups = groups
	_baked_points = points
	_baked_bounds = bounds
	for layer in _view._layers:
		get_parent()._sync_passages(layer)
	var centre: Vector3 = _view.to_global(box.get_center())
	var span := maxf(box.size.x, box.size.z) + 200.0
	global_position = Vector3(centre.x, low - 24.0, centre.z)
	get_parent()._wash_material.set_shader_parameter("floor_y", global_position.y)
	mesh.size = Vector2.ONE * (span + 5000.0)
	_camera.global_position = centre + Vector3.UP * (box.size.y * 0.5 + 10.0)
	_camera.far = box.size.y + 20.0
	_camera.size = span
	material_override.set_shader_parameter("centre", Vector2(centre.x, centre.z))
	material_override.set_shader_parameter("span", span)
	$Footprint/Projection.render_target_update_mode = SubViewport.UPDATE_ONCE
	_mask.render_target_update_mode = SubViewport.UPDATE_ONCE

func _moved(a: AABB, b: AABB, threshold: float) -> bool:
	return a.position.distance_to(b.position) >= threshold or a.end.distance_to(b.end) >= threshold
