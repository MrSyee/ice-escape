extends SceneTree

const Game := preload("res://scenes/game.tscn")


static func enter_menu(game: Control) -> void:
	var opening = game.get_node("%Opening")
	await opening.title_revealed
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	game.get_viewport().push_input(key)
	key.pressed = false
	game.get_viewport().push_input(key)
	await opening.dismissed


func _initialize() -> void:
	run.call_deferred()


func launch(directory: String, dev: bool) -> Control:
	var game := Game.instantiate()
	game.dev_build = dev
	game.settings_path = directory.path_join("options.cfg")
	game.progress_path = directory.path_join("adventure.cfg")
	game.hard_store.directory = directory
	root.add_child(game)
	return game


func touch(point: Vector2) -> void:
	for down in [true, false]:
		var tap := InputEventScreenTouch.new()
		tap.position = root.get_screen_transform() * point
		tap.pressed = down
		Input.parse_input_event(tap)
		Input.flush_buffered_events()


func run() -> void:
	var temp := DirAccess.create_temp("ice-opening")
	var directory := temp.get_current_dir()
	var game := launch(directory, false)
	await create_timer(0.25).timeout
	touch(Vector2(240, 400))
	await process_frame
	assert(not game.get_node("%MainMenu/Center").visible)
	assert(not FileAccess.file_exists(game.settings_path))
	await enter_menu(game)
	assert(game.get_node("%MainMenu/Center").is_visible_in_tree())
	assert(root.gui_get_focus_owner() == game.get_node("%AdventureMode"))
	await process_frame
	var point: Vector2 = game.get_node("%AdventureMode").get_global_rect().get_center()
	game.queue_free()
	await process_frame

	game = launch(directory, false)
	await create_timer(0.25).timeout
	touch(point)
	await process_frame
	var opening = game.get_node("%Opening")
	assert(opening.in_menu and opening.settled and not opening.heading.visible)
	assert(game.get_node("%MainMenu/Center").is_visible_in_tree() and game.tutorial == null)
	await create_timer(4.0).timeout
	assert(not opening.waiting and not opening.heading.visible and game.tutorial == null)
	game.queue_free()
	await process_frame

	game = launch(directory, true)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	root.push_input(click)
	await process_frame
	assert(game.get_node("%Opening").in_menu)
	game.get_node("%ReplayTutorial").show()
	for viewport_size in [Vector2i(480, 800), Vector2i(480, 1040), Vector2i(552, 800), Vector2i(600, 800)]:
		root.size = viewport_size
		await process_frame
		await process_frame
		var card: Rect2 = game.get_node("%MainMenu/Center/Card").get_global_rect()
		assert(card.end.y <= game.size.y)
		var lake: Sprite2D = game.get_node("%Opening/Lake")
		var ice: Polygon2D = lake.get_node("ForegroundIce")
		var pixels := lake.texture.get_size()
		var cover := maxf(game.size.x / pixels.x, game.size.y / pixels.y)
		assert(lake.scale.is_equal_approx(Vector2.ONE * cover) and ice.scale == Vector2.ONE)
		var horizon := lake.to_global(lake.texture.get_size() * 0.5).y
		assert(ice.visible and ice.texture != lake.texture)
		assert(ice.to_global(ice.polygon[3]).y >= game.size.y - 0.5)
		for bird: Sprite2D in game.get_node("%Opening/Illustration").get_children():
			var bounds := bird.global_transform * bird.get_rect()
			assert(bounds.position.y >= 0 and bounds.end.y < card.position.y)
			assert(bounds.end.y > horizon)
	for viewport_size in [Vector2i(800, 800), Vector2i(1067, 800), Vector2i(1161, 800)]:
		root.size = viewport_size
		await process_frame
		await process_frame
		var card: Rect2 = game.get_node("%MainMenu/Center/Card").get_global_rect()
		assert(not game.get_node("%Opening/Lake/ForegroundIce").visible)
		for bird: Sprite2D in game.get_node("%Opening/Illustration").get_children():
			var bounds := bird.global_transform * bird.get_rect()
			assert(bounds.position.x > card.end.x)
	game.get_node("%DeveloperMode").pressed.emit()
	game.get_node("%ResetOpening").pressed.emit()
	assert(game.get_node("%ResetOpening").disabled)
	game.queue_free()
	await process_frame
	game = launch(directory, false)
	touch(point)
	await process_frame
	assert(not game.get_node("%Opening").in_menu)
	await enter_menu(game)
	game.queue_free()
	await process_frame
	print("Opening first play, touch and mouse skip, reset and replay passed")
	quit()
