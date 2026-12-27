extends RefCounted

const Board := preload("res://scripts/board.gd")
const Solver := preload("res://scripts/solver.gd")


static func make_board(stage: Array, port: bool) -> Board:
	var board := Board.new([], stage[4])
	if port:
		board.holes = PackedInt32Array(stage[3])
	for edge: int in stage[6]:
		board.add_wall(edge >> 2, edge & 3)
	for target in stage[2]:
		board.targets[target[0]] = target[1]
	return board


static func puzzle(stage: Array, part: int, board: Board, positions: PackedInt32Array) -> Dictionary:
	var target: Array = stage[2][part]
	var goal: int = target[0]
	var piece: int = target[1]
	var solver := Solver.new()
	var result := {}
	if not positions.has(goal):
		result = solver.solve(board, positions, goal, piece, 18000)
	# A detour can leave the planned exit occupied or too costly to solve.
	if result.get("status") != "solved":
		for cell in board.walls.size():
			if board.walls[cell] not in [3, 6, 9, 12] or positions.has(cell) or board.targets.has(cell):
				continue
			result = solver.solve(board, positions, cell, piece, 2400)
			if result.status == "solved":
				goal = cell
				break
	# Even if every corner search hits its budget, a legal slide gives a solvable exit.
	if result.get("status") != "solved":
		for action in positions.size() * 4:
			if target.size() > 2 and action >> 2 != piece:
				continue
			var cell := board.stop(positions, action >> 2, action % 4)
			if cell >= 0:
				piece = action >> 2
				goal = cell
				result = solver.solve(board, positions, goal, piece)
				break
	result.goal_cell = goal
	result.goal_piece = piece
	return {"board": board, "positions": positions.duplicate(), "puzzle": result, "new": part == 0}
