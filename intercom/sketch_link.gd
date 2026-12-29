extends Node

# The RPC path stays /root/Main/SketchLink. The editor owns the drawing session.
@onready var _drawing := $"../Intercom".get_node("%Plan").get_child(0)
@onready var _editor := _drawing.get_node("%Editor")
@onready var _link := _editor.get_node("SketchLink")
@onready var _hint: Label = _drawing.get_node("%Hint")
@onready var _xr := get_node_or_null("../XRSystem")
var _transport: MultiplayerPeer
var _peers := {}
var _sent := 0
var _received := 0
var _max_received := 0

func _ready() -> void:
	if _xr and not (_xr.has_method(&"begin_stall_section") and _xr.has_method(&"end_stall_section")):
		_xr = null
	rpc_config(&"rpc_message", {"rpc_mode": MultiplayerAPI.RPC_MODE_ANY_PEER,
		"transfer_mode": MultiplayerPeer.TRANSFER_MODE_RELIABLE,
		"channel": 1 if get_parent().is_in_group("local_intercom") else 0})
	_link.send_message.connect(_send)
	multiplayer.peer_connected.connect(_connected)
	multiplayer.peer_disconnected.connect(_disconnected)
	_status()

# NetworkGateway replaces the MultiplayerPeer on local shutdown. A server
# can start with no guests, and a client may hear about peers before joining.
func _process(_delta: float) -> void:
	_sync_transport()

func _sync_transport() -> void:
	var peer := multiplayer.multiplayer_peer
	if peer == _transport:
		return
	if _transport:
		_transport = null
		_peers.clear()
		_link.leave_session()
		_status()
	if not peer or peer is OfflineMultiplayerPeer or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	_transport = peer
	if multiplayer.is_server():
		_link.host(multiplayer.get_unique_id())
	else:
		_link.join(multiplayer.get_unique_id(), 1)
	for id in multiplayer.get_peers():
		_connected(id)

func _connected(id: int) -> void:
	_sync_transport()
	if _transport and not _peers.has(id):
		_peers[id] = true
		_link.peer_connected(id)
		_status()

func _disconnected(id: int) -> void:
	if _peers.erase(id):
		_link.peer_disconnected(id)
		_status()

func _send(id: int, bytes: PackedByteArray) -> void:
	if _transport != multiplayer.multiplayer_peer or not _peers.has(id):
		return
	if rpc_id(id, &"rpc_message", bytes) != OK:
		_send_failed.call_deferred(_transport, id)
		return
	_sent += bytes.size()
	_status()

func _send_failed(peer: MultiplayerPeer, id: int) -> void:
	if peer == _transport and peer == multiplayer.multiplayer_peer and _peers.has(id):
		_peers.clear()
		_link.leave_session()
		_hint.text = "Drawing send failed. Reconnect to retry."

func rpc_message(bytes: PackedByteArray) -> void:
	var id := multiplayer.get_remote_sender_id()
	_sync_transport()
	if not _peers.has(id):
		return
	_received += bytes.size()
	_max_received = maxi(_max_received, bytes.size())
	if _xr:
		_xr.begin_stall_section(&"sketch.receive")
	_link.receive_message(id, bytes)
	if _xr:
		_xr.end_stall_section()
	_status()

func _status() -> void:
	_hint.text = "Peers %d  ·  Drawing ↑ %d B  ↓ %d B" % [_peers.size(), _sent, _received]
