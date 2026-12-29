extends SceneTree

# Run VR first, then Desktop in a second process. No broker or public room.
# Set TX_TEST_DIR to the same fresh directory in both processes.
# Only readiness flags cross the filesystem. Edits travel over SketchLink.
func _barrier(role: String, step: String) -> void:
	var folder := OS.get_environment("TX_TEST_DIR")
	assert(folder.is_absolute_path())
	FileAccess.open(folder.path_join(step + role), FileAccess.WRITE).close()
	var other := "VR" if role == "Desktop" else "Desktop"
	while not FileAccess.file_exists(folder.path_join(step + other)):
		await process_frame

func _has_tip(node: MeshInstance3D, tip: Vector3) -> bool:
	if not is_instance_valid(node) or not node.mesh:
		return false
	for point in node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if point.distance_to(tip) < 0.001:
			return true
	return false

func _edits(role, editor, world):
	var station = editor.document.paths.filter(func(p): return p.tail == "1623.290.claw_crane.3")[0]
	var plan = editor.world
	var spatial = world.get_node("SpatialView")._layers[0]._paths
	var count = editor.document.paths.size()
	var session = root.get_node("Main/Intercom")
	if role == "VR":
		session._open(&"Call")
	await _barrier(role, "ready")
	for author in ["Desktop", "VR"]:
		if role == author:
			editor._clear_selection()
			editor._change_style(1)
			editor._draw_click(station.points[0], station.start, false, false)
			editor._draw_click(station.points[0] + Vector2(18, 13 if role == "VR" else -13), -1, true, false)
		while editor.document.paths.size() == count:
			await process_frame
		var wall = editor.document.paths.back()
		var id = wall._path_id
		assert(wall.style == "wall" and editor.document.heights.has(wall.finish))
		var tip = Vector3(wall.points[-1].x, editor.document.heights[wall.finish], wall.points[-1].y) * 0.1
		while not spatial._by_id.has(id):
			await process_frame
		if role == "VR" and author == "Desktop":
			assert(not editor.is_visible_in_tree())
			assert(_has_tip(spatial._by_id[id].node, tip))
			print("PASS live spatial update while VR plan hidden")
			var page = root.get_node("Main/SketchLink")._drawing
			if page._preparing:
				while page._preparing:
					await process_frame
				assert(not editor.visible and not page.is_visible_in_tree())
				print("PASS edit received during preparation, stowed plan stayed closed")
			session._open(&"Plan")
		while not editor.is_visible_in_tree() or not plan._lines.has(id):
			await process_frame
		var ink = plan._lines[id]
		var stroke = spatial._by_id[id].node
		assert(_has_tip(ink, tip) and _has_tip(stroke, tip))
		print("PASS ", role, " sees ", author, " wall ", id, " in plan and spatial at ", tip)
		await _barrier(role, author + "-draw")
		if role == author:
			editor._back()
		while editor.document.paths.size() != count or plan._lines.has(id) or spatial._by_id.has(id):
			await process_frame
		await process_frame
		assert(not _has_tip(ink, tip) and not _has_tip(stroke, tip))
		print("PASS ", role, " sees ", author, " undo in plan and spatial")
		await _barrier(role, author + "-undo")

	await _label_and_delete(role, editor, world)

