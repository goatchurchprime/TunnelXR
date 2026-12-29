extends SceneTree

# Offline with the Expo checkout. No files are saved.
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	create_timer(55).timeout.connect(func(): push_error("Progressive trial timed out"); quit(1))
	var main = load("res://IntercomDesktop.tscn").instantiate()
	root.add_child(main)
	await main.get_node("SketchLink")._editor._load_file(OS.get_environment("HOME").path_join("data/cuccexpo/drawings/290/fishfacerazor3.xml"))
	var link = main.get_node("SketchLink")
	var editor = link._editor
	var world = main.get_node("WorldFrame")
	var view = world.get_node("SpatialView")
	var origin = main.get_node("XRSystem/XROrigin3D")
	while not view._building:
		await process_frame
	var first = editor.get_node("%sketches")._editing
	var old = view._building
	editor.dialog.file_selected.emit(OS.get_environment("HOME").path_join("data/cuccexpo/drawings/290/290fishfacearea3_upper-post2023expo.xml"))
	while world._sources.size() != 2:
		await process_frame
	assert(old._cancelled and not world._source and view._layers.is_empty())
	editor._switch_sketch(first)
	var station = editor.document.paths.filter(func(p): return p.tail == world._STATION)[0]
	editor._clear_selection()
	editor._change_style(1)
	editor._draw_click(station.points[0], station.start, false, false)
	editor._draw_click(station.points[0] + Vector2(18, -13), -1, true, false)
	var id = editor.document.paths.back()._path_id
	while not world._source:
		await process_frame
	assert(view._layers.size() == 2 and view._builds == 1)
	var fish = view._layers.filter(func(layer): return layer._source == world._source)[0]
	assert(fish._paths._by_id.has(id))
	# Claw Crane is still at its surveyed Expo position after changing world origin.
	var grid = world._origin
	var expo = world._spawn + Vector3(grid[0] - 411411.5, grid[2] - 1512.62, 5282534.0 - grid[1])
	assert(expo.distance_to(Vector3(-431.851, -32.54, -266.6085)) < 0.01)
	assert(fish.to_global(fish._stations[world._STATION]).distance_to(world._spawn) < 0.01)
	for i in 6:
		await process_frame
	assert(is_equal_approx(editor.camera.size, 10.0))
	print("PASS superseding initial drawing, edit during staging and first focus")
	editor._back()
	for i in 8:
		await process_frame
	assert(not fish._paths._by_id.has(id))
	origin.global_position += Vector3(10, 0, 10)
	var pos = origin.global_position
	world._build_progressive()
	var budget = view._building
	for i in 10:
		await process_frame
	assert(fish.is_visible_in_tree())
	link._drawing.get_node("%Refresh").pressed.emit()
	assert(budget._cancelled and view._builds == 2 and not is_instance_valid(fish))
	for i in 12:
		await process_frame
	assert(origin.global_position.distance_to(pos) < 0.02 and view._builds == 2)
	for layer in view._layers:
		assert(layer.get_node("Areas").material_override.shader.resource_path.ends_with("sunlit_areas.gdshader"))
		assert(layer.get_node("Areas/PlanPassages").mesh == layer.get_node("Areas").mesh)
	assert(world.get_node("CaveFloor").visible)
	print("PASS synchronous cancellation, stable origin, sunlight, plan wash and floor")
	world._build_progressive()
	budget = view._building
	var departing = world._sources.back()
	departing.get_parent().remove_child(departing)
	while view._building or world._sources.size() != 1:
		await process_frame
	assert(budget._cancelled and view._layers.size() == 1 and view._builds == 3)
	print("PASS removed secondary during staging")
	for i in 12:
		await process_frame
	var window = link._drawing.get_node("SpatialWindow")
	# Let the headless window lay out its canvas before installing labels.
	window.show()
	for i in 4:
		await process_frame
	window._open(editor.get_node("%OpenSketches"), [])
	for i in 5:
		await process_frame
	window._centre = world._spawn - view.global_position
	window.get_node("%Camera").size = 10.0
	window._pose()
	var overlay = window.get_node("%Overlay")
	overlay._station(overlay.size * 0.5)
	assert(overlay._picks[0].name == world._STATION)
	print("PASS spatial station pick ", overlay._picks[0].name)
	departing.free()
	quit()
