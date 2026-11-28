extends SceneTree

const Board = preload("res://scripts/board.gd")
const Solver = preload("res://scripts/solver.gd")
const Generator = preload("res://scripts/generator.gd")
var failures := 0
var checks := 0


func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


# A two-column snake with 31 straight sections; helpers are sealed outside.
func snake() -> Board:
	var board := Board.new()
	board.walls.fill(15)
	var at := 0
	for row in 16:
		var across := 1 if row % 2 == 0 else 3
		board.walls[at] &= ~(1 << across)
		at += 1 if across == 1 else -1
		board.walls[at] &= ~(1 << ((across + 2) % 4))
		if row < 15:
			board.walls[at] &= ~4
			at += 16
			board.walls[at] &= ~1
	return board


# The reference enumerates whole layers, with no heuristic or depth pruning.
func reference(board: Board, start: PackedInt32Array, goal: int, target: int, limit: int) -> int:
	var layer: Array[PackedInt32Array] = [start]
	var seen := {start: true}
	for depth in range(limit + 1):
		var next: Array[PackedInt32Array] = []
		for state in layer:
			if board.wins(state, goal, target):
				return depth
			if depth == limit:
				continue
			for i in state.size():
				for dir in 4:
					var endpoint := board.stop(state, i, dir)
					if endpoint < 0:
						continue
					var child := state.duplicate()
					child[i] = endpoint
					if not seen.has(child):
						seen[child] = true
						next.append(child)
		layer = next
	return -1


func replay(board: Board, start: PackedInt32Array, puzzle: Dictionary) -> PackedInt32Array:
	var state := start.duplicate()
	expect(puzzle.minimum == puzzle.solution.size(), "solution length")
	for action in puzzle.solution:
		var piece: int = action >> 2
		var dest := board.stop(state, piece, action % 4)
		expect(dest >= 0, "illegal action in solution")
		if dest < 0:
			return state
		state[piece] = dest
	expect(board.wins(state, puzzle.goal_cell, puzzle.goal_piece), "solution must reach exit")
	return state


func check_target_layout(board: Board, pieces: PackedInt32Array) -> void:
	var colors := PackedInt32Array()
	colors.resize(16)
	var common := 0
	expect(board.targets.size() == 17, "17 fixed targets")
	for cell in board.targets:
		var x := cell % 16
		var y := cell >> 4
		expect(x > 0 and x < 15 and y > 0 and y < 15 and not Board.CENTER.has(cell), "interior exit")
		expect(board.walls[cell] in [3, 6, 12, 9], "two perpendicular walls at every exit")
		expect(not pieces.has(cell) and not board.mirrors.has(cell), "exit free of starting pieces and mirrors")
		var piece := board.targets[cell]
		if piece == -1:
			common += 1
		else:
			var quadrant := (x >> 3) + (y >> 3) * 2
			colors[quadrant * 4 + piece] += 1
	expect(common == 1 and colors.count(1) == 16, "one common exit and one of each color per quadrant")


func _initialize() -> void:
	var board := snake()
	var solver := Solver.new()
	var start := PackedInt32Array([0, 8, 9, 10, 11])
	for cell in [0, 1, 17, 16, 241, 240]:
		var exact := reference(board, start, cell, 0, 31)
		var result := solver.solve(board, start, cell, 0)
		if cell == 240:
			expect(exact == 31 and result.status == "no_solution_within_limit", "31 boundary")
		else:
			expect(result.status == "solved" and result.minimum == exact, "snake BFS %d" % cell)
			if cell == 241:
				expect(result.minimum == 30, "30 must be playable")
				result.goal_cell = cell
				result.goal_piece = 0
				replay(board, start, result)
	expect(solver.solve(board, start, 7, 0).status == "no_solution_within_limit", "unreachable goal")
	expect(solver.solve(board, start, 16, 0, 0).status == "budget", "budget distinct from unsolvable")
	var gen := Generator.new()
	var pocket := Board.new()
	pocket.add_wall(2, 1)
	for cell in 3:
		pocket.add_wall(cell, 2)
	expect(not gen.guarantees_mobility(pocket), "reject isolated three-cell pocket")
	expect(gen.guarantees_mobility(Board.new()), "open board guarantees mobility")
	var rng := RandomNumberGenerator.new()
	var wall_sets: Dictionary = {}
	for seed_value in [2, 5, 8, 23, 36, 41]:
		rng.seed = seed_value
		var deal := gen.make_board(rng)
		var generated: Board = deal.board
		wall_sets[generated.walls] = true
		expect(gen.guarantees_mobility(generated), "every successor position remains playable")
		var pieces: PackedInt32Array = deal.positions
		check_target_layout(generated, pieces)
		var original_targets := generated.targets.duplicate()
		var used := PackedInt32Array()
		for round_idx in 5:
			var puzzle := gen.make_puzzle(generated, pieces, rng, 2400, used)
			expect(not puzzle.is_empty(), "drawable fixed exit at round %d" % round_idx)
			if puzzle.is_empty():
				break
			expect(generated.targets.get(puzzle.goal_cell, -2) == puzzle.goal_piece, "cell keeps its fixed target color")
			expect(not pieces.has(puzzle.goal_cell) and not used.has(puzzle.goal_cell), "only vacant, unused exits drawn")
			used.append(puzzle.goal_cell)
			if puzzle.minimum <= 3:
				expect(reference(generated, pieces, puzzle.goal_cell, puzzle.goal_piece, puzzle.minimum) == puzzle.minimum, "generated BFS")
			pieces = replay(generated, pieces, puzzle)
		expect(original_targets == generated.targets, "same targets throughout five rounds")
		expect(gen.make_puzzle(generated, pieces, rng, 0).is_empty(), "budget expiry does not promote an arbitrary square")
		expect(gen.make_puzzle(generated, pieces, rng, 2400, PackedInt32Array(generated.targets.keys())).is_empty(), "used targets stay exhausted")
	var common := Board.new()
	common.add_wall(17, 0)
	common.add_wall(17, 3)
	common.targets[17] = -1
	var near := PackedInt32Array([0, 4, 8, 12, 18])
	var common_puzzle := gen.make_puzzle(common, near, rng)
	expect(common_puzzle.minimum == 1 and common_puzzle.solution[0] >> 2 == 4, "black piece can solve the common target")
	near[4] = 17
	expect(gen.make_puzzle(common, near, rng).is_empty(), "occupied target cannot be drawn")
	expect(wall_sets.size() == 6, "distinct layouts")
	print("Puzzle tests: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
