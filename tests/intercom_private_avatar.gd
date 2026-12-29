extends SceneTree

# Run in two separate project trees with isolated profiles and loopback MQTT.
# Only VR has the private model and issuer. Neither player needs a PIN file.
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(90).timeout.connect(func(): push_error("Private avatar timeout"); quit(1))
	var args := OS.get_cmdline_user_args()
	var desktop := args[0] == "Desktop"
	var path := "res://avatars/private/freakhound/avatar.tscn"
	assert(OS.get_environment("TX_TEST_DIR").is_absolute_path())
	assert(OS.get_user_data_dir().begins_with(OS.get_environment("TX_TEST_DIR") + "/"))
	assert(ResourceLoader.exists(path) == (not desktop))
	assert(OS.get_environment("GENERICXR_AVATAR_ISSUER").is_empty() == desktop)
	var scene := (load("res://Intercom" + args[0] + ".tscn") as PackedScene).instantiate()
	root.add_child(scene)
	for i in 10:
		await process_frame
	var players := scene.get_node("PlayerAvatars")
	var pc: Node = scene._pc
	var xr := scene.get_node("XRMultiplayerSystem")
	var pack: Dictionary = players._downloads._packs[path]
	var cache := "user://avatar_packs/%s.pck" % pack.sha256
	assert(not FileAccess.file_exists(cache))
	assert(pc.LocalPlayer.scene_file_path == players._TUNNEL)
	print("PASS role startup ", args[0])
	var gateway: Node = scene._gateway
	var mqtt: Node = gateway.MQTTsignalling
	var broker: OptionButton = mqtt.get_node("VBox/HBox/brokeraddress")
	broker.add_item("tcp://127.0.0.1:" + args[1])
	broker.select(broker.item_count - 1)
	mqtt.iceservers = []
	var world := scene.get_node("WorldFrame")
	if desktop:
		await scene.get_node("SketchLink")._editor._load_file(OS.get_environment("HOME").path_join("data/cuccexpo/drawings/290/fishfacerazor3.xml"))
		while not world._source:
			await process_frame
		print("READY desktop Fish Face")
	gateway.selectandtrigger_networkoption(gateway.NETWORK_OPTIONS_MQTT_WEBRTC.AS_SERVER if desktop else gateway.NETWORK_OPTIONS_MQTT_WEBRTC.AS_CLIENT)
	while pc.RemotePlayers.is_empty() or not world._source or pc.LocalPlayerFrame.bawaitingspawninfofromserver:
		await process_frame
	if not desktop:
		var choice := {"id": "freakhound", "label": pack.name, "scene": path}
		await players._switch(choice, pc)
		assert(pc.LocalPlayer.scene_file_path == path)
	var fallback := false
	var progress := false
	while true:
		await process_frame
		if pc.RemotePlayers.is_empty():
			continue
		var peer: Node = pc.RemotePlayers[0]
		var status: String = xr._client_labels[peer].get_node("ClientStatus").text
		if desktop:
			fallback = fallback or peer.scene_file_path == players._TUNNEL
			progress = progress or status.contains("Downloading Freakhound")
			if peer.scene_file_path != path or peer.get_node("PlayerFrame")._received_count < 5:
				continue
			assert(progress and FileAccess.get_sha256(cache) == pack.sha256)
			assert(peer.has_node("Model/Armature/GeneralSkeleton") and peer.has_node("ScreenLight"))
		else:
			fallback = fallback or status.contains("Fallback")
			if not status.contains("Sees me as Freakhound"):
				continue
		assert(fallback)
		print("PASS private Intercom ", args[0], " with Fish Face")
		await create_timer(2.0 if desktop else 1.0).timeout
		quit()
		return
