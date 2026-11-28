extends RefCounted

const Board = preload("res://scripts/board.gd")
const Solver = preload("res://scripts/solver.gd")


func make_board(rng: RandomNumberGenerator) -> Dictionary:
	var board := Board.new()
	for quadrant in 4:
		var used: Array[int] = []
		for i in 5:
			var cell: int
			while true:
				var x := rng.randi_range(1, 6) + (quadrant % 2) * 8
				var y := rng.randi_range(1, 6) + (quadrant >> 1) * 8
				cell = y * 16 + x
				if board.walls[cell] == 0 and not used.has(cell):
					break
			used.append(cell)
			var dir := rng.randi_range(0, 3)
			board.add_wall(cell, dir)
			if i < 3:
				board.add_wall(cell, (dir + 1) % 4)
		for i in 2:
			var cell: int
			while true:
				var x := rng.randi_range(1, 6) + (quadrant % 2) * 8
				var y := rng.randi_range(1, 6) + (quadrant >> 1) * 8
				cell = y * 16 + x
				if board.walls[cell] == 0 and not board.mirrors.has(cell):
					break
			board.mirrors[cell] = ((quadrant + i) % 4) * 2 + rng.randi_range(0, 1)
	var pieces := PackedInt32Array()
	while pieces.size() < 5:
		var cell := rng.randi_range(0, 255)
		if board.walls[cell] != 15 and not pieces.has(cell) and not board.mirrors.has(cell):
			pieces.append(cell)
	return {"board": board, "positions": pieces}


# A legal walk proposes a reachable exit. Only an exact search admits it.
func make_puzzle(board: Board, positions: PackedInt32Array, rng: RandomNumberGenerator,
		node_budget := 2400) -> Dictionary:
	var solver := Solver.new()
	for attempt in 4:
		var walk := positions.duplicate()
		var piece := rng.randi_range(0, 4)
		var previous := -1
		for step in rng.randi_range(3, Solver.MAX_MOVES):
			var mover := piece
			if rng.randf() < 0.2:
				mover = rng.randi_range(0, 4)
			var directions := PackedInt32Array()
			for dir in 4:
				var dest := board.stop(walk, mover, dir)
				if dest >= 0 and (mover != piece or dest != previous):
					directions.append(dest)
			if directions.is_empty():
				continue
			if mover == piece:
				previous = walk[mover]
			walk[mover] = directions[rng.randi_range(0, directions.size() - 1)]
		var goal := walk[piece]
		if positions.has(goal):
			continue
		var target := piece if piece < 4 and rng.randf() < 0.9 else -1
		var result := solver.solve(board, positions, goal, target, node_budget)
		if result.status == "solved" and result.minimum > 1:
			result.goal_cell = goal
			result.goal_piece = target
			return result

	# With a free destination and a witnessed single move, 0 is excluded and 1 is exact.
	var begin := rng.randi_range(0, 19)
	for offset in 20:
		var action := (begin + offset) % 20
		var mover := action >> 2
		var dest := board.stop(positions, mover, action % 4)
		if dest >= 0:
			return {"goal_cell": dest, "goal_piece": mover if mover < 4 else -1,
					"minimum": 1, "solution": PackedInt32Array([action])}
	return {}
