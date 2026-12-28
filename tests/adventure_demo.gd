extends SceneTree

const Demo := preload("res://scenes/adventure_demo.tscn")
const MINIMA := [
	[1,2,3], [2,3,4], [2,3,4], [3,4,5], [3,5,6],
	[4,6,7], [4,6,7], [5,7,8], [5,7,9], [6,9,10],
]
const SNOW_MINIMA := [
	[1,2,3], [2,3,4], [6,5,5,5,3], [6,7,6], [4,8,5],
	[7,4,7,4,8], [5,4,7], [7,7,4,6,7,7], [5,5,7,6,7], [4,6,6,5,9,8],
]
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


func check_diagonal_facing() -> void:
	var walk = game.home
	var origin: Vector2 = walk.hero
	var touch := InputEventScreenTouch.new()
	touch.position = walk._pad()
	touch.pressed = true
	root.push_input(touch, true)
	var drag := InputEventScreenDrag.new()
	drag.position = touch.position + Vector2(44, -44)
	root.push_input(drag, true)
	walk._process(0.016)
	touch.pressed = false
	root.push_input(touch, true)
	assert(walk.hero.x > origin.x and walk.hero.y < origin.y)
	assert(walk.stick.is_zero_approx() and walk.camera_center.x > origin.x)
	for x in [-1, 1]:
		for y in [-1, 1]:
			# Cross 45 degrees repeatedly, approaching from each pose.
			for side in [0, x, 0]:
				for width in [0.7 if side == 0 else 1.4, 0.96, 1.04, 0.96]:
					walk.stick = Vector2(x * width, y).normalized()
					walk._process(0.008)
					assert(walk.moving and walk.facing_side == side)
					if side == 0:
						assert(walk.facing_back == (y < 0))
			walk.hero = origin
			walk.camera_center = origin
	walk.stick = Vector2.ZERO


func click_cell(cell: int) -> void:
	var rect: Rect2 = game.view._board_rect()
	var tile: float = rect.size.x / game.view.board.extent.x
	var point: Vector2 = rect.position + game.view._cell_center(cell, tile)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = game.view.get_global_transform_with_canvas() * point
		root.push_input(event, true)


func solve(index: int) -> void:
	assert(game.stage == index)
	var minima: Array = (MINIMA if game.port else SNOW_MINIMA)[index]
	var count := minima.size()
	var data: Array = (game.Port.STAGES if game.port else game.World.STAGES)[index]
	var board = game.view.board
	assert(data[2].size() == count)
	var before: int = game.home.fish()
	for part in range(game.part, count):
		assert(game.part == part)
		assert(game.get_node("%Round").text == "%d / %d" % [part + 1, count])
		assert(game.view.board == board and board.extent == Vector2i(16,16))
		assert(board.fixed_cells.is_empty() and board.seal == -1 and board.mirrors.is_empty())
		var exited: bool = not game.port and count > 3 and part == count - 1
		assert(game.view.positions.size() == data[5].size() - int(exited))
		assert(game.view.goal_piece == data[2][part][1])
		if not game.port:
			assert(game.mission == data[2][part][2])
			assert(game.view.goal_icon == game.World.ICONS[game.mission])
			var riders := []
			for j in part:
				var target: Array = data[2][j]
				if target[2] == game.World.BABY and target[1] < game.view.positions.size():
					riders.append(target[1])
			assert(game.view.carriers == riders)
			if index == 2 and part == 3:
				assert(riders == [1])
			if game.view.positions.size() > 1:
				check_team(board, game.view.positions, game.view.goal_cell, game.view.goal_piece)
		check_corner(board, game.view.goal_cell)
		assert(game.minimum == minima[part])
		assert(game.view.goal_cell == data[2][part][0])
		if game.port:
			assert(board.holes.size() == (2 if index < 6 else 4))
			for hole in board.holes:
				assert(board.walls[hole] == 0)
			var plain := preload("res://scripts/solver.gd").new()
			plain.forbid_gimmick = true
			var result := plain.solve(board, game.view.positions, game.view.goal_cell,
					game.view.goal_piece, 18000, null, game.minimum)
			assert(result.status == "no_solution_within_limit")
		await solve_part()
		if part + 1 < count:
			assert(game.home.fish() == before and not game.unlocked)
			assert(game._runs()[index].size() == part + 1)
			assert(game.next_round.text == "다음 판")
		else:
			assert(game._scores()[index] == 3 and not game._runs().has(index))
		var finish: PackedInt32Array = game.view.positions.duplicate()
		var reload_snow: bool = not game.port and index == 2 and part in [2, 3]
		if reload_snow or (game.port and index == 0 and part == 0):
			game.queue_free()
			await process_frame
			await start()
			tap(Vector2(240,750))
			tap(game.map.START.get_center())
			assert(game.port == (index == 0) and game.part == part + 1)
			if index == 2:
				assert(game.home.chicks == part - 1)
			board = game.view.board
		else:
			game.next_round.pressed.emit()
		if part + 1 < count:
			if not game.port and data[2][part][2] == game.World.EXIT:
				finish.resize(finish.size() - 1)
			assert(game.view.positions == finish)
	assert(game.map.visible)
	await create_timer(0.9).timeout


