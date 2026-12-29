extends SceneTree

func _initialize():
	_run.call_deferred()

func _run():
	create_timer(90).timeout.connect(func(): quit(1))
	var main = load("res://IntercomVR.tscn").instantiate()
	root.add_child(main)
	var session = main.get_node("Intercom")
	var link = main.get_node("SketchLink")
	var editor = link._editor
	var world = main.get_node("WorldFrame")
	var view = world.get_node("SpatialView")
	session._open(&"Plan")
	for i in 12: await process_frame
	assert(not editor.document and editor.is_visible_in_tree())
	var files = editor.get_node("%files")
	editor.get_node("%Panels").current_tab = files.get_index()
	for i in 4: await process_frame
	var button = files.get_node("%PickFolder")
	assert(button.is_visible_in_tree())
	var body = session.get_node("Tablet/Pointer")
	var laser = main.get_node("XRSystem/XROrigin3D/XRController3D_right/FunctionPointer")
	var uv = button.get_global_rect().get_center() / body.viewport_size - Vector2(0.5, 0.5)
	var hit = body.to_global(Vector3(uv.x * body.screen_size.x, -uv.y * body.screen_size.y, 0))
	XRToolsPointerEvent.entered(laser, body, hit)
	XRToolsPointerEvent.pressed(laser, body, hit)
	XRToolsPointerEvent.released(laser, body, hit)
	XRToolsPointerEvent.exited(laser, body, hit)
	for i in 3: await process_frame
	assert(files.is_visible_in_tree() and files.get_node("FolderDialog").visible)
	files.get_node("FolderDialog").hide()
	assert(editor.get_node("Collaboration")._slot == 1)
	editor._request_file(OS.get_environment("HOME").path_join("data/cuccexpo/drawings/204/204allupperB-godotclean.xml"))
	while not world._source: await process_frame
	assert(view._layers.size() == 1 and world._source._state.doc == editor.document)
	var layer = view._layers.front()
	assert(not layer._stations.has(world._STATION))
	assert(world._spawn.distance_to(layer.to_global(layer._stations.values().front())) < 0.01)
	assert(main.get_node("XRSystem/XROrigin3D").global_position.distance_to(world._spawn + Vector3.UP * 0.1) < 0.01)
	assert(link._peers.is_empty() and link._sent == 0)
	print("PASS standalone Upper B ", world._spawn)
	quit()
