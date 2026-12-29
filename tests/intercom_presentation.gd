extends "res://tests/intercom_webrtc.gd"

# Use the loopback broker on port 38944 and a fresh shared TX_TEST_DIR.
# Only the desktop supplies the drawings. Join after its first settings.
func _toggle_show(main, panel, row):
	var session = main.get_node("Intercom")
	session._open(&"Plan")
	var page = main.get_node("SketchLink")._drawing
	while not page._editor.is_visible_in_tree(): await process_frame
	page._editor.get_node("%TabsOnly").button_pressed = true
	page._editor.get_node("%Panels").current_tab = panel.get_index()
	session._display.notify_mouse_entered()
	for i in 4: await process_frame
	var tree = panel._list
	var before = row.is_checked(2)
	for pressed in [true, false]:
		var event = InputEventMouseButton.new()
		event.position = tree.global_position + tree.get_item_area_rect(row, 2).get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		session._display.push_input(event, true)
	await process_frame
	assert(row.is_checked(2) != before)

func run():
	root.size = Vector2i(1440, 900)
	create_timer(150).timeout.connect(func(): push_error("Presentation timeout"); quit(1))
	var desktop = OS.get_cmdline_user_args()[0] == "Desktop"
	var main = load("res://IntercomDesktop.tscn" if desktop else "res://IntercomVR.tscn").instantiate()
	root.add_child(main)
	for i in 8: await process_frame
	var link = main.get_node("SketchLink")
	var editor = link._editor
	var panel = editor.get_node("%sketches")
	var world = main.get_node("WorldFrame")
	var view = world.get_node("SpatialView")
	var gateway = main.get_node("Intercom")._gateway
	var mqtt = gateway.MQTTsignalling
	var broker = mqtt.get_node("VBox/HBox/brokeraddress")
	broker.add_item("tcp://127.0.0.1:38944")
	broker.select(broker.item_count - 1)
	mqtt.iceservers = []
	assert("base250" in editor.get_node("%PlanSymbols")._styles._choices)
	var colour = panel.get_node("AreaColour")
	if desktop:
		await editor._load_file(OS.get_environment("HOME").path_join("data/cuccexpo/drawings/290/fishfacerazor3.xml"))
		while not world._source: await process_frame
		var row = panel._editing
		await editor._load_file(OS.get_environment("HOME").path_join("data/cuccexpo/drawings/204/204allupperB-godotclean.xml"))
		panel._choose_master(panel._editing.get_metadata(0).source_node)
		row.select(0)
		panel._choose("frame", -1)
		colour.item_selected.emit(1)
		await _toggle_show(main, panel, row)
	else:
		await _wait("hosting")
	gateway.selectandtrigger_networkoption(gateway.NETWORK_OPTIONS_MQTT_WEBRTC.AS_SERVER if desktop else gateway.NETWORK_OPTIONS_MQTT_WEBRTC.AS_CLIENT)
	if desktop:
		await create_timer(1.0).timeout
		_mark("hosting")
	while view._layers.size() != 2 or not view._master or view._building: await process_frame
	var fish = world._source
	var layer = view._layers.filter(func(l): return l._source == fish)[0]
	var origin = main.get_node("XRSystem/XROrigin3D").global_position
	var pos = layer.global_position
	assert(pos.length() < 0.001 and world._origin == fish._state.doc.offset)
	print("PASS common project origin ", world._origin, " Fish Face ",pos)
	assert(view._master._state.mapping.size() == 208 and fish._state.frame == -1)
	assert(fish._state.mapping.is_empty() and layer._styles._mapping.is_empty())
	print("PASS Upper B master and Fish Face None ", pos, " spawn ", world._spawn)
	var builds = view._builds
	var triangles = layer._face_builds
	var role = "Desktop" if desktop else "VR"
	var fish_row = panel._list.get_root().get_children().filter(func(r):return r.get_metadata(0).doc == fish._state.doc)[0]
	while layer.visible or not panel._by_subset: await process_frame
	assert(not fish_row.is_checked(2) and colour.selected == 1)
	assert(not layer.get_node("Areas").material_override.get_shader_parameter("by_depth"))
	if not desktop: assert(not link._drawing.is_visible_in_tree())
	print("PASS late join hidden Fish Face and subset")
	await _barrier(role, "hidden")
	if not desktop:
		await _toggle_show(main, panel, fish_row)
		colour.item_selected.emit(0)
	while not layer.visible or world._by_subset: await process_frame
	assert(fish_row.is_checked(2) and colour.selected == 0)
	assert(layer.get_node("Areas").material_override.get_shader_parameter("by_depth"))
	print("PASS VR restored visibility and altitude on ", role)
	# Hidden layers can have no station cache until they are first remasked.
	var stations = layer._station_colours.duplicate()
	await _barrier(role, "restored")
	if desktop:
		assert(editor.document == view._master._state.doc)
		fish_row.select(0)
		panel._choose("frame", 0)
	while layer._styles._mapping.size() != 67: await process_frame
	for i in 6: await process_frame
	var changed = 0
	for key in stations:
		if stations[key] != layer._station_colours[key]: changed += 1
	print("Mapping ", role, " changed ",changed," builds ", builds, " -> ",view._builds," faces ",triangles," -> ",layer._face_builds)
	assert(changed > 100 and layer.visible and view._builds == builds and layer._face_builds == triangles)
	print("PASS automatic mapping, changed stations ", changed, " local subset ", panel._by_subset)
	await _barrier(role, "mapped")
	if desktop:
		while fish._state.style != "base500": await process_frame
		assert(editor.document == view._master._state.doc)
		panel._choose_master(null)
	else:
		for row in panel._list.get_root().get_children():
			if row.get_metadata(0).doc == fish._state.doc: row.select(0)
		panel._choose("style", "base500")
	while view._master or view._building: await process_frame
	layer = view._layers.filter(func(l): return l._source == fish)[0]
	assert(layer._styles._active == "base500")
	assert(layer.global_position.distance_to(pos) < 0.01)
	assert(main.get_node("XRSystem/XROrigin3D").global_position.distance_to(origin) < 0.01)
	assert(layer.get_node("Areas").material_override.get_shader_parameter("by_depth"))
	for source in world._sources: assert(source._state.history._timeline.is_empty())
	print("PASS master cleared, stable Fish Face, reverse style, no undo entries")
	# Hold only incoming delivery while both players make opposing choices
	# at the same Lamport time. The wire still carries every setting.
	multiplayer_poll = false
	await _barrier(role, "hold")
	panel._choose_shown(fish, desktop)
	colour.item_selected.emit(0 if desktop else 1)
	await _barrier(role, "chosen")
	multiplayer_poll = true
	while layer.visible or not panel._by_subset: await process_frame
	assert(not layer.visible and panel._by_subset and not fish_row.is_checked(2))
	assert(not layer.get_node("Areas").material_override.get_shader_parameter("by_depth"))
	print("PASS concurrent settings resolved to P2 on ", role)
	await _barrier(role, "done")
	quit()