func solve_part() -> void:
	while not game.clear_result.visible:
		if not game.view.locked:
			assert(not game.remaining_solution.is_empty())
			var action: int = game.remaining_solution[0]
			var piece := action >> 2
			var dir := action % 4
			if game.view.selected != piece:
				click_cell(game.view.positions[piece])
			var path: PackedInt32Array = game.view.board.trace(game.view.positions, piece, dir)
			for cell in path:
				assert(game.view.board.walls[cell] != 15)
			click_cell(game.view._first_step(dir, path))
			assert(game.view.locked, str([game.port, game.stage, game.part, action]))
		await process_frame
	assert(game.moves == game.minimum)
	assert(game.clear_panel.get_node("Inset/Content/Title").text == "최단 클리어!")


func check_shortcut(button: String) -> void:
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var main := current_scene
	main.progress_path = path
	while not main.get_node("%Opening").waiting:
		await process_frame
	tap(Vector2(240, 400))
	await create_timer(0.6).timeout
	var rank := preload("res://scripts/difficulty.gd")
	rank.load_index()
	var classic := rank.classic_round(0)
	main._open_round(classic)
	main.get_node("%DeveloperMode").pressed.emit()
	assert(main.get_node(button).is_visible_in_tree())
	main.get_node(button).pressed.emit()
	await scene_changed
	game = current_scene
	assert(game.home.visible == (button == "%VillageButton"))
	assert(game.map.visible == (button == "%AdventureButton"))
	assert(not game.get_node("%MainMenu").visible)
	game.map.go_home.emit()
	game.home.modes.emit()
	game.get_node("%ClassicMode").pressed.emit()
	assert(game.get_node("%Continue").is_visible_in_tree())
	assert(game.view.board == classic.board and game.view.positions == classic.positions)
	game.get_node("%ModeBack").pressed.emit()
	game.get_node("%DeveloperMode").pressed.emit()
	game.get_node("%AdventureButton").pressed.emit()
	assert(game.map.visible and not game.get_node("%MainMenu").visible)
	game.queue_free()
	await process_frame


func check_corner(board, goal: int) -> void:
	assert(goal % 16 not in [0, 15] and goal >= 16 and goal < 240)
	assert(not board.island.grow(1).has_point(Vector2i(goal % 16, goal >> 4)))
	assert(board.walls[goal] in [3, 6, 9, 12])


func check_team(board, positions: PackedInt32Array, goal: int, piece: int) -> void:
	assert(not preload("res://scripts/difficulty.gd").can_solve_alone(board, positions, goal, piece))


func check_occupied_exit() -> void:
	var data: Array = game.World.STAGES[2]
	var board = game.Rounds.make_board(data, false)
	var goal: int = data[2][0][0]
	for part in [0, 2]:
		var start := PackedInt32Array([data[5][0], goal] if part == 0 else [1, 17])
		var round_data = game.Rounds.puzzle(data, part, board, start)
		var result = round_data.puzzle
		assert(round_data.positions == start)
		assert(result.goal_piece == data[2][part][1] and not start.has(result.goal_cell))
		check_corner(board, result.goal_cell)
		check_team(board, start, result.goal_cell, result.goal_piece)
		for action in result.solution:
			start[action >> 2] = board.stop(start, action >> 2, action & 3)
		assert(start[result.goal_piece] == result.goal_cell)


func check_detour() -> void:
	game.port = false
	game._show_map()
	game._play_stage(2)
	while game.view.locked:
		await process_frame
	for action in [0, 2, 0, 1, 7, 4, 3, 2]:
		game._select(action >> 2, false)
		await game._move(action % 4)
	assert(game.clear_result.visible)
	assert(game.clear_panel.get_node("Inset/Content/Title").text == "임무 성공!")
	game.next_round.pressed.emit()
	await solve_part()


func check_home_activities() -> void:
	var home = game.home
	var pier: Vector2 = home.Scenery.PIER
	assert(home.walkable(pier) and not home.walkable(pier + Vector2(50, 20)))
	for tree in home.Scenery.GROVES:
		assert(not home.walkable(tree))
	var activities := {}
	var returned := {}
	for frame in 340:
		home._wander(0.05)
		for npc in home.residents.slice(0, 4):
			assert(home.walkable(npc.pos))
			if npc.active:
				assert(npc.pos == npc.station and not npc.walking)
				activities[npc.action] = true
			elif npc.pos == npc.home and activities.has(npc.action):
				returned[npc.action] = true
		assert(home.residents[2].active == home.residents[3].active)
	assert(returned.has_all(["fish", "rest", "play"]))


