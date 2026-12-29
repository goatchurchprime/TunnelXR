extends "res://intercom/world.gd"

func _ready() -> void:
	super()
	get_window().title = "TunnelXR • Intercom VR"
	_local_link()
	if not multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		push_error("Cannot host the intercom pair. Close any other local host on UDP 35494.")
		return
	# Only the F6 demo opens a fixed drawing before requesting the guest spawn.
	var path := OS.get_environment("HOME").path_join("data/cuccexpo/drawings/290/fishfacerazor3.xml")
	await $SketchLink._editor._load_file(path)
	if not $SketchLink._editor.document or $SketchLink._editor.document.paths.is_empty():
		push_error("Cannot launch the pair without the local Fish Face drawing.")
		return
	while not $WorldFrame._source:
		await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().process_frame
	var args := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"),
		"--xr-mode", "off", "--resolution", "1440x900"])
	if DisplayServer.get_name() == "headless":
		args.append("--headless")
	if AudioServer.get_driver_name() == "Dummy":
		args.append_array(["--audio-driver", "Dummy"])
	args.append_array(["res://intercom/PairedDesktop.tscn", "--", str(OS.get_process_id())])
	var pid := OS.create_instance(args)
	if pid < 0:
		push_error("Could not launch the desktop. Restart IntercomPair.tscn.")
	else:
		print("Intercom desktop PID ", pid)
