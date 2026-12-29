extends Control

# TunnelX owns the paper, the camera and picking. Only the avatar pass
# shares the cave World3D. Use the transform of the published drawing layer.
@onready var _session := get_node("/root/Main/Intercom")
@onready var _world := get_node("/root/Main/WorldFrame")
@onready var _editor := %Editor
@onready var _plan: Camera3D = _editor.camera
@onready var _drawing: Control = _plan.get_viewport().get_parent()
@onready var _overhead: Camera3D = $Overhead/View/Camera
var _preparing := false
var _document
var _layer: Node3D
var _last_target: Node3D
var _last_focus := Vector3.INF

func _enter_tree() -> void:
	# Editor reads the configuration in its own _ready.
	var link = %Editor.get_node("SketchLink")
	link.enabled = true
	var checkout := OS.get_environment("HOME").path_join("data/cuccexpo/drawings")
	if DirAccess.dir_exists_absolute(checkout.path_join(".git")):
		link.checkout_root = checkout

func _ready() -> void:
	if OS.has_feature("android") and DirAccess.dir_exists_absolute("res://symbols"):
		_editor.get_node("%SymbolPanel")._library(_editor.get_node("%PlanSymbols"), "res://symbols")
	process_priority = 100
	visibility_changed.connect(_plan_visibility)
	_plan_visibility()
	%Find.pressed.connect(_find)
	_drawing.gui_input.connect(_plan_input)
	var menu: PopupMenu = _editor.get_node("%View").get_popup()
	menu.add_separator()
	menu.add_item("Spatial view…", 2)
	menu.id_pressed.connect(func(id: int):
		if id == 2:
			$SpatialWindow._open(_editor.get_node("%OpenSketches"), []))
	%Overlay.toggled.connect(func(_on: bool): _last_target = null)

# The communicator owns the page. Hide its editor before the next reveal
# so TunnelX's synchronous visibility handler cannot install a pending plan.
func _plan_visibility() -> void:
	if not is_visible_in_tree():
		_editor.hide()
		$Overhead.hide()
		%Preparing.hide()
	elif not _editor.visible:
		%Preparing.show()

func _prepare() -> void:
	if _preparing:
		return
	# An empty editor still needs Files and the join confirmation.
	if not _editor.document:
		%Preparing.hide()
		_editor.show()
		return
	_preparing = true
	var document = _editor.document
	var start := Time.get_ticks_usec()
	print("Plan preparing unix_ms=", int(Time.get_unix_time_from_system() * 1000))
	var ready: bool = await _editor.prepare_plan_progressive()
	_preparing = false
	if not is_inside_tree() or not is_instance_valid(_editor) or not _editor.is_inside_tree():
		return
	var elapsed := Time.get_ticks_usec() - start
	if not is_visible_in_tree():
		print("Plan stowed preparation_us=", elapsed)
		return
	if document != _editor.document:
		return # Prepare the replacement on the next frame.
	%Preparing.hide()
	if not ready:
		%Hint.text = "Plan unavailable. Reopen Plan to retry."
		return
	var before := Time.get_ticks_usec()
	_editor.show()
	print("Plan displayed unix_ms=", int(Time.get_unix_time_from_system() * 1000),
			" preparation_us=", elapsed, " show_us=", Time.get_ticks_usec() - before,
			" frame=", Engine.get_process_frames())

func _plan_input(event: InputEvent) -> void:
	# Observe TunnelX's pan gesture without consuming input or moving its camera.
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_MIDDLE \
			and not event.shift_pressed and not event.relative.is_zero_approx():
		_session.stop_following()

func _find() -> void:
	_last_target = null
	_plan.size = 10
	_editor.camera.plan()

func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	if not _editor.visible:
		%Find.disabled = true
		if %Preparing.visible:
			_prepare()
		return
	var layer: Node3D
	for item in _world.get_node("SpatialView")._layers:
		if is_instance_valid(item._source) and item._source._state.doc == _editor.document and item.visible:
			layer = item
			break
	if _document != _editor.document or %Overlay.disabled != (layer == null):
		_document = _editor.document
		%Overlay.disabled = layer == null
		%Overlay.button_pressed = layer != null
		_last_target = null
	_layer = layer
	var target: Node3D = _session.follow_target
	$Overhead.visible = not %Overlay.disabled and %Overlay.button_pressed and _drawing.is_visible_in_tree()
	%Find.disabled = not $Overhead.visible or not is_instance_valid(target)
	if not $Overhead.visible:
		return
	# Preserve manual pan, angle and zoom between player movements.
	if not is_instance_valid(target):
		_last_target = null
	else:
		var focus := _layer.to_local(target.global_position)
		if target != _last_target or not focus.is_equal_approx(_last_focus):
			var delta_focus: Vector3 = focus - (_editor.camera.focus if target != _last_target else _last_focus)
			_plan.position += delta_focus
			_editor.camera.focus += delta_focus
			_last_focus = focus
			_last_target = target
	for item in _world.get_node("SpatialView")._layers:
		_world._sync_passages(item)
	$Overhead.global_position = _drawing.global_position
	$Overhead.size = _drawing.size
	_overhead.keep_aspect = _plan.keep_aspect
	_overhead.size = _plan.size
	_overhead.near = _plan.near
	_overhead.far = _plan.far
	_overhead.global_transform = _layer.global_transform * _plan.global_transform
