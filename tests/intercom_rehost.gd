extends SceneTree

# Two independent Godot processes. Coordination uses only normal editor
# actions, network state and presentation changes. Both hosts keep their PID.
const FISH := "290/fishfacerazor3.xml"
const UPPER := "204/204allupperB-godotclean.xml"
const STATION := "1623.290.claw_crane.3"
var main
var gateway
var editor
var sketches
var world
var view
var desktop: bool

func _initialize():
	_run.call_deferred()

func _run():
	desktop = OS.get_cmdline_user_args()[0] == "Desktop"
	main = load("res://IntercomDesktop.tscn" if desktop else "res://IntercomVR.tscn").instantiate()
	root.add_child(main)
	await _trial()

func _trial():
	create_timer(175).timeout.connect(func(): push_error("Rehost timeout"); quit(1))
	gateway = main._gateway
	var mqtt = gateway.MQTTsignalling
	var broker = mqtt.get_node("VBox/HBox/brokeraddress")
	broker.add_item("tcp://127.0.0.1:38944")
	broker.select(broker.item_count - 1)
	mqtt.iceservers = []
	var link = main.get_node("SketchLink")
	editor = link._editor
	sketches = editor.get_node("%sketches")
	world = main.get_node("WorldFrame")
	view = world.get_node("SpatialView")
	var original = editor.get_instance_id()
	for i in 8: await process_frame
	assert(not editor.document)
	if desktop:
		await editor._load_file(OS.get_environment("HOME").path_join("data/cuccexpo/drawings/" + FISH))
		while not world._source: await process_frame
		# Exercise more than one fragment, including history by an absent author.
		for i in 16:
			editor._draw_click(Vector2(70, i * 5), -1, false, false)
			editor._draw_click(Vector2(85, i * 5 + 1), -1, true, false)
		await process_frame
	await _connect_role(desktop)
	if not desktop:
		while not world._source: await process_frame
		assert(not editor.is_visible_in_tree() and not sketches._editing)
		assert(link._max_received == 12288)
		assert(world._source._state.history._timeline.size() == 16)
		print("PASS hidden multi-fragment Fish Face join")
		var link_node = editor.get_node("SketchLink")
		var base = link_node.checkout_root
		if base.is_empty():
			base = link_node.trusted_base
			print("Testing Expo download without a local checkout")
		await editor._load_file(base.path_join(UPPER))
	while world._sources.size() != 2 or view._building: await process_frame
	var fish = world._sources[0]
	var upper = world._sources[1]
	if desktop:
		sketches._choose_master(upper)
		sketches._choose_area_colour(true)
		sketches._choose_shown(upper, false)
	while view._master != upper or view._building or not world._by_subset or _layer(upper).visible:
		await process_frame
	print("PASS shared Upper B master hidden, Fish Face shown by subset")
	if desktop:
		while not main._pc.RemotePlayers.is_empty(): await process_frame
	await _offline()
	if not desktop:
		# Edit while disconnected. This wall must arrive in the new snapshot.
		main.get_node("Intercom")._open(&"Plan")
		while not editor.is_visible_in_tree(): await process_frame
		_edit(fish)
		_wall(Vector2(18, 13))
		var wall_id = editor.document.paths.back()._path_id
		while not _layer(fish)._paths._by_id.has(wall_id): await process_frame
		print("PASS offline 3D wall ", wall_id)
		await process_frame
	# The old host has unsaved changes. Join explicitly through the real dialog.
	if desktop: await create_timer(2).timeout
	await _connect_role(not desktop)
	if desktop:
		var dialog = editor.get_node("SketchLink/Discard")
		while not dialog.visible: await process_frame
		assert(world._source == fish)
		dialog.get_cancel_button().pressed.emit()
		await process_frame
		assert(not dialog.visible and not main._pc.RemotePlayers.is_empty())
		assert(world._source == fish and fish._state.history._timeline.size() == 16)
		print("PASS cancelled replacement kept the original project and avatar connection")
		await _offline()
		await create_timer(1).timeout
		await _connect_role(false)
		while not dialog.visible: await process_frame
		dialog.get_ok_button().pressed.emit()
		while is_instance_valid(fish) or not is_instance_valid(world._source) or view._building: await process_frame
		assert(not sketches._editing and link._max_received == 12288)
		fish = world._sources[0]
		upper = world._sources[1]
	assert(view._master == upper and not _layer(upper).visible and world._by_subset)
	assert(not _layer(fish).get_node("Areas").material_override.get_shader_parameter("by_depth"))
	var history = fish._state.history
	assert(history._timeline.size() == 17 and not history._error)
	var id = fish._state.doc.paths.back()._path_id
	assert(id >> 32 == 2 and _layer(fish)._paths._by_id.has(id))
	print("PASS retained both authors, wall, visibility and colours after rehost ", id)
	if desktop:
		_edit(fish)
		_wall(Vector2(20, -14))
	while history._timeline.size() < 18: await process_frame
	var third = fish._state.doc.paths.back()._path_id
	assert(third >> 32 == 3)
	while not _layer(fish)._paths._by_id.has(third): await process_frame
	if not desktop:
		editor._back()
	while history._timeline.size() < 19 or _layer(fish)._paths._by_id.has(id): await process_frame
	assert(_layer(fish)._paths._by_id.has(third))
	if desktop:
		editor._back()
	while history._timeline.size() < 20 or _layer(fish)._paths._by_id.has(third): await process_frame
	assert(editor.get_instance_id() == original and not history._error)
	# Let the desktop observe the host's response before it closes WebRTC.
	# A local undo alone doesn't guarantee the last packet has been delivered.
	if not desktop:
		sketches._choose_area_colour(false)
	while world._by_subset: await process_frame
	print("PASS rehost undo both ways, same editor ", original, " PID ", OS.get_process_id())
	if not desktop:
		while not main._pc.RemotePlayers.is_empty(): await process_frame
	await _offline()
	quit()

func _connect_role(host):
	var options = gateway.NETWORK_OPTIONS_MQTT_WEBRTC
	gateway.selectandtrigger_networkoption(options.AS_SERVER if host else options.AS_CLIENT)
	while main._pc.RemotePlayers.is_empty(): await process_frame
	assert((main._pc.LocalPlayerFrame.networkID == 1) == host)
	print("PASS WebRTC PID ", OS.get_process_id(), " host=", host, " peer=", main._pc.LocalPlayerFrame.networkID)

func _offline():
	gateway.selectandtrigger_networkoption(gateway.NETWORK_OPTIONS_MQTT_WEBRTC.NETWORK_OFF)
	while main._pc.LocalPlayerFrame.networkID != 0 or not main._pc.RemotePlayers.is_empty(): await process_frame
	await process_frame
	assert(gateway.Dconnectedplayerscount == 0 and main._pc.uninitialized_peerconnections.is_empty())

func _layer(source):
	return view._layers.filter(func(layer): return layer._source == source).front()

func _edit(source):
	for row in sketches._list.get_root().get_children():
		if row.get_metadata(0).source_node == source:
			editor._switch_sketch(row)
			return
	assert(false)

func _wall(delta):
	var leg = editor.document.paths.filter(func(p): return p.tail == STATION)[0]
	editor._clear_selection()
	editor._change_style(1)
	editor._draw_click(leg.points[0], leg.start, false, false)
	editor._draw_click(leg.points[0] + delta, -1, true, false)
