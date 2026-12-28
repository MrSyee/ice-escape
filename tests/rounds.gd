extends SceneTree

const Game := preload("res://scenes/game.tscn")
const Board := preload("res://scripts/board.gd")
const Solver := preload("res://scripts/solver.gd")

var game
var view
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func idle(allow_clear := false) -> bool:
	var deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		if game.board_number > 0 and (not view.locked or (allow_clear and game.clear_result.visible)):
			return true
		await process_frame
	check(false, "round or animation did not finish within 15s")
	return false


func click_at(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)


func click_cell(cell: int) -> void:
	var area: Rect2 = view._board_rect()
	var local: Vector2 = area.position + view._cell_center(cell, area.size.x / 16.0)
	click_at(view.get_global_transform_with_canvas() * local)


func choose_direction(dir: int) -> void:
	var index: int = view.choices.find(dir)
	check(index >= 0, "expected direction absent in route picker")
	if index < 0:
		return
	var area: Rect2 = view._board_rect()
	var button: Rect2 = view._choice_rect(index, area.size)
	click_at(view.get_global_transform_with_canvas() * (area.position + button.get_center()))


func move(piece: int, dir: int) -> bool:
	var path: PackedInt32Array = view.board.trace(view.positions, piece, dir)
	check(not path.is_empty(), "solution proposed an invalid move")
	if path.is_empty():
		return false
	if view.selected != piece:
		click_cell(view.positions[piece])
	check(view.selected == piece, "piece selection did not reach Control")
	click_cell(path[-1])
	if not view.choices.is_empty():
		choose_direction(dir)
	check(view.locked, "accepted route did not lock animation")
	return await idle(true)