func check_friends(count: int) -> void:
	assert(game.home.visible and game.home.residents.size() == count + game.home.chicks)
	for i in count:
		assert(game.home.residents[i].color == i)


func check_reset() -> void:
	var original := FileAccess.get_file_as_bytes(path)
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var main := current_scene
	main.progress_path = path
	while not main.get_node("%Opening").waiting:
		await process_frame
	tap(Vector2(240, 400))
	await create_timer(0.6).timeout
	var classic := preload("res://scripts/difficulty.gd").classic_round(0)
	main._open_round(classic)
	await create_timer(1.0).timeout
	main.get_node("%Layout").hide()
	assert(not main.get_node("%ResetAdventure").is_visible_in_tree())
	main.get_node("%DeveloperMode").pressed.emit()
	main.get_node("%ResetAdventure").pressed.emit()
	assert(main.get_node("%ConfirmReset").is_visible_in_tree())
	assert(main.get_node("%ModeBack").has_focus())
	main.get_node("%ModeBack").pressed.emit()
	assert(main.get_node("%ResetAdventure").is_visible_in_tree())
	assert(FileAccess.get_file_as_bytes(path) == original)
	for i in 2:
		main.get_node("%ResetAdventure").pressed.emit()
		main.get_node("%ConfirmReset").pressed.emit()
		await scene_changed
		main = current_scene
		assert(main.progress_path == path)
		assert(main.view.board == classic.board and main.view.positions == classic.positions)
		assert(main.map.visible and main.map.selected == 0 and not main.map.can_switch)
		assert(main.home.scores.is_empty() and main.home.port_scores.is_empty())
		assert(main.home.placed.has(0) and main.home.fish() == 0)
		assert(main.runs.values() == [{}, {}] and main.checkpoints.values() == [{}, {}])
		main.map.go_home.emit()
		assert(main.home.friends == 0 and main.home.chicks == 0 and main.home.residents.is_empty())
		if i == 0:
			main.home.modes.emit()
			main.get_node("%DeveloperMode").pressed.emit()
	main.home.adventure.emit()
	main._play_stage(0)
	assert(main.part == 0 and main.view.positions.size() == 1)
	main.queue_free()
	await process_frame


func check_release_menu() -> void:
	var save := "user://release-test-%d.cfg" % Time.get_ticks_usec()
	for attempt in 3:
		if attempt == 2:
			# Simulate a village save created before tutorials existed.
			var legacy := ConfigFile.new()
			assert(legacy.load(save) == OK)
			legacy.erase_section_key("home", "tutorial_seen")
			assert(legacy.save(save) == OK)
		var main = load("res://scenes/game.tscn").instantiate()
		main.dev_build = false
		main.progress_path = save
		root.add_child(main)
		current_scene = main
		main.get_node("%Opening").in_menu = true
		main._open_main_menu()
		for button in ["%OriginalMode", "%FeverMode", "%DeveloperMode", "%ConfirmReset"]:
			assert(not main.get_node(button).is_visible_in_tree())
			main.get_node(button).pressed.emit()
			assert(main.get_node("%AdventureMode").is_visible_in_tree() and current_scene == main)
		main.get_node("%ClassicMode").pressed.emit()
		assert(not main.get_node("%ClassicSizes").is_visible_in_tree())
		main.get_node("%ModeBack").pressed.emit()
		var replay = main.get_node("%ReplayTutorial")
		assert(replay.is_visible_in_tree() == (attempt > 0))
		if attempt == 1:
			var before := FileAccess.get_file_as_bytes(save)
			replay.pressed.emit()
			assert(main.tutorial.finish_label == "메인 메뉴로")
			main.tutorial.get_node("Skip").pressed.emit()
			assert(replay.is_visible_in_tree() and FileAccess.get_file_as_bytes(save) == before)
		main.get_node("%AdventureMode").pressed.emit()
		if attempt == 0:
			assert(main.tutorial.finish_label == "모험 시작")
			main.tutorial.get_node("Skip").pressed.emit()
		if attempt == 2:
			assert(main.get_node("%AdventureButton").is_visible_in_tree())
			assert(main.get_node("%VillageButton").is_visible_in_tree())
			assert(not main.get_node("%ResetAdventure").is_visible_in_tree())
			main.get_node("%AdventureButton").pressed.emit()
			await scene_changed
			assert(current_scene.map.visible)
			current_scene.map.go_home.emit()
			current_scene.home.modes.emit()
			current_scene.get_node("%AdventureMode").pressed.emit()
			current_scene.get_node("%VillageButton").pressed.emit()
			assert(current_scene.home.visible)
			assert(current_scene.reset_progress() == OK)
			break
		await scene_changed
		game = current_scene
		assert(game.stage == 0 and game.part == attempt and not game.visited)
		assert(game.view.locked and game.view.drop_progress < 1.0)
		while game.view.drop_progress < 1.0:
			assert(game.view.landing_time < 0.0)
			await process_frame
		assert(game.view.landing_time >= 0.0 and game.view.locked)
		await solve_part()
		if attempt == 0:
			game._return_to_menu()
			assert(game.get_node("%AdventureMode").is_visible_in_tree())
			assert(not game.map.visible and not game.visited)
		else:
			while game.part + 1 < game._part_count():
				game.next_round.pressed.emit()
				assert(game.view.landing_time >= 0.0 and game.view.locked)
				await solve_part()
			assert(game.next_round.text == "내 마을로" and not game.visited)
			game.next_round.pressed.emit()
			assert(game.home.visible and game.visited)
		game.queue_free()
		await process_frame
	var config := ConfigFile.new()
	assert(config.load(save) == OK and not config.get_value("home", "visited"))
	current_scene.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save))
	print("Release menu and first adventure passed")


