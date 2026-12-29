extends "res://tests/intercom_webrtc.gd"

# A late editor must receive both earlier authors' edits, then be able to edit.
func run():
	create_timer(75).timeout.connect(func(): push_error("Three-player timeout"); quit(1))
	var role = OS.get_cmdline_user_args()[0]
	var main = load("res://IntercomVR.tscn" if role == "VR" else "res://IntercomDesktop.tscn").instantiate()
	root.add_child(main)
	for i in 8: await process_frame
	var gateway = main._gateway
	var mqtt = gateway.MQTTsignalling
	var broker = mqtt.get_node("VBox/HBox/brokeraddress")
	broker.add_item("tcp://127.0.0.1:38944")
	broker.select(broker.item_count - 1)
	mqtt.iceservers = []
	var link = main.get_node("SketchLink")
	var editor = link._editor
	if role == "Desktop":
		await editor._load_file(OS.get_environment("HOME").path_join("data/cuccexpo/drawings/290/fishfacerazor3.xml"))
		_draw(editor, 20)
	if role == "Join":
		await _wait("two")
	gateway.selectandtrigger_networkoption(gateway.NETWORK_OPTIONS_MQTT_WEBRTC.AS_SERVER if role == "Desktop" else gateway.NETWORK_OPTIONS_MQTT_WEBRTC.AS_CLIENT)
	while not main.get_node("WorldFrame")._source:
		await process_frame
	if role != "Desktop":
		editor.get_node("%sketches/Targets/Edit").pressed.emit()
	var peer = editor._history
	if role == "VR":
		while peer._timeline.size() < 1:
			await process_frame
		main.get_node("Intercom")._open(&"Plan")
		while not editor.is_visible_in_tree(): await process_frame
		_draw(editor, 40)
	if role == "Desktop":
		while peer._timeline.size() < 2:
			await process_frame
		_mark("two")
	while link._peers.size() != 2 or peer._timeline.size() < 2:
		await process_frame
	assert(editor.get_node("Collaboration")._slot == ["", "Desktop", "VR", "Join"].find(role))
	if role == "Join":
		_draw(editor, 60)
	while peer._timeline.size() < 3:
		await process_frame
	assert(not peer._error)
	var authors = peer._timeline.map(func(event): return event.id & 255)
	assert(authors == [1, 2, 3])
	print("PASS ", role, " peers ", link._peers.keys(), " history ", authors)
	_mark(role + ".done")
	for name in ["Desktop", "VR", "Join"]: await _wait(name + ".done")
	# Let each surviving peer see the departure before the next one leaves.
	if role == "VR": await create_timer(0.5).timeout
	if role == "Desktop": await create_timer(1.25).timeout
	quit()