func _label_and_delete(role, editor, world):
	# Existing annotated connective in fishfacerazor3, also used in TunnelX's
	# hidden editor regression. Delete the path itself after changing the text.
	var index := 9545
	var original = editor.document.paths[index]
	var id = original._path_id
	var before = original._label.get("text", "")
	var layer = world.get_node("SpatialView")._layers[0]
	var session = root.get_node("Main/Intercom")
	if role == "VR":
		session._open(&"Call")
	await _barrier(role, "label-ready")
	if role == "Desktop":
		editor._selected.assign([index])
		editor._publish_selection()
		editor._write_text()
		var box = editor.get_node("%WriteTextDialog")._text
		box.text = "Claw Crane test"
		box.text_changed.emit()
		editor._clear_selection()
	while not layer._notes.any(func(n): return n.text.strip_edges() == "Claw Crane test"):
		await process_frame
	if role == "VR":
		session._open(&"Plan")
	await process_frame
	assert(editor.document.paths[index]._label.text.strip_edges() == "Claw Crane test")
	assert(editor.get_node("%PlanLabels")._items.has(index))
	print("PASS ", role, " changed label in plan and spatial")
	await _barrier(role, "label")
	if role == "Desktop":
		editor._selected.assign([index])
		editor._publish_selection()
		editor._delete_selected()
	while editor.document._paths_by_id.has(id) or layer._notes.any(func(n): return n.path_id == id):
		await process_frame
	print("PASS ", role, " deleted annotated path")
	await _barrier(role, "delete")
	if role == "Desktop":
		editor._back()
	while not editor.document._paths_by_id.has(id):
		await process_frame
	await _barrier(role, "restore")
	if role == "Desktop":
		editor._back()
	while editor.document._paths_by_id[id]._label.get("text", "") != before:
		await process_frame
	print("PASS ", role, " restored original path and text")
	await _barrier(role, "original")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	create_timer(45).timeout.connect(func(): push_error("Pair timed out"); quit(1))
	var role := OS.get_cmdline_user_args()[0]
	assert(role in ["VR", "Desktop"])
	var main = load("res://Intercom" + role + ".tscn").instantiate()
	main.add_to_group("local_intercom")
	root.add_child(main)
	main._local_link()
	var session = main.get_node("Intercom")
	var page = main.get_node("SketchLink")._drawing
	var world = main.get_node("WorldFrame")
	var editor = page.get_node("%Editor")
	if role == "VR":
		await editor._load_file(OS.get_environment("HOME").path_join("data/cuccexpo/drawings/290/fishfacerazor3.xml"))
		# Match IntercomPair. A peer that joins before the first published pose
		# gets a spawn near the empty world origin.
		while not world._source: await process_frame
		await physics_frame
		await process_frame
		print("HOSTING")
		main.multiplayer.peer_disconnected.connect(func(_id): quit())
	while main._pc.RemotePlayers.is_empty() or not world._source:
		await process_frame
	for i in 8:
		await process_frame
	assert(world._source._state.doc == editor.document)
	if role == "Desktop":
		assert(not editor.get_node("%sketches")._editing)
		editor.get_node("%sketches/Targets/Edit").pressed.emit()
		page._find()
	assert(world.get_node("SpatialView")._layers.size() == 1)
	assert(page._overhead.get_world_3d() == main.get_world_3d())
	assert(page._plan.get_world_3d() != main.get_world_3d())
	if role == "VR":
		session._open(&"Plan")
		print("PASS VR received desktop avatar")
		await _edits(role, editor, world)
		return
	while session._feeds.is_empty():
		await process_frame
	assert(session._maximized and page.get_node("Overhead").visible)
	assert(is_equal_approx(page._plan.size, 10.0))
	var remote = main._pc.RemotePlayers[0]
	session._promote(remote)
	session.get_node("%FollowPlan").pressed.emit()
	for i in 5:
		await process_frame
	assert(session.follow_target == remote)
	assert(page._layer.to_global(editor.camera.focus).distance_to(remote.global_position) < 0.05)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://intercom-plan.png")
	var display = session._display
	if DisplayServer.get_name() == "headless":
		display.size = Vector2i(1280, 800)
		for i in 4:
			await process_frame
	display.notify_mouse_entered()
	var centre = page._drawing.global_position + page._drawing.size * Vector2(0.25, 0.75)
	var motion = InputEventMouseMotion.new()
	motion.position = centre
	motion.relative = Vector2(16, 8)
	display.push_input(motion, true)
	var wheel = InputEventMouseButton.new()
	wheel.position = centre
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	var size = editor.camera.size
	display.push_input(wheel, true)
	await process_frame
	assert(editor.camera.size < size and session.follow_target == remote)
	var pen = InputEventMouseButton.new()
	pen.position = centre
	pen.button_index = MOUSE_BUTTON_LEFT
	pen.button_mask = MOUSE_BUTTON_MASK_LEFT
	pen.pressed = true
	display.push_input(pen, true)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = centre + motion.relative
	display.push_input(motion, true)
	pen.position = motion.position
	pen.button_mask = 0
	pen.pressed = false
	display.push_input(pen, true)
	await process_frame
	assert(editor._draft and session.follow_target == remote)
	editor._cancel_draft()
	print("PASS left drag starts drawing and retains follow")
	var start = editor.camera.focus
	var press = InputEventMouseButton.new()
	press.position = centre
	press.button_index = MOUSE_BUTTON_MIDDLE
	press.pressed = true
	press.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	display.push_input(press, true)
	motion.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	motion.position += motion.relative
	display.push_input(motion, true)
	press.pressed = false
	press.button_mask = 0
	press.position = motion.position
	display.push_input(press, true)
	for i in 3:
		await process_frame
	assert(session.follow_target == null and not editor.camera.focus.is_equal_approx(start))
	assert(page.get_node("Overhead").visible and session.get_node("%Hint").text.begins_with("Free view"))
	print("PASS wheel zoom keeps follow, middle drag pans and releases follow with avatars visible")
	session._open(&"Extra")
	await process_frame
	var lighting = session.get_node("%Extra").get_child(0)
	assert(lighting.is_visible_in_tree() and not page.is_visible_in_tree())
	assert(lighting.get_node("%SpotDiameterText").text.contains("0.52"))
	lighting.get_node("%Headtorch").value = 3.0
	assert(lighting._torch.light_energy == 3.0)
	lighting.get_node("%Headtorch").value = 2.0
	print("PASS ", session.get_node("%Apps/Extra").text, " independent of plan")
	session._open(&"Call")
	session._promote(main._pc.LocalPlayer)
	await process_frame
	session._tiles[main._pc.LocalPlayer].get_node("Follow").pressed.emit()
	session._open(&"Plan")
	for i in 3:
		await process_frame
	assert(session.follow_target == main._pc.LocalPlayer)
	var separation = main._pc.LocalPlayer.global_position.distance_to(remote.global_position)
	assert(separation > 1.0 and separation < 3.0)
	assert(remote.global_position.distance_to(world._spawn) < 0.5)
	print("PASS spawn at Claw Crane, separation ", separation)
	await _edits(role, editor, world)
	assert(session.follow_target == main._pc.LocalPlayer)
	session._toggle()
	await process_frame
	assert(not session._maximized)
	print("PASS plan, live camera, follow, local edit and undo, tablet")
	quit()
