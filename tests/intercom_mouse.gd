extends SceneTree

# Drive the tablet's real XR Tools pointer. Never save the test drawing.
var _body
var _laser
var _tools

func _initialize():
	_run.call_deferred()

func _hit(pixel):
	var uv = pixel / _body.viewport_size - Vector2(0.5, 0.5)
	return _body.to_global(Vector3(uv.x * _body.screen_size.x, -uv.y * _body.screen_size.y, 0))

func _click(pixel, drag := Vector2.ZERO):
	var a = _hit(pixel)
	var b = _hit(pixel + drag)
	XRToolsPointerEvent.entered(_laser, _body, a)
	XRToolsPointerEvent.moved(_laser, _body, a, a)
	XRToolsPointerEvent.pressed(_laser, _body, a)
	if drag != Vector2.ZERO:
		XRToolsPointerEvent.moved(_laser, _body, b, a)
	XRToolsPointerEvent.released(_laser, _body, b)
	XRToolsPointerEvent.exited(_laser, _body, b)
	await process_frame

func _tap(tool):
	await _click(_tools.get_node(tool).get_global_rect().get_center())

func _middle_zoom(display, pos, delta):
	var button = InputEventMouseButton.new()
	button.position = pos
	button.global_position = pos
	button.shift_pressed = true
	button.button_index = MOUSE_BUTTON_MIDDLE
	button.pressed = true
	button.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	display.push_input(button, true)
	var motion = InputEventMouseMotion.new()
	motion.position = pos + delta
	motion.global_position = motion.position
	motion.relative = delta
	motion.shift_pressed = true
	motion.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	display.push_input(motion, true)
	button.position = motion.position
	button.global_position = motion.position
	button.pressed = false
	button.button_mask = 0
	display.push_input(button, true)
	await process_frame

func _run():
	create_timer(90).timeout.connect(func(): push_error("Click Tools timeout"); quit(1))
	var main = load("res://IntercomDesktop.tscn").instantiate()
	root.add_child(main)
	var file = OS.get_environment("HOME").path_join("data/cuccexpo/drawings/290/fishfacerazor3.xml")
	var passed = await _exercise(main, file)
	quit(0 if passed else 1)

