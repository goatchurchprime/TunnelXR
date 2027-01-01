extends Node3D

# SpatialView consumes the same OpenSketch nodes as the tablet.
const _STATION := "1623.290.claw_crane.3"

@onready var _main := get_node("/root/Main")
@onready var _session := _main.get_node("Intercom")
@onready var _xr := _main.get_node_or_null("XRSystem")
var _spawn: Vector3
var _origin := PackedFloat64Array()
# _source is the published anchor. Pair launch and plan tracking wait for it.
# _sources is the requested set, including any unpublished replacement.
var _source: Node
var _sources := []
var _master: Node
var _by_subset := false
var _wash_material: ShaderMaterial
var _last_payload := -1
var _quiet_since := 0

func _ready() -> void:
	# Opt into the same pitch geometry as TunnelX's spatial observer.
	$SpatialView._pitch_preview = true
	if _xr and not (_xr.has_method(&"begin_stall_section") and _xr.has_method(&"end_stall_section")):
		_xr = null
	# Keep a neutral fill on faces turned away from the sun and on the
	# transparent overhead view. Leave the shared world resource untouched.
	var sky := $CaveEnvironment/WorldEnvironment as WorldEnvironment
	var env := sky.environment.duplicate() as Environment
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.92, 0.95, 1.0)
	env.ambient_light_energy = 0.06
	sky.environment = env
	# Give mipmapped billboard text a softer contrast border against the sky.
	var template: Label3D = $SpatialView/Labels/Template
	template.outline_size = 16
	template.outline_modulate = Color(0.015, 0.022, 0.036, 0.86)

func _process(_delta: float) -> void:
	_sync_drawings()
	if not _session.desktop_mode:
		_update_highlights(_main.get_node("SketchLink"))

func _update_highlights(link) -> void:
	if link._peers.is_empty() or not is_instance_valid(_source) or $SpatialView._building:
		$SpatialView.highlight_changes = false
		_quiet_since = 0
	elif not $SpatialView.highlight_changes:
		if link._received != _last_payload or not _quiet_since:
			_last_payload = link._received
			_quiet_since = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - _quiet_since >= 500:
			$SpatialView.highlight_changes = true

func _sync_drawings() -> void:
	var link := _main.get_node("SketchLink")
	var editor: Node = link._editor
	var requested := []
	for source in editor.get_node("%OpenSketches").get_children():
		var doc = source._state.doc
		if not doc.paths.is_empty():
			requested.append(source)
	var sketches = editor.get_node("%sketches")
	var master: Node = sketches._master if sketches._master in requested else null
	if _by_subset != sketches._by_subset:
		_by_subset = sketches._by_subset
		for layer in $SpatialView._layers:
			layer.get_node("Areas").material_override.set_shader_parameter("by_depth", not _by_subset)
	_sync_visibility()
	if requested == _sources and master == _master:
		return
	_sources = requested
	_master = master
	var button: Button = link._drawing.get_node("%Refresh")
	if not is_instance_valid(_source) or _source not in requested:
		_source = null
	if requested.is_empty():
		_origin.clear()
		button.hide()
		$SpatialView.rebuild_progressive([], null)
		return
	if not button.pressed.is_connected(_refresh):
		button.pressed.connect(_refresh)
	button.show()
	_build_progressive()

func _sync_visibility() -> void:
	var changed := false
	for layer in $SpatialView._layers:
		if is_instance_valid(layer._source) and layer.visible != layer._source._state.shown:
			layer.visible = layer._source._state.shown
			changed = true
	if changed:
		$SpatialView._mask()
		$CaveFloor._build = -1

func _unhandled_key_input(event: InputEvent) -> void:
	if _sources and not _session.desktop_mode and event.pressed and not event.echo and event.keycode == KEY_R:
		_refresh()

func _build_progressive() -> void:
	var sources := _sources.duplicate()
	var master := _master
	var started := Time.get_ticks_msec()
	print("Survey staging unix_ms=", int(Time.get_unix_time_from_system()*1000), " layers=", sources.size())
	if not await $SpatialView.rebuild_progressive(sources, master):
		return
	if master != _master or sources != _sources:
		return
	_publish(started, "progressive")

# Manual Refresh remains the synchronous comparison, also cancelling staging.
func _refresh() -> void:
	if not _sources:
		return
	for item in _sources:
		if not is_instance_valid(item) or not item.is_inside_tree():
			return
	var started := Time.get_ticks_msec()
	if _xr:
		_xr.begin_stall_section(&"sketch.rebuild")
	$SpatialView._rebuild(_sources.duplicate(), _master)
	if _xr:
		_xr.end_stall_section()
	_publish(started, "sync")