func run() -> void:
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	await check_release_menu()
	await check_shortcut("%VillageButton")
	await check_shortcut("%AdventureButton")
	await start()
	check_friends(0)
	check_diagonal_facing()
	tap(Vector2(240,750))
	assert(game.map.visible)
	tap(game.map.SWITCH.get_center())
	assert(not game.port)
	tap(game.map.STOPS[4])
	assert(game.stage == -1 and game.map.selected == 0)
	tap(game.map.START.get_center())
	while game.view.locked:
		await process_frame
	game.get_node("%Menu").pressed.emit()
	game.get_node("%Leave").pressed.emit()
	assert(game.map.visible and game.home.scores.is_empty())
	tap(game.map.START.get_center())
	await solve_part()
	var finish: PackedInt32Array = game.view.positions.duplicate()
	assert(game.home.fish() == 0 and game.home.scores.is_empty())
	game.next_round.pressed.emit()
	while game.view.locked:
		await process_frame
	game.get_node("%Menu").pressed.emit()
	game.get_node("%Leave").pressed.emit()
	assert(game.map.visible and game.map.selected == 0)
	game.queue_free()
	await process_frame
	await start()
	tap(Vector2(240,750))
	tap(game.map.START.get_center())
	assert(game.part == 1 and game.view.positions == finish)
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
		if i % 2 == 0:
			while game.view.locked:
				await process_frame
			game._return_to_menu()
			tap(game.map.HOME.get_center())
			check_friends(i >> 1)
			game.queue_free()
			await process_frame
			await start()
			check_friends(i >> 1)
			tap(Vector2(240,750))
			tap(game.map.START.get_center())
		await solve(i)
		assert(game.home.scores.size() == i + 1)
	tap(game.map.HOME.get_center())
	assert(game.home.fish() == 90)
	check_friends(4)
	check_home_activities()
	tap(Vector2(240,750))
	assert(game.map.port and game.map.selected == 0)
	tap(game.map.SWITCH.get_center())
	assert(not game.port and game.map.selected == 9)
	tap(game.map.SWITCH.get_center())
	for i in 10:
		tap(game.map.START.get_center())
		await solve(i)
		assert(game.home.port_scores.size() == i + 1)
	game.queue_free()
	await process_frame
	await start()
	assert(game.port and game.home.fish() == 190 and game.home.placed[0] == moved)
	assert(game.home.scores.size() == 10 and game.home.port_scores.size() == 10)
	for sheets in [game.home.profiles, game.home.backs]:
		assert(sheets.size() == 5)
		for sheet in sheets:
			assert(sheet.get_size() == Vector2(512,256))
			var pixels: Image = sheet.get_image()
			var first := pixels.get_region(Rect2i(0,0,256,256))
			var second := pixels.get_region(Rect2i(256,0,256,256))
			assert(first.get_used_rect().has_area() and second.get_used_rect().has_area())
			assert(first.get_data() != second.get_data())
	check_friends(4)
	assert(game.home.chicks == 10)
	for npc in game.home.residents.slice(4):
		assert(npc.chick and game.home.walkable(npc.pos))
		var start: Vector2 = npc.pos
		for i in 100:
			game.home._wander(0.05)
			if npc.pos != start:
				break
		assert(npc.pos != start)
	check_occupied_exit()
	await check_detour()
	assert(game.home.friends == 4)
	game.queue_free()
	await process_frame
	await check_reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Adventure: title, locks, 72 puzzles, fish, placement, reload, replay and reset OK")
	quit()
