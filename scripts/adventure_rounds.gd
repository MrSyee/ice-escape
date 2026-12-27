extends RefCounted

const Board := preload("res://scripts/board.gd")
const Solver := preload("res://scripts/solver.gd")
const Difficulty := preload("res://scripts/difficulty.gd")


static func make_board(stage: Array, port: bool) -> Board:
	var board := Board.new([], stage[4])
	if port:
		board.holes = PackedInt32Array(stage[3])
	for edge: int in stage[6]:
		board.add_wall(edge >> 2, edge & 3)
	for target in stage[2]:
		board.targets[target[0]] = target[1]
	return board


static func _corner(board: Board, cell: int) -> bool:
	var point := Vector2i(cell % Board.SIZE, cell / Board.SIZE)
	return (Rect2i(Vector2i.ZERO, board.extent).grow(-1).has_point(point)
		and not board.island.grow(1).has_point(point)
		and board.walls[cell] in [3, 6, 9, 12] and not board.holes.has(cell))


static func puzzle(stage: Array, part: int, board: Board, positions: PackedInt32Array) -> Dictionary:
	var target: Array = stage[2][part]
	var piece: int = target[1]
	var solver := Solver.new()
	var team := target.size() > 2 and positions.size() > 1
	# Prefer the scripted corner, then unused corners after a detour.
	var choices := []
	var reserved := []
	for cell in board.walls.size():
		if _corner(board, cell):
			if cell == target[0]:
				choices.push_front(cell)
			elif board.targets.has(cell):
				reserved.append(cell)
			else:
				choices.append(cell)
	var result := {}
	for goal: int in choices + reserved:
		if positions.has(goal):
			continue
		if team and Difficulty.can_solve_alone(board, positions, goal, piece):
			continue
		result = solver.solve(board, positions, goal, piece, 18000 if goal == target[0] else 2400)
		if result.status == "solved":
			result.goal_cell = goal
			break

	# No playable corner from this checkpoint. Replay the verified route to this round.
	if not result.has("goal_cell"):
		var start := PackedInt32Array(stage[5])
		for j in part:
			var previous: Array = stage[2][j]
			var route := solver.solve(board, start, previous[0], previous[1], 18000)
			for action in route.solution:
				start[action >> 2] = board.stop(start, action >> 2, action & 3)
		start.resize(positions.size())
		positions = start
		result = solver.solve(board, positions, target[0], piece, 18000)
		assert(result.status == "solved" and _corner(board, target[0]))
		result.goal_cell = target[0]
	result.goal_piece = piece
	return {"board": board, "positions": positions.duplicate(), "puzzle": result, "new": part == 0}
