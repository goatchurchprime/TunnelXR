extends SceneTree

# Start with an empty communicator and send real middle-button events through
# the tablet viewport. Compare a station in the two different World3Ds.
const DRAWINGS := "data/cuccexpo/drawings/"
const LOCAL := "1626-359/alreadyimported2024/bleadatbest-sketch.xml"

func _initialize():
	_run.call_deferred()

func _run():
	create_timer(90).timeout.connect(func(): push_error("Local origin timeout"); quit(1))
	root.size = Vector2i(1440, 900)
	var main = load("res://IntercomDesktop.tscn").instantiate()
	root.add_child(main)
	var session = main.get_node("Intercom")
	var link = main.get_node("SketchLink")
	var page = link._drawing
	var editor = link._editor
	var world = main.get_node("WorldFrame")
	var view = world.get_node("SpatialView")
	for i in 8: await process_frame
	assert(not editor.document)
	var folder = OS.get_environment("HOME").path_join(DRAWINGS)
	await editor._load_file(folder.path_join(LOCAL))
	while not world._source: await process_frame
	var display = session._display
	display.size = Vector2i(1440, 900)
	if DisplayServer.get_name() == "headless":
		display.notify_mouse_entered()
	for i in 10: await process_frame
	var plan = editor.camera
	var camera = page._overhead
	var layer = view._layers.front()
	var station = layer._stations["bleadatbest.0"]
	editor.get_node("%Display").get_popup().id_pressed.emit(11)
	var centre = page._drawing.get_global_rect().get_center()
	var motion = InputEventMouseMotion.new()
	motion.position = centre
	display.push_input(motion, true)
	plan.focus = station
	plan.size = plan.get_viewport().size.y / 92.0
	plan.plan()
	for i in 4: await process_frame
	assert(page.get_node("Overhead").visible and editor.get_node("%PlanStations").visible)
	assert(camera.get_cull_mask_value(18) and layer.get_node("Areas/PlanPassages").layers == 1 << 17)
	var press = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_MIDDLE
	press.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	press.position = centre
	press.pressed = true
	display.push_input(press,true)
	motion.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	motion.relative = Vector2.DOWN
	var prev = camera.unproject_position(layer.to_global(station))
	var worst := 0.0
	var jumps := 0.0
	for i in 60:
		motion.position += motion.relative
		display.push_input(motion, true)
		await process_frame
		var projected = camera.unproject_position(layer.to_global(station))
		var expected = plan.unproject_position(station)
		worst = maxf(worst, projected.distance_to(expected))
		jumps = maxf(jumps, absf(projected.y - prev.y - 1.0))
		prev = projected
	press.position = motion.position
	press.button_mask = 0
	press.pressed = false
	display.push_input(press,true)
	print("PAN world=", layer.global_position, " error_px=",worst," step_error_px=",jumps, " plan=",plan.unproject_position(station)," avatar=",prev)
	if worst > 0.02 or jumps > 0.02:
		quit(1)
		return
	assert(not session.follow_target and view.position == Vector3.ZERO)
	print("PASS Bleadatbest station 0 and one-pixel pan at 92 px/m")
	var xr = main.get_node("XRSystem/XROrigin3D")
	var start = xr.global_position
	var panel = editor.get_node("%sketches")
	var local = panel._editing
	await editor._load_file(folder.path_join("290/fishfacerazor3.xml"))
	var fish = panel._editing
	await editor._load_file(folder.path_join("204/204allupperB-godotclean.xml"))
	var upper = panel._editing
	while world._sources.size() != 3 or view._building: await process_frame
	await process_frame
	assert(view._layers.size() == 1 and world._source == local.get_metadata(0).source_node)
	assert(page.get_node("%Overlay").disabled and not page.get_node("Overhead").visible)
	assert(start.distance_to(xr.global_position) < 0.01)
	panel._choose_master(upper.get_metadata(0).source_node)
	while view._layers.size() != 2 or view._building: await process_frame
	for i in 5: await process_frame
	assert(world._source == fish.get_metadata(0).source_node and page._layer._source == view._master)
	assert(world._spawn.distance_to(xr.global_position - Vector3.UP * 0.1) < 0.01)
	assert(world._spawn.distance_to(start) > 1.0)
	var location = xr.global_position + Vector3(2,0,-3)
	xr.global_position = location
	for row in [fish, local, upper, fish]:
		editor._switch_sketch(row)
		for i in 5: await process_frame
		assert(location.distance_to(xr.global_position) < 0.01)
		if row == local:
			assert(not page.get_node("Overhead").visible and not page._layer)
			continue
		assert(page._layer._source == row.get_metadata(0).source_node)
		var expected := Vector3.ZERO if row == fish else Vector3(-12.56, -16.7821, 54.5)
		assert(page._layer.global_position.distance_to(expected) < 0.001)
		assert(camera.global_transform.is_equal_approx(page._layer.global_transform * plan.global_transform))
	print("PASS incompatible local plan isolated, Upper B master and Fish Face overlays aligned")
	for i in 2:
		world._refresh()
		await process_frame
		assert(location.distance_to(xr.global_position) < 0.01)
		assert(page._layer.global_position.length() < 0.001)
	panel._choose_master(null)
	while view._master or view._building: await process_frame
	await process_frame
	assert(view._layers.size() == 1 and view.position == Vector3.ZERO)
	assert(xr.global_position.distance_to(start) < 0.01)
	print("PASS repeated refresh and return to local world")
	panel.get_node("Targets/Stop").pressed.emit()
	var menu = editor.get_node("%View")
	assert(not panel._editing and not menu.disabled)
	var popup = menu.get_popup()
	for index in popup.item_count:
		if popup.get_item_text(index).begins_with("Spatial view"):
			assert(not popup.is_item_disabled(index))
			popup.id_pressed.emit(popup.get_item_id(index))
	for i in 6: await process_frame
	var win = page.get_node("SpatialWindow")
	assert(win.visible and win.get_node("%SpatialView")._layers.size() == 1)
	assert(win.get_node("%Camera").get_world_3d() != main.get_world_3d())
	assert(xr.global_position.distance_to(start) < 0.01)
	print("PASS Spatial view in viewing-only mode")
	quit()
