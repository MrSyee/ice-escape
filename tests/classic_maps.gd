extends "res://tests/rounds.gd"

const Maps := preload("res://scripts/classic_maps.gd")


func check_tunnel() -> void:
	var board := Board.new()
	board.holes = PackedInt32Array([35, 85, 155, 204])
	board.seal = 35
	var start := PackedInt32Array([34, 84, 154, 220, 6])
	check(board.trace(start, 0, 1) == PackedInt32Array([34]), "adjacent dive counts as a move")
	check(board.trace(start, 1, 1).is_empty(), "resting seal blocks the opposite mouth")
	check(board.stop(start, 2, 1) == 207, "free pair stays open")
	check(board.tunnel_move(start, 0, 1, false) == (Board.OPEN | 34), "touch opens seal")
	var exact := Solver.new().solve(board, start, 47, 1, 5000, null, 2)
	check(exact.get("minimum") == 2, "solver distinguishes equal positions before and after dive")
	if exact.status == "solved":
		check(exact.solution == PackedInt32Array([1, 5]), "one penguin opens, another uses it")
	board.seal_open = true
	check(board.tunnel_move(start, 1, 1, true) == (Board.USED | 47), "pass closes tunnel")
	check(board.trace(start, 1, 1).slice(0, 3) == PackedInt32Array([85, 35, 36]), "tunnel route")
	start[3] = 36
	check(board.stop(start, 1, 1) == -1 and board.seal_open, "blocked landing preserves open seal")
	var solver := Solver.new()
	for opened in [false, true]:
		board.seal_open = opened
		solver.solve_colored(board, start, 47, 1,
				Solver.relaxed_distances(Solver.relaxed_predecessors(board, 0), 47), 30, null)
		for i in start.size():
			for dir in 4:
				check(solver._tunnel_stop(start, i, dir, opened) == board.tunnel_move(start, i, dir, opened),
						"cached transition agrees with replay")


func check_layouts() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 294
	for size: Vector2i in Maps.CENTERS:
		for gimmick in 4:
			var gen := Maps.new()
			var data := gen.generate(rng, Maps.Rules.BASIC, gimmick, size, null, PackedInt32Array(),
					PackedInt32Array(), PackedInt32Array(), null)
			var board: Board = data.board
			check(board.island.size == size and Rect2i(6, 6, 4, 4).encloses(board.island), "central rectangle")
			check(board.targets.size() == 17 and board.mirrors.size() == (2 if gimmick == 1 else 0), "targets and mirrors")
			check(board.holes.size() == [0, 0, 2, 4][gimmick], "selected tunnel count")
			for cell in 256:
				if board.island.has_point(Vector2i(cell % 16, cell >> 4)):
					check(board.walls[cell] == 15 and not board.targets.has(cell) and not data.positions.has(cell), "blocked center")
			for hole in board.holes:
				check(board.walls[hole] == 0 and not data.positions.has(hole), "open mouth")
			var solution := Solver.new().solve(board, data.positions, data.puzzle.goal_cell, data.puzzle.goal_piece)
			check(solution.get("minimum") == data.puzzle.minimum, "hint and picker agree on shortest length")


func run() -> void:
	check_tunnel()
	check_layouts()
	root.size = Vector2i(480, 800)
	var directory := DirAccess.create_temp("ice-test")
	game = Game.instantiate()
	game.hard_store.directory = directory.get_current_dir()
	root.add_child(game)
	await preload("res://tests/opening.gd").enter_menu(game)
	view = game.view
	game.rng.seed = 8291
	game.get_node("%ClassicMode").pressed.emit()
	game.get_node("%ClassicRules/Basic").button_pressed = true
	game.get_node("%Start").pressed.emit()
	if not await idle():
		finish()
		return
	var saved = view.board
	var positions: PackedInt32Array = view.positions.duplicate()
	game._return_to_menu()
	game.get_node("%DeveloperMode").pressed.emit()
	game.get_node("%MapTest").pressed.emit()
	check(game.get_node("%TestOptions").is_visible_in_tree(), "test options visible")
	game.get_node("%TestGimmick").select(3)
	game.get_node("%TestCenter").select(2)
	game.get_node("%TestLevel").select(2)
	game.get_node("%TestPlay").pressed.emit()
	game.get_node("%CancelMap").pressed.emit()
	while game.worker.is_started():
		await process_frame
	check(not game.testing_map and game.get_node("%TestOptions").is_visible_in_tree(), "cancel map generation")
	check(view.board == saved and view.positions == positions and not view.locked, "cancel restores classic")
	game.get_node("%TestLevel").select(0)
	game.get_node("%TestPlay").pressed.emit()
	if not await idle():
		finish()
		return
	var current: Board = view.board
	check(current.island == Rect2i(6, 6, 4, 4) and current.holes.size() == 4, "map test settings applied")
	var holes := current.holes.duplicate()
	var seal := -1
	for r in 5:
		check(current == view.board and current.holes == holes and current.seal != seal, "only seal changes")
		check(not current.seal_open and game.round_number == r + 1, "round starts closed")
		seal = current.seal
		for action: int in game.initial_solution:
			game._hint_pressed()
			if not await idle(true):
				finish()
				return
		check(game.clear_result.visible and game.moves == game.minimum, "certified route clears")
		if r < 4:
			var end: PackedInt32Array = view.positions.duplicate()
			game._advance_round()
			if not await idle():
				finish()
				return
			check(view.positions == end, "retain penguins")
	game._retry_cleared_round()
	current.holes = PackedInt32Array([35, 85, 155, 204])
	current.seal = 35
	current.walls = Board.new().walls
	view.positions = PackedInt32Array([34, 84, 154, 220, 6])
	view.goal_cell = 0
	view.goal_piece = 0
	game._select(0)
	click_cell(35)
	await idle()
	check(current.seal_open and game.moves == 1, "tap adjacent seal")
	game._select(1)
	await game._move(1)
	check(not current.seal_open and view.positions[1] == 47, "cross through open seal")
	game._undo_move()
	check(current.seal_open and view.positions[1] == 84, "undo crossing")
	game._undo_move()
	check(not current.seal_open and game.moves == 0, "undo dive")
	game._return_to_menu()
	check(view.board == saved and view.positions == positions and not game.testing_map, "restore classic")
	finish()