func _publish(started: int, mode: String) -> void:
	# TunnelX orders its layers for masking. The shared catalogue, including
	# the late-join snapshot, keeps opening order regardless of the Master.
	var admitted := {}
	for layer in $SpatialView._layers:
		admitted[layer._source] = layer
	var anchor: Node3D
	for candidate in _sources:
		if admitted.has(candidate):
			anchor = admitted[candidate]
			break
	if not anchor:
		_source = null
		_origin.clear()
		return
	var switching: bool = is_instance_valid(_source) and _source != anchor._source
	var place := not is_instance_valid(_source) or switching
	if place:
		_source = anchor._source
		_origin = _source._state.doc.offset.duplicate()
	# Each layer already includes its displacement from the view origin.
	# Narrow only the difference and keep local drawings at zero.
	var grid: PackedFloat64Array = $SpatialView._origin
	$SpatialView.position = Vector3.ZERO if grid == _origin or _origin.size() != 3 or grid.size() != 3 else Vector3(
			grid[0] - _origin[0], grid[2] - _origin[2], _origin[1] - grid[1])
	var start_light := Time.get_ticks_usec()
	if _xr:
		_xr.begin_stall_section(&"sketch.light")
	for layer in $SpatialView._layers:
		_light_layer(layer)
	if _xr:
		_xr.end_stall_section()
	var light_us := Time.get_ticks_usec() - start_light
	_sync_visibility()
	print("Survey published ", mode, " unix_ms=", int(Time.get_unix_time_from_system()*1000),
			" elapsed_ms=", Time.get_ticks_msec() - started, " light_us=", light_us,
			" layers=", $SpatialView._layers.size(), " plan=", _main.get_node("SketchLink")._drawing.is_visible_in_tree())
	if place:
		_present(anchor, switching)

func _light_layer(layer: Node3D) -> void:
	# Keep TunnelX's altitude ramp, but let the scene sun light both sides.
	var areas: MeshInstance3D = layer.get_node("Areas")
	# TunnelX supplies flat normals in every group, including after edits.
	var original: ShaderMaterial = areas.material_override
	var lit := ShaderMaterial.new()
	lit.shader = preload("res://intercom/sunlit_areas.gdshader")
	for key in ["ramp", "low", "span", "pitch_phase"]:
		lit.set_shader_parameter(key, original.get_shader_parameter(key))
	lit.set_shader_parameter("by_depth", not _by_subset)
	areas.material_override = lit
	_sync_passages(layer)
	$CaveEnvironment/Sun.set_layer_mask_value(17, true)
	# Keep the unlit sketch strokes legible without a bright white outline.
	var paths: MeshInstance3D = layer.get_node("Paths")
	var ink := paths.material_override.duplicate() as StandardMaterial3D
	ink.albedo_color = Color(0.38, 0.4, 0.42)
	paths.material_override = ink

# The overhead camera uses a separate transparent pass on layer 18.
# Share the existing meshes, including groups replaced or emptied by edits.
func _sync_passages(layer: Node3D) -> void:
	if not _wash_material:
		_wash_material = ShaderMaterial.new()
		_wash_material.shader = preload("res://intercom/plan_passages.gdshader")
	var areas: MeshInstance3D = layer.get_node("Areas")
	for group in [areas] + areas.get_children():
		if group.name == &"PlanPassages":
			continue
		var wash := group.get_node_or_null("PlanPassages") as MeshInstance3D
		if not wash:
			wash = MeshInstance3D.new()
			wash.name = "PlanPassages"
			wash.layers = 1 << 17
			wash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wash.material_override = _wash_material
			group.add_child(wash)
		if wash.mesh != group.mesh:
			wash.mesh = group.mesh

func _present(anchor: Node3D, switching: bool) -> void:
	var source: Node = anchor._source
	var doc = source._state.doc
	# Look up Claw Crane in the source even if its leg is masked in the view.
	var station := ""
	for leg in doc.paths:
		if leg.style == "centreline" and leg.tail == _STATION and doc.heights.has(leg.start):
			station = _STATION
			var point: Vector2 = leg.points[0]
			_spawn = anchor.to_global(Vector3(point.x, doc.heights[leg.start], point.y) * 0.1)
			break
	if station.is_empty():
		if anchor._stations.is_empty():
			_main.get_node("SketchLink")._hint.text = "No surveyed station for placement"
			return
		station = anchor._stations.keys().front()
		_spawn = anchor.to_global(anchor._stations[station])
	print("Survey spawn ", station, " ", _spawn)
	# Joining players already have a spawn. An incompatible Master moves everyone.
	if switching or multiplayer.multiplayer_peer is OfflineMultiplayerPeer or multiplayer.is_server():
		_xr.origin.global_position = _spawn + Vector3.UP * 0.1
	var drawing: Control = _main.get_node("SketchLink")._drawing
	# Collaboration fits the whole sheet after two layout frames.
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(source) or source != _source or _main.get_node("SketchLink")._editor.document != doc:
		return
	drawing.get_node("%Overlay").button_pressed = true
	drawing._find()
