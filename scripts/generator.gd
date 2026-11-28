extends RefCounted

const Board = preload("res://scripts/board.gd")
const Solver = preload("res://scripts/solver.gd")


func make_board(rng: RandomNumberGenerator) -> Dictionary:
	while true:
		var board := _random_layout(rng)
		if board == null or not guarantees_mobility(board):
			continue
		var pieces := PackedInt32Array()
		while pieces.size() < 5:
			var cell := rng.randi_range(0, 255)
			if board.walls[cell] != 15 and not pieces.has(cell) \
					and not board.mirrors.has(cell) and not board.targets.has(cell):
				pieces.append(cell)
		if all_pieces_reach_edges(board, pieces):
			return {"board": board, "positions": pieces}
	return {}


func all_pieces_reach_edges(board: Board, pieces: PackedInt32Array) -> bool:
	# Walk clockwise from the top left. Rotate the labels at every divider,
	# including the one between the last region and the first.
	var regions := PackedByteArray()
	regions.resize(Board.SIZE * Board.SIZE)
	var cell := 0
	var cuts := 0
	for dir: int in [1, 2, 3, 0]:
		for step in Board.SIZE - 1:
			regions[cell] = 1 << (cuts % 8)
			if board.walls[cell] & (1 << dir):
				cuts += 1
			cell += int(Board.STEPS[dir])
	if cuts != 8:
		return false
	for piece in pieces.size():
		if not _reaches_all_regions(board, pieces, piece, regions):
			return false
	return true


func _reaches_all_regions(board: Board, start: PackedInt32Array, piece: int,
		regions: PackedByteArray) -> bool:
	var positions := start.duplicate()
	var queue := PackedInt32Array([start[piece]])
	var visited := PackedByteArray()
	visited.resize(regions.size())
	visited[start[piece]] = 1
	var reached := 0
	var cursor := 0
	while cursor < queue.size():
		positions[piece] = queue[cursor]
		cursor += 1
		for dir in 4:
			var dest := board.stop(positions, piece, dir)
			if dest < 0:
				continue
			reached |= regions[dest]
			if reached == 255:
				return true
			if not visited[dest]:
				visited[dest] = 1
				queue.append(dest)
	return false


func _random_layout(rng: RandomNumberGenerator) -> Board:
	var board := Board.new()
	var quadrants: Array[int] = [0, 1, 2, 3]
	var common_quadrant: int = quadrants.pop_at(rng.randi_range(0, 3))
	var extra_quadrants: Array[int] = [common_quadrant]
	for i in rng.randi_range(0, 2):
		extra_quadrants.append(quadrants.pop_at(rng.randi_range(0, quadrants.size() - 1)))
	var corners: Array[Vector2i] = []
	var covered_rows := {7: true, 8: true}
	var covered_columns := {7: true, 8: true}
	# Reserve lattice vertices, including the edge and corners of the central block.
	var reserved: Dictionary[Vector2i, bool] = {}
	for y in range(7, 10):
		for x in range(7, 10):
			reserved[Vector2i(x, y)] = true
	for quadrant in 4:
		var origin := Vector2i(quadrant % 2, quadrant >> 1) * 8
		_place_edge_walls(board, origin, reserved, rng)
		var sites: Array[int] = []
		for y in range(origin.y + 1, origin.y + 7):
			for x in range(origin.x + 1, origin.x + 7):
				sites.append(y * 16 + x)
		var directions: Array[int] = [0, 1, 2, 3]
		var corner_count := 5 if quadrant in extra_quadrants else 4
		for i in corner_count:
			var cell := _pick_corner(sites, reserved, covered_rows, covered_columns, rng)
			if cell < 0:
				return null
			covered_rows[cell >> 4] = true
			covered_columns[cell % 16] = true
			var dir := rng.randi_range(0, 3)
			if not directions.is_empty():
				dir = directions.pop_at(rng.randi_range(0, directions.size() - 1))
			board.add_wall(cell, dir)
			board.add_wall(cell, (dir + 1) % 4)
			corners.append(Vector2i(cell % 16, cell >> 4))
			if i < 4 or quadrant == common_quadrant:
				board.targets[cell] = i if i < 4 else -1
	# The reserved vertices already enforce the minimum separation. Reject
	# isolated elbows as well, including elbows without a target.
	for corner in corners:
		var near_neighbor := false
		for other in corners:
			var gap := (other - corner).abs()
			if other != corner and maxi(gap.x, gap.y) <= 4:
				near_neighbor = true
				break
		if not near_neighbor:
			return null
	if not _place_mirrors(board, rng) or has_edge_crossing(board):
		return null
	return board


