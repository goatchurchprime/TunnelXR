extends SceneTree
func _initialize(): _run.call_deferred()
func _run():
	create_timer(200).timeout.connect(func(): quit(1))
	var main = load("res://IntercomDesktop.tscn").instantiate()
	root.add_child(main)
	await main.get_node("SketchLink")._editor._load_file(OS.get_environment("HOME").path_join("data/cuccexpo/drawings/290/fishfacerazor3.xml"))
	var link = main.get_node("SketchLink")
	var editor = link._editor
	var world = main.get_node("WorldFrame")
	var view = world.get_node("SpatialView")
	var panel = editor.get_node("%sketches")
	while not world._source: await process_frame
	var origin = main.get_node("XRSystem/XROrigin3D").global_position
	var fish = world._source
	await editor._load_file(OS.get_environment("HOME").path_join("data/cuccexpo/drawings/204/204allupperB-godotclean.xml"))
	await editor._load_file(OS.get_environment("HOME").path_join("data/cuccexpo/drawings/1623-sketch.xml"))
	while not view._building or world._sources.size() != 3: await process_frame
	panel.get_node("AreaColour").item_selected.emit(1)
	while view._layers.size() != 3 or view._building: await process_frame
	await process_frame
	var floor_node = world.get_node("CaveFloor")
	var y = floor_node.global_position.y
	var expected := INF
	for detail in view._layers.slice(0,2):
		for z in detail._source._state.doc.heights.values():
			expected = minf(expected, detail.global_position.y + z * 0.1 - 24.0)
	print("Floor ", y, " expected ", expected, " spawn ", world._spawn)
	assert(abs(y - expected) < 0.01)
	assert(view._master._state.title == "1623-sketch.xml")
	# Hiding the editing row leaves the local player viewing only.
	panel._choose_shown(view._master, false)
	await process_frame
	assert(not panel._editing and not editor.world.visible)
	panel._choose_shown(view._master, true)
	for i in 3: await process_frame
	assert(not panel._editing and not editor.get_node("Collaboration")._active)
	panel.get_node("Targets/Edit").pressed.emit()
	assert(panel._editing and editor.world.visible)
	panel.get_node("Targets/Stop").pressed.emit()
	assert(not panel._editing and not editor.world.visible)
	print("PASS hide, show, edit and stop editing")
	for refresh in [false,true]:
		if refresh: world._refresh()
		var base = view._layers.back()
		assert(base._source == view._master)
		var count = base._drawn
		for item in view._layers:
			assert(not item.get_node("Areas").material_override.get_shader_parameter("by_depth"))
		var builds = view._builds
		for detail in view._layers.slice(0,2):
			panel._choose_shown(detail._source,false)
			for i in 3: await process_frame
			print("MASK ", detail._source._state.title, " ",count," -> ",base._drawn)
			assert(base._drawn > count)
			panel._choose_shown(detail._source,true)
			for i in 3: await process_frame
			assert(base._drawn == count)
		for detail in view._layers.slice(0,2):
			panel._choose_shown(detail._source, false)
		for i in 3: await process_frame
		assert(base._drawn == base._leg_ids.size())
		assert(abs(floor_node.global_position.y - y) < 0.01)
		print("PASS all master segments restored ", base._drawn)
		for detail in view._layers.slice(0,2):
			panel._choose_shown(detail._source, true)
		for i in 3: await process_frame
		assert(base._drawn == count and view._builds == builds)
		var layer = view._layers.filter(func(l): return l._source == fish)[0]
		# The lit material must retain the survey's stripe alignment on both builds.
		assert(layer._pitch != null and not layer._pitch._drops.is_empty())
		var phase = layer.get_node("Areas").material_override.get_shader_parameter("pitch_phase")
		assert(is_equal_approx(phase, fposmod(layer._doc.offset[2], 2.0)))
		print("PASS Fish Face pitches ", layer._pitch._drops.size(), " stripe phase ", phase)
		var station = layer.to_global(layer._stations[world._STATION])
		print("PASS manual=", refresh, " station=",station," error=", station.distance_to(world._spawn))
		assert(station.distance_to(world._spawn)<0.01 and main.get_node("XRSystem/XROrigin3D").global_position.distance_to(origin)<0.01)
	# Fish Face is deeper than Upper B. Making it master must neither drop
	# its passages from the height calculation nor include the 1623 survey.
	var previous_build = view._builds
	panel._choose_master(fish)
	while view._builds == previous_build or view._building: await process_frame
	await process_frame
	assert(view._master == fish)
	assert(abs(floor_node.global_position.y - y) < 0.01)
	print("PASS floor unchanged with a detailed master and separate centreline")
	quit()
