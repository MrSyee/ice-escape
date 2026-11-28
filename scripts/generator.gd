extends RefCounted

const Board = preload("res://scripts/board.gd")
const Solver = preload("res://scripts/solver.gd")


func make_board(rng: RandomNumberGenerator) -> Dictionary:
	var board := _random_layout(rng)
	while not guarantees_mobility(board):
		board = _random_layout(rng)
	var pieces := PackedInt32Array()
	while pieces.size() < 5:
		var cell := rng.randi_range(0, 255)
		if board.walls[cell] != 15 and not pieces.has(cell) \
				and not board.mirrors.has(cell) and not board.targets.has(cell):
			pieces.append(cell)
	return {"board": board, "positions": pieces}


func _random_layout(rng: RandomNumberGenerator) -> Board:
	var board := Board.new()
	var common_quadrant := rng.randi_range(0, 3)
	for quadrant in 4:
		# The corners belong to the board for its full five-round lifespan.
		var target_count := 5 if quadrant == common_quadrant else 4
		for i in 5:
			var cell := _interior_cell(quadrant, rng)
			while not _wall_site_available(board, cell):
				cell = _interior_cell(quadrant, rng)
			var dir := rng.randi_range(0, 3)
			board.add_wall(cell, dir)
			if i < target_count:
				board.add_wall(cell, (dir + 1) % 4)
				board.targets[cell] = i if i < 4 else -1
		for i in 2:
			var cell := _interior_cell(quadrant, rng)
			while board.walls[cell] != 0 or board.mirrors.has(cell):
				cell = _interior_cell(quadrant, rng)
			board.mirrors[cell] = ((quadrant + i) % 4) * 2 + rng.randi_range(0, 1)
	return board


func _interior_cell(quadrant: int, rng: RandomNumberGenerator) -> int:
	var x := rng.randi_range(1, 6) + (quadrant % 2) * 8
	var y := rng.randi_range(1, 6) + (quadrant >> 1) * 8
	return y * 16 + x


func _wall_site_available(board: Board, cell: int) -> bool:
	if board.walls[cell] != 0:
		return false
	# Adding a wall next to an existing target could close a third side.
	for step: int in Board.STEPS:
		if board.targets.has(cell + step):
			return false
	return true


# On a mirror-free ray an empty first cell guarantees a legal stop, regardless
# of all other pieces. If all pieces were immobile, every such neighbor of an
# occupied cell would also be occupied. Six reachable cells require six pieces.
func guarantees_mobility(board: Board) -> bool:
	var neighbors: Array[PackedInt32Array] = []
	neighbors.resize(256)
	for origin in 256:
		if board.mirrors.has(origin) or board.walls[origin] == 15:
			continue
		for dir in 4:
			var cell := origin
			while not (board.walls[cell] & (1 << dir)):
				cell += int(Board.STEPS[dir])
				if board.mirrors.has(cell):
					break
			if cell != origin and not board.mirrors.has(cell):
				neighbors[origin].append(origin + int(Board.STEPS[dir]))
	for origin in 256:
		if board.mirrors.has(origin) or board.walls[origin] == 15:
			continue
		var reachable := PackedInt32Array([origin])
		var cursor := 0
		while cursor < reachable.size() and reachable.size() <= 5:
			for neighbor in neighbors[reachable[cursor]]:
				if not reachable.has(neighbor):
					reachable.append(neighbor)
			cursor += 1
		if reachable.size() <= 5:
			return false
	return true


# Draw without replacement from the board's fixed targets. Only publish a
# puzzle when the solver has proved its minimum for these exact positions.
func make_puzzle(board: Board, positions: PackedInt32Array, rng: RandomNumberGenerator,
		node_budget := 2400, excluded := PackedInt32Array()) -> Dictionary:
	var candidates: Array[int] = []
	for cell: int in board.targets:
		if not positions.has(cell) and not excluded.has(cell):
			candidates.append(cell)
	var solver := Solver.new()
	while not candidates.is_empty():
		var index := rng.randi_range(0, candidates.size() - 1)
		var goal: int = candidates.pop_at(index)
		var piece := board.targets[goal]
		var result := solver.solve(board, positions, goal, piece, node_budget)
		if result.status == "solved" and result.minimum > 0:
			result.goal_cell = goal
			result.goal_piece = piece
			return result
	return {}
