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


# An empty stop with no wall or neighbour needs a teammate to move into place.
static func open_stop(board: Board, positions: PackedInt32Array, cell: int) -> bool:
	if board.walls[cell] != 0 or positions.has(cell):
		return false
	for step in Board.STEPS:
		if positions.has(cell + step):
			return false
	return true


# After a detour, find the nearest cooperative stop by breadth-first search.
static func _team_goal(board: Board, start: PackedInt32Array, piece: int) -> Dictionary:
	var queue := [start]
	var paths := [PackedInt32Array()]
	var seen := {start: true}
	var cursor := 0
	while cursor < queue.size():
		var positions: PackedInt32Array = queue[cursor]
		for action in positions.size() * 4:
			var actor := action >> 2
			var cell := board.stop(positions, actor, action & 3)
			if cell < 0:
				continue
			var next := positions.duplicate()
			next[actor] = cell
			if seen.has(next):
				continue
			var path: PackedInt32Array = paths[cursor].duplicate()
			path.append(action)
			if actor == piece and open_stop(board, start, cell):
				return {"status": "solved", "solution": path, "minimum": path.size(), "goal_cell": cell}
			seen[next] = true
			queue.append(next)
			paths.append(path)
		cursor += 1
	return {}


static func puzzle(stage: Array, part: int, board: Board, positions: PackedInt32Array) -> Dictionary:
	var target: Array = stage[2][part]
	var goal: int = target[0]
	var piece: int = target[1]
	var solver := Solver.new()
	var result := {}
	var team := target.size() > 2 and positions.size() > 1
	if not positions.has(goal) and (not team or open_stop(board, positions, goal)):
		result = solver.solve(board, positions, goal, piece, 18000)
	if team and result.get("status") != "solved":
		result = _team_goal(board, positions, piece)
		assert(not result.is_empty())
		goal = result.goal_cell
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