func _exercise(main, file):
	var editor = main.get_node("SketchLink")._editor
	var session = main.get_node("Intercom")
	await editor._load_file(file)
	_body = session.get_node("Tablet/Pointer")
	_laser = main.get_node("XRSystem/XROrigin3D/XRController3D_right/FunctionPointer")
	_tools = editor.get_node("%ClickTools")
	while not main.get_node("WorldFrame")._source: await process_frame
	if session._maximized:
		session._set_maximized(false)
	session._open(&"Plan")
	while not editor.is_visible_in_tree(): await process_frame
	for i in 8: await process_frame
	assert(not session.find_child("MouseTools") and not _tools.visible)
	var menu = editor.get_node("%View").get_popup()
	await _click(editor.get_node("%View").get_global_rect().get_center())
	for i in 4: await process_frame
	assert(menu.visible and menu.get_item_text(2) == "Click Tools")
	# Third of four items, with a separator before Spatial view.
	await _click(Vector2(menu.position) + Vector2(menu.size) * Vector2(0.5, 0.5))
	for i in 4: await process_frame
	var paper = editor.get_node("%Plan").get_parent()
	var pos = paper.get_global_rect().get_center()
	var rect = Rect2(Vector2.ZERO, _body.viewport_size)
	assert(_tools.is_visible_in_tree() and rect.encloses(_tools.get_global_rect()))
	for button in _tools.get_children():
		assert(button.is_visible_in_tree() and rect.encloses(button.get_global_rect()))
	print("PASS Click Tools on small tablet ", _tools.get_global_rect(), " in ", rect)
	var camera = editor.camera
	camera.size = 10.0
	camera.plan()
	var focus = camera.focus
	assert(session.follow_target)
	for i in 4:
		await _tap("ZoomIn")
		assert(is_equal_approx(camera.size, 10.0 * pow(0.8, i + 1)))
		assert(camera.focus.distance_to(focus) < 0.001)
	for i in 4:
		await _tap("ZoomOut")
		assert(is_equal_approx(camera.size, 10.0 * pow(0.8, 3 - i)))
		assert(camera.focus.distance_to(focus) < 0.001)
	var start = pos + Vector2(78, 12)
	var local = start - paper.global_position
	var anchor = camera._hit(local)
	for direction in [-1, 1]:
		await _tap("ZoomDrag")
		await _click(start, Vector2(15, 120 * direction))
		assert(absf(camera.size - (5.0 if direction < 0 else 10.0)) < 0.01)
		assert(camera._hit(local).distance_to(anchor) < 0.003 and session.follow_target)
		assert(not editor._draft and not _tools.get_node("ZoomDrag").button_pressed)
	for direction in [-1, 1]:
		await _middle_zoom(session._display, start, Vector2(0, 120 * direction))
		assert(absf(camera.size - (5.0 if direction < 0 else 10.0)) < 0.01)
		assert(camera._hit(local).distance_to(anchor) < 0.003 and session.follow_target)
	print("PASS repeated centred zoom and anchored zoom drag both ways with follow")
	await _tap("Pan")
	await _click(pos, Vector2(42, 22))
	assert(not session.follow_target and camera.focus.distance_to(focus) > 0.1 and not editor._draft)
	print("PASS pan releases follow")
	for action in ["exit", "stow"]:
		await _tap("ZoomDrag")
		var hit = _hit(pos)
		XRToolsPointerEvent.entered(_laser, _body, hit)
		XRToolsPointerEvent.moved(_laser, _body, hit, hit)
		XRToolsPointerEvent.pressed(_laser, _body, hit)
		assert(_tools._down and camera._zoom_start != Vector2.INF)
		if action == "stow":
			session._tablet._toggle_tablet()
		XRToolsPointerEvent.exited(_laser, _body, hit)
		assert(not _tools._down and not _tools.get_node("ZoomDrag").button_pressed)
		assert(_body._presses.is_empty() and camera._zoom_start == Vector2.INF)
		if action == "stow":
			session._tablet._toggle_tablet()
			while not editor.is_visible_in_tree(): await process_frame
			for i in 4: await process_frame
		print("PASS cancelled held gesture on ", action)
	editor.camera.focus = Vector3(3000,0,3000)
	editor.camera.plan()
	editor._change_style(1)
	var count = editor.document.paths.size()
	await _click(pos)
	assert(editor._draft)
	await _tap("Shift")
	await _click(pos + Vector2(80, 0))
	assert(not editor._draft and editor.document.paths.size() == count + 1)
	editor._clear_selection()
	await _tap("Right")
	await _click(pos + Vector2(40,0))
	assert(editor._selected == [count])
	await _tap("Ctrl")
	await _tap("Right")
	await _click(pos + Vector2(40,0))
	assert(editor._selected.is_empty())
	await _tap("Ctrl")
	await _click(pos)
	assert(editor._draft and editor._draft._start == editor.document.paths[count].start)
	await _tap("Shift")
	await _tap("Esc")
	assert(editor._draft and not _tools.get_node("Shift").button_pressed)
	await _tap("Esc")
	assert(not editor._draft)
	print("PASS Ctrl join, Ctrl + Right toggle and two-stage Escape")
	print("PASS Shift finish, right-click selection and Escape")
	await _click(pos + Vector2(0, 70))
	await _tap("Double")
	await _click(pos + Vector2(80, 70))
	assert(not editor._draft and editor.document.paths.size() == count + 2)
	print("PASS double click finishes a second wall")
	await _click(pos + Vector2(0, -70))
	await _tap("Ctrl")
	await _tap("Shift")
	await _click(pos + Vector2(80, -70))
	assert(editor._draft and editor.document.paths.size() == count + 3)
	await _tap("Esc")
	assert(not editor._draft)
	print("PASS Ctrl + Shift continues the stroke")
	var panel = editor.get_node("%sketches")
	await _click(editor.get_node("%TabsOnly").get_global_rect().get_center())
	var first = panel._editing
	editor._new_sketch()
	editor.get_node("%Panels").current_tab = panel.get_index()
	for i in 6: await process_frame
	var tree = panel._list
	var point = tree.global_position + tree.get_item_area_rect(first, 0).get_center()
	await _tap("Double")
	await _click(point)
	assert(panel._editing == first)
	print("PASS double click activates sketch")
	editor._new_sketch()
	editor.get_node("%Wall").pressed.emit()
	for i in 5: await process_frame
	pos = paper.get_global_rect().get_center()
	for corner in [Vector2(-60,-60), Vector2(60,-60), Vector2(60,60), Vector2(-60,60)]:
		await _click(pos + corner)
	await _tap("Ctrl")
	await _click(pos + Vector2(-60,-60))
	assert(not editor._draft and editor._areas.size() == 1)
	editor._clear_selection()
	await _tap("Shift")
	await _tap("Right")
	await _click(pos)
	assert(editor._selected_area == 0)
	print("PASS Shift + Right selects the enclosed area")
	session._promote(session._body)
	for i in 4: await process_frame
	await _tap("Pan")
	var handle = session.get_node("%Drag")
	var origin_pixel = handle.global_position
	var prior = camera.focus
	await _click(handle.get_global_rect().get_center(), Vector2(-80, 140))
	assert(handle.global_position.distance_to(origin_pixel + Vector2(-80,140)) < 2.0)
	assert(camera.focus == prior and _tools.get_node("Pan").button_pressed)
	await _click(session.get_node("%CloseInset").get_global_rect().get_center())
	assert(not session._promoted and not session._dragging)
	await _tap("Esc")
	print("PASS camera inset receives its drag while Pan is armed")
	return true