func run() -> void:
	root.size = Vector2i(480, 800)
	var reserve_dir := DirAccess.create_temp("ice-test")
	game = Game.instantiate()
	game.hard_store.directory = reserve_dir.get_current_dir()
	root.add_child(game)
	await preload("res://tests/opening.gd").enter_menu(game)
	view = game.view
	check(game.next_hard_board.is_started() and game.board_number == 0, "first hard board prepares in main menu")
	var options: HBoxContainer = game.get_node("%ClassicRules")
	game.get_node("%ClassicSizes").get_child(2).button_pressed = true
	for setting in [game.Generator.Rules.MIXED, game.Generator.Rules.MIRRORS, game.Generator.Rules.HARD, game.Generator.Rules.BASIC]:
		game.get_node("%ClassicMode").pressed.emit()
		check(options.is_visible_in_tree() and options.get_child_count() == 4, "classic menu has four choices")
		for i in 4:
			check(options.get_child(i).text == ["1단계", "2단계", "3단계", "혼합"][i], "short classic labels")
		options.get_child(game.RULE_CHOICES.find(setting)).button_pressed = true
		game.rng.seed = 3845
		game.get_node("%Start").pressed.emit()
		if not await idle():
			finish()
			return
		check(game.classic_rules == setting, "new game uses selected rules")
		check(not view.show_goal_candidates, "only the active classic goal is drawn")
		if setting in [game.Generator.Rules.BASIC, game.Generator.Rules.MIRRORS]:
			check(game.minimum in [1, 2, 3], "easy classic opening")
		if setting == game.Generator.Rules.HARD:
			check(game.minimum >= 10 and game.get_node("%Goal").text == "3단계", "hard round")
			check(game.next_hard_board.is_started(), "hard reserve starts during play")
			var first_board = view.board
			var goals := PackedInt32Array()
			for round_id in range(1, 6):
				check(view.board == first_board and game.round_number == round_id, "retain hard board for five rounds")
				check(not goals.has(view.goal_cell), "fresh goal on the same board")
				goals.append(view.goal_cell)
				for action: int in game.initial_solution:
					if not await move(action >> 2, action % 4):
						finish()
						return
				check(game.clear_result.visible, "hard round completed")
				check(game.worker.is_started() == (round_id < 5), "prefetch only within a hard board")
				if round_id == 2:
					game.retry.pressed.emit()
					check(not game.worker.is_started() and game.pending_goal == null, "retry drops pending goal")
					check(view.positions == game.start_positions and game.round_number == 2, "retry keeps round")
					for action: int in game.initial_solution:
						if not await move(action >> 2, action % 4):
							finish()
							return
				if round_id < 5:
					var end_positions: PackedInt32Array = view.positions.duplicate()
					game.next_round.pressed.emit()
					if not await idle():
						finish()
						return
					check(game.start_positions == end_positions, "carry all five penguins into next round")
			var deadline := Time.get_ticks_msec() + 20000
			while game.hard_store.available().size() < 3 and Time.get_ticks_msec() < deadline:
				await process_frame
			check(game.hard_store.available().size() == 3, "three ready boards before transition")
			var reopened := preload("res://scripts/hard_reserve.gd").new(reserve_dir.get_current_dir())
			var cancelled := Semaphore.new()
			cancelled.post()
			var saved := reopened.prepare(game.rng, cancelled)
			check(not saved.is_empty(), "verified reserve survives reopening without generation")
			check(not reopened.claim(view.board), "played geometry remains excluded after reopening")
			var previous_board = view.board
			var began := Time.get_ticks_msec()
			game.next_round.pressed.emit()
			while view.board == previous_board and Time.get_ticks_msec() < began + 2000:
				await process_frame
			check(view.board != previous_board, "ready reserve delivered before drop animation finishes")
			print("Ready hard board handoff: %d ms" % (Time.get_ticks_msec() - began))
			check(game.next_hard_board.is_started(), "reserve refilled after consumption")
			check(not saved.is_empty() and saved.board.walls == view.board.walls
					and saved.positions == game.start_positions and saved.puzzle.solution == game.initial_solution,
					"saved opening retains its layout, pieces and certified route")
			if not await idle():
				finish()
				return
			check(game.board_number == 2 and game.round_number == 1 and game.minimum >= 10, "next hard opening")
		if setting == game.Generator.Rules.BASIC:
			check(view.board.mirrors.is_empty(), "basic board has no mirrors")
			# Changing the new-game selector cannot change the continued session.
			var old_board = view.board
			game._return_to_menu()
			game.get_node("%ClassicMode").pressed.emit()
			options.get_node("Mirrors").button_pressed = true
			game.get_node("%Continue").pressed.emit()
			check(view.board == old_board and game.classic_rules == setting, "continue retains rules")
		else:
			if setting == game.Generator.Rules.MIRRORS:
				check(view.board.mirrors.size() == 2, "mirror game has two mirrors")
			game._return_to_menu()
	game.rng.seed = 81473

	# Both routes cross cell 69. Right turns south, down turns east.
	var fixture := Board.new()
	fixture.mirrors[37] = 3
	fixture.mirrors[66] = 3
	# Fixed corner targets for subsequent rounds of the input fixture.
	for cell in [106, 110, 155, 189, 201, 219]:
		fixture.add_wall(cell, 1)
		fixture.add_wall(cell, 2)
		fixture.targets[cell] = -1
	view.board = fixture
	view.positions = PackedInt32Array([34, 12, 16, 160, 224])
	game.start_positions = view.positions.duplicate()
	view.goal_cell = 0
	view.goal_piece = 0
	click_cell(34)
	click_cell(34)
	check(view.selected == -1 and view._routes().is_empty() and game.moves == 0,
			"clicking the selected piece clears selection and routes")
	click_cell(34)
	click_cell(69)
	var area: Rect2 = view._board_rect()
	var outside := Vector2(area.get_center().x, -8.0)
	click_at(view.get_global_transform_with_canvas() * outside)
	check(view.selected == -1 and view.choices.is_empty() and game.moves == 0,
			"clicking outside the board Control clears selection and route choices")
	for dir in [1, 2]:
		click_cell(34)
		click_cell(69)
		check(view.choices.size() == 2 and not view.locked and game.moves == 0,
				"crossing routes need an explicit choice")
		choose_direction(dir)
		check(view.locked, "choosing a route must start animation")
		click_cell(69)
		if not await idle():
			finish()
			return
		check(view.positions[0] == (245 if dir == 1 else 79), "chosen route endpoint")
		check(game.moves == 1, "double tap counted during animation")
		click_at(game.restart.get_global_rect().get_center())
		check(game.moves == 0 and view.positions == game.start_positions, "restart restored round")

	view.goal_cell = 245
	game.minimum = 1
	check(not game.has_node("%Minimum") and not game.clear_result.visible, "minimum and clear result are hidden during play")
	for extra_moves in [0, 6, 5]:
		for step in extra_moves:
			if not await move(1, 2 if step % 2 == 0 else 0):
				finish()
				return
		if not await move(0, 1):
			finish()
			return
		var expected_stars: String = {0: "★★★", 5: "★★☆", 6: "★☆☆"}[extra_moves]
		var displayed_stars := ""
		for star: Label in game.get_node("%Stars").get_children():
			displayed_stars += star.text
		check(game.clear_result.visible and displayed_stars == expected_stars,
				"displayed stars for %d extra moves" % extra_moves)
		check(game.get_node("%ClearCounts").text == "내 이동 %d회   최소 1회" % (extra_moves + 1),
				"clear result shows actual and minimum moves separately")
		check(game.clear_tween.is_running(), "clear animation starts on every win")
		check(game.moves == extra_moves + 1 and game.round_number == 1 and view.locked,
				"clear waits for the player's choice")
		check(game.retry.is_visible_in_tree() and game.next_round.is_visible_in_tree(),
				"both clear result buttons are visible")
		if extra_moves != 5:
			click_at(game.retry.get_global_rect().get_center())
			check(not game.clear_result.visible and not view.locked and game.round_number == 1,
					"retry reopens the same round")
			check(game.moves == 0 and game.move_history.is_empty() and view.positions == game.start_positions,
					"retry restores starting positions and counters")
	var expected: PackedInt32Array = view.positions.duplicate()
	click_at(game.next_round.get_global_rect().get_center())
	if not await idle():
		finish()
		return
	check(game.round_number == 2 and game.board_number == 1, "round advances above minimum")
	check(view.positions == expected, "nonoptimal helper endpoint carried to next round")

	for round_id in range(2, 6):
		var board = view.board
		check(board.targets.has(view.goal_cell) and game.used_targets.count(view.goal_cell) == 1,
				"round uses a fresh fixed target")
		var result := Solver.new().solve(board, view.positions, view.goal_cell, view.goal_piece)
		check(result.status == "solved" and result.get("minimum") == game.minimum, "round minimum")
		if result.status != "solved":
			finish()
			return
		for action: int in result.solution:
			var piece := action >> 2
			var dir := action % 4
			expected = view.positions.duplicate()
			expected[piece] = board.stop(expected, piece, dir)
			if not await move(piece, dir):
				finish()
				return
		check(game.clear_result.visible and game.round_number == round_id, "clear holds the current round")
		click_at(game.next_round.get_global_rect().get_center())
		if not await idle():
			finish()
			return
		if round_id < 5:
			check(game.round_number == round_id + 1 and view.board == board, "same board until fifth clear")
			check(view.positions == expected and game.moves == 0, "actual final positions start next round")
		else:
			check(view.board.mirrors.is_empty(), "next board retains basic rules")
			check(game.board_number == 2 and game.round_number == 1 and view.board != board, "fifth clear starts a new board")
			check(game.moves == 0 and game.minimum > 0 and game.minimum <= 30, "new board counters")

	for piece in view.positions.size():
		for dir in 4:
			var dest: int = view.board.stop(view.positions, piece, dir)
			if dest >= 0 and dest != view.goal_cell:
				await move(piece, dir)
				check(game.moves == 1 and view.positions[piece] == dest, "first move on the new board")
				finish()
				return
	check(false, "no playable first move on the new board")
	finish()


func finish() -> void:
	print("rounds: %d checks, %d failed" % [checks, failures])
	game.queue_free()
	quit(1 if failures else 0)
