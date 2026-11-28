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


func replay(board: Board, start: PackedInt32Array, puzzle: Dictionary) -> void:
	var state := start.duplicate()
	expect(puzzle.minimum == puzzle.solution.size(), "solution length")
	for action in puzzle.solution:
		var piece: int = action >> 2
		var dest := board.stop(state, piece, action % 4)
		expect(dest >= 0, "illegal action in solution")
		if dest < 0:
			return
		state[piece] = dest
	expect(board.wins(state, puzzle.goal_cell, puzzle.goal_piece), "solution must reach exit")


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
		var puzzle := gen.make_puzzle(generated, pieces, rng)
		expect(not pieces.has(puzzle.goal_cell), "no occupied exit")
		replay(generated, pieces, puzzle)
		if puzzle.minimum <= 3:
			expect(reference(generated, pieces, puzzle.goal_cell, puzzle.goal_piece, puzzle.minimum) == puzzle.minimum, "generated BFS")
		var fallback := gen.make_puzzle(generated, pieces, rng, 0)
		expect(fallback.minimum == 1, "budget fallback")
		replay(generated, pieces, fallback)
	expect(wall_sets.size() == 6, "distinct layouts")
	print("Puzzle tests: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
