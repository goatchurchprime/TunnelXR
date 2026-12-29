extends "res://tests/intercom_pair.gd"
# Two local Godot processes, real WebRTC and Expo HTTP. The file markers
# coordinate clicks only. The XML and edit contents never use the markers.
func _mark(step):
	FileAccess.open(OS.get_environment("TX_TEST_DIR").path_join(step),FileAccess.WRITE).close()
func _wait(step):
	while not FileAccess.file_exists(OS.get_environment("TX_TEST_DIR").path_join(step)):
		await process_frame
func _draw(editor, y):
	editor._draw_click(Vector2(12, y), -1, false, false)
	editor._draw_click(Vector2(23, y), -1, true, false)
func _initialize():
	run.call_deferred()
func run():
	create_timer(70).timeout.connect(func(): push_error("FAIL RTC timeout"); quit(1))
	var role = OS.get_cmdline_user_args()[0]
	var desktop = role == "Desktop"
	var scene = load("res://Intercom"+role+".tscn").instantiate()
	root.add_child(scene)
	for i in 8: await process_frame
	var session = scene.get_node("Intercom")
	var gateway = session._gateway
	var mqtt = gateway.MQTTsignalling
	var broker = mqtt.get_node("VBox/HBox/brokeraddress")
	broker.add_item("tcp://127.0.0.1:38944")
	broker.select(broker.item_count-1)
	mqtt.iceservers = []
	assert(mqtt.Roomnametext.text == "tunnelxr" and scene.get_node("XRMultiplayerSystem/GoodUI/Control/VBoxTop/HBox/RoomName").text=="tunnelxr")
	var editor = scene.get_node("SketchLink")._editor
	var link = scene.get_node("SketchLink")
	var world = scene.get_node("WorldFrame")
	if desktop:
		await editor._load_file(OS.get_environment("HOME").path_join("data/cuccexpo/drawings/290/fishfacerazor3.xml"))
		while not world._source:
			await process_frame
		_draw(editor, 20)
		await process_frame
	gateway.selectandtrigger_networkoption(gateway.NETWORK_OPTIONS_MQTT_WEBRTC.AS_SERVER if desktop else gateway.NETWORK_OPTIONS_MQTT_WEBRTC.AS_CLIENT)
	var deadline = Time.get_ticks_msec()+45000
	while session._pc.RemotePlayers.is_empty() and Time.get_ticks_msec()<deadline:
		await process_frame
	if session._pc.RemotePlayers.is_empty():
		push_error("No intercom peer")
		quit(1)
		return
	print("PASS RTC ",role," ",scene.multiplayer.get_unique_id()," ",mqtt.Roomnametext.text)
	if desktop:
		var first = editor.get_node("%sketches")._editing
		await _wait("joined")
		await _edits(role, editor, world)
		assert(link._received > 0)
		await _wait("settled")
		var leg = editor.document.paths.filter(func(p): return p.tail == "1623.290.claw_crane.3")[0]
		editor._clear_selection()
		editor._change_style(1)
		editor._draw_click(leg.points[0], leg.start, false, false)
		editor._draw_click(leg.points[0] + Vector2(54, -34), -1, true, false)
		await _wait("gold")
		while world._sources.size() != 2 or world._sources[1]._state.history._timeline.size() != 1:
			await process_frame
		print("PASS desktop received VR-opened drawing and edit")
		_mark("second")
		editor._switch_sketch(first)
		_draw(editor, 60)
		await _wait("edited")
		# As in the three-player test, let the client exit before the host.
		await create_timer(1.0).timeout
		print("PASS desktop sent ",link._sent," bytes ",link._peers)
	else:
		while not world._source or world._source._state.history._timeline.size() != 1:
			await process_frame
		print("PASS late join ",world._source._state.collaboration.source)
		var origin = scene.get_node("XRSystem/XROrigin3D").global_position
		while not world.get_node("SpatialView").highlight_changes:
			await process_frame
		var gold = world.get_node("SpatialView")._layers[0].get_node("Gold")
		# Start a hidden plan before the desktop sends its first wall. The
		# shared edit test switches to Call, stowing this in-flight request.
		assert(not editor.get_node("%sketches")._editing)
		editor.get_node("%sketches/Targets/Edit").pressed.emit()
		session._open(&"Plan")
		while not link._drawing._preparing:
			await process_frame
		var build = editor._plan_build
		session._open(&"Plan")
		await process_frame
		assert(build and editor._plan_build == build and not editor.visible)
		assert(link._drawing.get_node("%Preparing").is_visible_in_tree())
		_mark("joined")
		await _edits(role, editor, world)
		assert(link._sent > 0)
		while gold._flashes:
			await process_frame
		_mark("settled")
		while not gold._flashes:
			await process_frame
		print("PASS Claw Crane wall highlighted")
		var previous = world._source._state.history._timeline.size()
		_mark("gold")
		editor.dialog.file_selected.emit(OS.get_environment("HOME").path_join("data/cuccexpo/drawings/290/290fishfacearea3_upper-post2023expo.xml"))
		_draw(editor, 40)
		var editing = editor.get_node("%sketches")._editing
		assert(editing.get_metadata(0).doc != world._source._state.doc)
		await _wait("second")
		while world.get_node("SpatialView")._layers.size() != 2:
			await process_frame
		print("PASS second drawing ",world._sources[1]._state.collaboration.source)
		while world._source._state.history._timeline.size() != previous + 1:
			await process_frame
		while world.get_node("SpatialView")._layers.any(func(layer): return layer._pending or layer._faces):
			await process_frame
		assert(scene.get_node("XRSystem/XROrigin3D").global_position.is_equal_approx(origin))
		for source in world._sources:
			assert(not source._state.history._error)
		assert(editor.get_node("%sketches")._editing == editing)
		print("PASS edit on earlier page, stable origin, received ",link._received)
		_mark("edited")
	quit()
