extends Node3D

const _PORT := 35494
const _ROOM := "tunnelxr"
const _LENS := preload("res://intercom/HeadtorchLens.tscn")
const _FILL := preload("res://intercom/ScreenLight.tscn")
@onready var _gateway := $XRMultiplayerSystem/Viewport/NetworkGateway
@onready var _pc: Node = _gateway.PlayerConnections

func _ready() -> void:
	if $Intercom.desktop_mode:
		preload("res://addons/tunnelx/editor/close_guard.gd").install($SketchLink._editor)
	_gateway.NetworkOptions_portnumber.text = str(_PORT)
	var quick: LineEdit = $XRMultiplayerSystem/GoodUI/Control/VBoxTop/HBox/RoomName
	var room: LineEdit = _gateway.MQTTsignalling.Roomnametext
	quick.text = _ROOM
	room.text = _ROOM
	quick.text_changed.connect(func(value: String): room.text = value)
	room.text_changed.connect(func(value: String): quick.text = value)
	_pc.PlayersNode.child_entered_tree.connect(_style_player)
	for player in _pc.PlayersNode.get_children():
		_style_player(player)

func _process(_delta: float) -> void:
	for player in _pc.PlayersNode.get_children():
		var light := player.get_node_or_null("ScreenLight") as SpotLight3D
		if not light:
			continue
		if player == _pc.LocalPlayer:
			light.visible = $Intercom.get_node("%ShareCamera").button_pressed
			if light.visible:
				light.global_transform = $XRSystem/XROrigin3D.global_transform * $Intercom/Tablet._pose.rotated_local(Vector3.UP, PI)
		else:
			var feed: Dictionary = $Intercom._feeds.get(player.get_node("PlayerFrame").networkID, {})
			light.visible = not feed.is_empty() and feed.player == player and Time.get_ticks_msec() - feed.received < 1500
			if light.visible:
				light.transform = feed.pose

func _style_player(player: Node) -> void:
	# Render the same avatar meshes in the registered orthographic pass.
	for mesh in player.find_children("*", "MeshInstance3D", true, false):
		mesh.set_layer_mask_value(17, true)
	var label := player.find_child("NameplateLabel3D", true, false) as Label3D
	if label:
		label.pixel_size = 0.00155
		label.offset.y = 96.0
		label.outline_size = 16
		label.outline_modulate = Color("080f1c")
	player.add_child(_FILL.instantiate())
	if not $Intercom.desktop_mode:
		# During a swap LocalPlayer is assigned after child_entered_tree.
		_mount_lens.call_deferred(player.get_instance_id())

func _mount_lens(player_id: int) -> void:
	var player: Node = _pc.LocalPlayer
	if not is_instance_valid(player) or player.get_instance_id() != player_id:
		return
	var mount := player.get_node_or_null("Model/Armature/GeneralSkeleton/BoneAttachment3D")
	if not mount:
		mount = player.get_node_or_null("HeadCam")
	if mount:
		var lens := _LENS.instantiate()
		lens.layers = 1 << 19
		if mount.name == "HeadCam":
			lens.position = Vector3(0, 0.09, -0.085)
			lens.rotation_degrees = Vector3(70, 0, 0)
		mount.add_child(lens)

func _local_link() -> void:
	_gateway.initialstatenormal(_gateway.NETWORK_PROTOCOL.ENET, _gateway.NETWORK_OPTIONS.NETWORK_OFF)
	_pc.ensure_multiplayersignals_connected()
	var link := ENetMultiplayerPeer.new()
	var error: Error
	if $Intercom.desktop_mode:
		_pc.premature_peerconnections = []
		error = link.create_client("127.0.0.1", _PORT)
		_gateway.ProtocolOptions.disabled = true
		_gateway.NetworkOptions.visible = false
	else:
		link.set_bind_ip("127.0.0.1")
		error = link.create_server(_PORT)
	if error != OK:
		push_error(error_string(error))
		return
	$XRMultiplayerSystem/GoodUI/Control/VBoxTop/HBox/WebRTCConnect.disabled = true
	multiplayer.multiplayer_peer = link
	if not $Intercom.desktop_mode:
		_pc._connected_to_server()
