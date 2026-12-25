extends SceneTree

const Demo := preload("res://scenes/adventure_demo.tscn")
var game
var path := "user://adventure-test-%d.cfg" % Time.get_ticks_usec()


func _initialize() -> void:
	run.call_deferred()


func tap(point: Vector2) -> void:
	for down in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.pressed = down
		touch.position = point
		root.push_input(touch, true)


func start() -> void:
	game = Demo.instantiate()
	game.progress_path = path
	root.add_child(game)
	while not game.get_node("%Opening").waiting:
		await process_frame
	tap(Vector2(240, 400))
	await create_timer(0.5).timeout
	assert(game.home.visible)


func solve(index: int) -> void:
	assert(game.stage == index)
	if index == 0:
		while game.view.locked:
			await process_frame
		var rect: Rect2 = game.view._board_rect()
		var tile: float = rect.size.x / game.view.board.extent.x
		var goal: Vector2 = rect.position + game.view._cell_center(game.view.goal_cell, tile)
		for down in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = down
			event.position = game.view.get_global_transform_with_canvas() * goal
			root.push_input(event, true)
		assert(game.view.locked)
	while not game.clear_result.visible:
		if not game.view.locked:
			assert(not game.remaining_solution.is_empty())
			game.hint.pressed.emit()
		await process_frame
	assert(game.moves == game.minimum)
	assert(game.home.scores[index] == 3)
	game.next_round.pressed.emit()
	assert(game.map.visible)
	await create_timer(0.9).timeout


func run() -> void:
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	await start()
	tap(Vector2(240,750))
	assert(game.map.visible)
	tap(game.map.STOPS[4])
	assert(game.stage == -1 and game.map.selected == 0)
	tap(game.map.START.get_center())
	while game.view.locked:
		await process_frame
	game.get_node("%Menu").pressed.emit()
	game.get_node("%Leave").pressed.emit()
	assert(game.map.visible and game.home.scores.is_empty())
	tap(game.map.START.get_center())
	await solve(0)
	assert(game.home.fish() == 10 and game.map.selected == 1)
	tap(game.map.HOME.get_center())
	tap(Vector2(62,750))
	tap(Vector2(48,755))
	tap(Vector2(269,387))
	assert(game.home.fish() == 0 and game.home.placed.has(0))
	tap(Vector2(62,750))
	tap(Vector2(145,755))
	assert(game.home.choice == -1)
	tap(Vector2(48,755))
	tap(Vector2(276,354))
	var moved: Vector2 = game.home.placed[0]
	assert((game.home.world_transform() * moved).distance_to(Vector2(276,354)) < 1)
	game.queue_free()
	await process_frame
	await start()
	assert(game.home.placed[0] == moved and game.home.fish() == 0)
	tap(Vector2(240,750))
	tap(game.map.STOPS[0])
	await create_timer(0.3).timeout
	tap(game.map.START.get_center())
	await solve(0)
	assert(game.home.fish() == 0)
	for i in range(1,10):
		tap(game.map.START.get_center())
		await solve(i)
		assert(game.home.scores.size() == i + 1)
	tap(game.map.HOME.get_center())
	assert(game.home.fish() == 90 and game.home.residents.size() == 9)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Adventure: title, locks, 10 wins, fish, placement, reload and replay OK")
	quit()
