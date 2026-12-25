extends SceneTree

# godot --headless --path godot -s tools/test_pause.gd -- --spawn=150 --god --showpick
func _initialize() -> void:
	_run.call_deferred()

func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event)
		await process_frame

func _run() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	await _key(KEY_P)
	assert(paused)
	var t: float = game.real_time
	await process_frame
	assert(game.real_time == t)
	await _key(KEY_P)
	assert(not paused)
	game.dbg_on = false
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert(paused)
	await _key(KEY_P)
	assert(not paused)
	game.pending_lv = 1
	game._level_up()
	await process_frame
	await _key(KEY_P)
	assert(paused)
	await _key(KEY_2)
	assert(not paused and game.skills.size() == 1)
	await _key(KEY_P)
	var menu = game.get_child(-1).get_child(-1)
	var reset = menu.get_child(-1)
	var confirm = menu.get_child(-3)
	reset.pressed.emit()
	assert(paused and confirm.visible and not reset.visible)
	await _key(KEY_P)
	assert(not paused and game.skills.size() == 1)
	await _key(KEY_P)
	menu = game.get_child(-1).get_child(-1)
	menu.get_child(-1).pressed.emit()
	menu.get_child(-3).pressed.emit()
	await scene_changed
	assert(not paused and current_scene.skills.is_empty())
	print("驗證通過：暫停、恢復、切換視窗、升級選擇、取消與確認重開")
	quit()