# Other penguins can only shorten a slide. Test the longest possible slide
# for each color, including bends, with all four helpers off the board.
func has_edge_crossing(board: Board) -> bool:
	var positions := PackedInt32Array([-1, -1, -1, -1, -1])
	for piece in positions.size():
		for offset in Board.SIZE:
			var starts := [240 + offset, offset * 16, offset, offset * 16 + 15]
			for dir in 4:
				positions[piece] = starts[dir]
				var dest := board.stop(positions, piece, dir)
				if dest < 0:
					continue
				if (dir == 0 and dest < 16) or (dir == 1 and dest % 16 == 15) \
						or (dir == 2 and dest >= 240) or (dir == 3 and dest % 16 == 0):
					return true
		positions[piece] = -1
	return false


func _place_mirrors(board: Board, rng: RandomNumberGenerator) -> bool:
	var sites: Array[Vector2i] = []
	for y in range(2, Board.SIZE - 2):
		for x in range(2, Board.SIZE - 2):
			var clear := true
			for row in range(y - 1, y + 2):
				for column in range(x - 1, x + 2):
					if board.walls[row * Board.SIZE + column] != 0:
						clear = false
			if clear:
				sites.append(Vector2i(x, y))
	if sites.size() < 2:
		return false
	var first: Vector2i = sites.pop_at(rng.randi_range(0, sites.size() - 1))
	var colors: Array[int] = [0, 1, 2, 3]
	while not sites.is_empty():
		var second: Vector2i = sites.pop_at(rng.randi_range(0, sites.size() - 1))
		var gap := (second - first).abs()
		if maxi(gap.x, gap.y) < 3:
			continue
		for pos: Vector2i in [first, second]:
			var color: int = colors.pop_at(rng.randi_range(0, colors.size() - 1))
			board.mirrors[pos.y * Board.SIZE + pos.x] = color * 2 + rng.randi_range(0, 1)
		return true
	return false


func _place_edge_walls(board: Board, origin: Vector2i, reserved: Dictionary[Vector2i, bool],
		rng: RandomNumberGenerator) -> void:
	# Each outer half-edge gets one single-segment divider pointing into the board.
	var top := origin.y == 0
	var left := origin.x == 0
	var x := origin.x + rng.randi_range(2, 6)
	var y := origin.y + rng.randi_range(2, 6)
	board.add_wall((0 if top else 15) * 16 + x, 3)
	board.add_wall(y * 16 + (0 if left else 15), 0)
	reserved[Vector2i(x, 1 if top else 15)] = true
	reserved[Vector2i(1 if left else 15, y)] = true


func _pick_corner(sites: Array[int], reserved: Dictionary[Vector2i, bool],
		covered_rows: Dictionary, covered_columns: Dictionary, rng: RandomNumberGenerator) -> int:
	var best_score := -1
	var best_cells: Array[int] = []
	for cell in sites:
		var pos := Vector2i(cell % 16, cell >> 4)
		if reserved.has(pos) or reserved.has(pos + Vector2i.RIGHT) \
				or reserved.has(pos + Vector2i.DOWN) or reserved.has(pos + Vector2i.ONE):
			continue
		var score := int(not covered_rows.has(pos.y)) + int(not covered_columns.has(pos.x))
		if score > best_score:
			best_score = score
			best_cells.clear()
		if score == best_score:
			best_cells.append(cell)
	if best_cells.is_empty():
		return -1
	var chosen := best_cells[rng.randi_range(0, best_cells.size() - 1)]
	var corner := Vector2i(chosen % 16, chosen >> 4)
	for vertex: Vector2i in [corner, corner + Vector2i.RIGHT, corner + Vector2i.DOWN, corner + Vector2i.ONE]:
		reserved[vertex] = true
	return chosen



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
