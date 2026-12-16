extends RefCounted

const Board = preload("res://scripts/board.gd")
const Solver = preload("res://scripts/solver.gd")


enum Rules { MIXED, BASIC, MIRRORS, HARD }
const HARD_MINIMUM := 11
const HARD_SEARCH_BUDGET := 48000


func make_board(rng: RandomNumberGenerator, rules := Rules.MIRRORS) -> Dictionary:
	if rules == Rules.MIXED:
		rules = Rules.BASIC if rng.randi_range(0, 1) == 0 else Rules.MIRRORS
	while true:
		var board := _random_layout(rng, rules)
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


func make_opening(rng: RandomNumberGenerator, rules: Rules, excluded := PackedInt32Array()) -> Dictionary:
	while true:
		var layout := make_board(rng, rules)
		var puzzle := make_puzzle(layout.board, layout.positions, rng, 2400, excluded, 1, HARD_MINIMUM - 1)
		if not puzzle.is_empty():
			layout.puzzle = puzzle
			layout.new = true
			return layout
	return {}


func make_hard_board(rng: RandomNumberGenerator, cancel: Semaphore = null) -> Dictionary:
	while cancel == null or not cancel.try_wait():
		var layout := make_board(rng, Rules.MIXED)
		var result := _hard_opening(layout.board, layout.positions, rng)
		if not result.is_empty():
			result.board.hard = true
			return result
	return {}


# Favor starts that take many turns even when a penguin can stop anywhere.
# Only the full solver decides whether the five-piece position qualifies.
func _hard_opening(board: Board, positions: PackedInt32Array, rng: RandomNumberGenerator) -> Dictionary:
	var candidates: Array[Vector3i] = []
	var paths_by_piece := {}
	for goal: int in board.targets:
		var piece := board.targets[goal]
		if piece < 0:
			continue
		var mover := 0 if board.mirrors.is_empty() else piece
		if not paths_by_piece.has(mover):
			paths_by_piece[mover] = Solver.relaxed_predecessors(board, mover)
		var distance := Solver.relaxed_distances(paths_by_piece[mover], goal)
		for cell in distance.size():
			if distance[cell] < 7 or distance[cell] == Solver.UNREACHABLE:
				continue
			if board.targets.has(cell) or board.mirrors.has(cell) or positions.has(cell):
				continue
			candidates.append(Vector3i(distance[cell] * 256 + rng.randi_range(0, 255), goal, cell))
	candidates.sort()
	var solver := Solver.new()
	for pick in mini(8, candidates.size()):
		var candidate := candidates[candidates.size() - 1 - pick]
		var goal := candidate.y
		var piece := board.targets[goal]
		var state := positions.duplicate()
		state[piece] = candidate.z
		if _has_short_solo_route(board, state, goal, piece) or not all_pieces_reach_edges(board, state):
			continue
		var puzzle := solver.solve(board, state, goal, piece, HARD_SEARCH_BUDGET)
		if puzzle.get("minimum", 0) >= HARD_MINIMUM:
			puzzle.goal_cell = goal
			puzzle.goal_piece = piece
			return {"board": board, "positions": state, "puzzle": puzzle}
	return {}


func _has_short_solo_route(board: Board, state: PackedInt32Array, goal: int, piece: int, minimum := HARD_MINIMUM) -> bool:
	var positions := state.duplicate()
	var frontier := PackedInt32Array([positions[piece]])
	var visited := {positions[piece]: true}
	for depth in minimum - 1:
		var next := PackedInt32Array()
		for cell in frontier:
			positions[piece] = cell
			for dir in 4:
				var dest := board.stop(positions, piece, dir)
				if dest == goal:
					return true
				if dest >= 0 and not visited.has(dest):
					visited[dest] = true
					next.append(dest)
		frontier = next
	return false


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


func _random_layout(rng: RandomNumberGenerator, rules: Rules) -> Board:
	var board := Board.new()
	var mirror_quadrants: Array[int] = []
	if rules == Rules.MIRRORS:
		mirror_quadrants = [2 * rng.randi_range(0, 1), 1 + 2 * rng.randi_range(0, 1)]
	var covered_rows := {7: true, 8: true}
	var covered_columns := {7: true, 8: true}
	var reserved: Dictionary[Vector2i, bool] = {}
	for y in range(7, 10):
		for x in range(7, 10):
			reserved[Vector2i(x, y)] = true
	var corners: Array[Vector2i] = []
	# Put the bonus elbow on either inner seam, away from its endpoints.
	var quadrant_common := rng.randi_range(0, 3)
	var origin_common := Vector2i(quadrant_common % 2, quadrant_common >> 1) * 8
	var offset := rng.randi_range(2, 5)
	var pos: Vector2i
	var face: int
	if rng.randi_range(0, 1) == 0:
		pos = Vector2i(7 if origin_common.x == 0 else 8, origin_common.y + offset)
		face = 1 if origin_common.x == 0 else 3
	else:
		pos = Vector2i(origin_common.x + offset, 7 if origin_common.y == 0 else 8)
		face = 2 if origin_common.y == 0 else 0
	var seam := pos.y * 16 + pos.x
	board.add_wall(seam, face)
	board.add_wall(seam, (face + (1 if rng.randi_range(0, 1) else 3)) % 4)
	board.targets[seam] = -1
	_reserve(pos, reserved)
	corners.append(pos)
	covered_rows[pos.y] = true
	covered_columns[pos.x] = true
	for quadrant in 4:
		var origin := Vector2i(quadrant % 2, quadrant >> 1) * 8
		_place_edge_walls(board, origin, reserved, rng)
		var sites: Array[int] = []
		for y in range(origin.y + 1, origin.y + 7):
			for x in range(origin.x + 1, origin.x + 7):
				sites.append(y * 16 + x)
		var directions: Array[int] = [0, 1, 2, 3]
		var first_color := 0
		if quadrant in mirror_quadrants:
			var pairs: Array[int] = []
			for cell in sites:
				if cell % 16 < origin.x + 6 and _available(cell, reserved) and _available(cell + 1, reserved):
					pairs.append(cell)
			if pairs.is_empty():
				return null
			var left: int = pairs[rng.randi_range(0, pairs.size() - 1)]
			# The left ┐ and right └ share the full vertical segment.
			for i in 2:
				var cell := left + i
				var dir := 2 * i
				var corner := Vector2i(cell % 16, cell >> 4)
				_reserve(corner, reserved)
				covered_rows[corner.y] = true
				covered_columns[corner.x] = true
				board.add_wall(cell, dir)
				board.add_wall(cell, (dir + 1) % 4)
				board.targets[cell] = i
				corners.append(corner)
				directions.erase(dir)
			first_color = 2
		for i in range(first_color, 4):
			var cell := _pick_corner(sites, reserved, covered_rows, covered_columns, rng)
			if cell < 0:
				return null
			covered_rows[cell >> 4] = true
			covered_columns[cell % 16] = true
			var dir: int = directions.pop_at(rng.randi_range(0, directions.size() - 1))
			board.add_wall(cell, dir)
			board.add_wall(cell, (dir + 1) % 4)
			board.targets[cell] = i
			corners.append(Vector2i(cell % 16, cell >> 4))
	for corner in corners:
		var near_neighbor := false
		for other in corners:
			var gap := (other - corner).abs()
			if other != corner and maxi(gap.x, gap.y) <= 4:
				near_neighbor = true
				break
		if not near_neighbor:
			return null
	if not mirror_quadrants.is_empty() and not _place_mirrors(board, rng, mirror_quadrants):
		return null
	if has_edge_crossing(board):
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


func _place_mirrors(board: Board, rng: RandomNumberGenerator, quadrants: Array[int]) -> bool:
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
	var left_sites := sites.filter(func(p: Vector2i): return (p.x >> 3) + (p.y >> 3) * 2 == quadrants[0])
	var right_sites := sites.filter(func(p: Vector2i): return (p.x >> 3) + (p.y >> 3) * 2 == quadrants[1])
	if left_sites.is_empty():
		return false
	var first: Vector2i = left_sites[rng.randi_range(0, left_sites.size() - 1)]
	var colors: Array[int] = [0, 1, 2, 3]
	while not right_sites.is_empty():
		var second: Vector2i = right_sites.pop_at(rng.randi_range(0, right_sites.size() - 1))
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
		if not _available(cell, reserved):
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
	_reserve(corner, reserved)
	return chosen


func _available(cell: int, reserved: Dictionary[Vector2i, bool]) -> bool:
	var pos := Vector2i(cell % 16, cell >> 4)
	return not (reserved.has(pos) or reserved.has(pos + Vector2i.RIGHT)
			or reserved.has(pos + Vector2i.DOWN) or reserved.has(pos + Vector2i.ONE))


func _reserve(corner: Vector2i, reserved: Dictionary[Vector2i, bool]) -> void:
	for vertex: Vector2i in [corner, corner + Vector2i.RIGHT, corner + Vector2i.DOWN, corner + Vector2i.ONE]:
		reserved[vertex] = true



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
		node_budget := 2400, excluded := PackedInt32Array(),
		min_moves := 1, max_moves := Solver.MAX_MOVES, cancel: Semaphore = null) -> Dictionary:
	var candidates: Array[int] = []
	for cell: int in board.targets:
		if not positions.has(cell) and not excluded.has(cell):
			candidates.append(cell)
	var solver := Solver.new()
	solver.batch_cancel = cancel
	while not candidates.is_empty():
		if cancel != null and cancel.try_wait():
			cancel.post()
			return {}
		var index := rng.randi_range(0, candidates.size() - 1)
		var goal: int = candidates.pop_at(index)
		var piece := board.targets[goal]
		var result := solver.solve(board, positions, goal, piece, node_budget, null, max_moves)
		if result.status == "solved" and result.minimum >= min_moves and result.minimum <= max_moves:
			result.goal_cell = goal
			result.goal_piece = piece
			return result
	return {}


# The schedule belongs to the game. Only the current board and requested
# move range matter here. Always return a proven shortest route, even on fallback.
func select_goal(board: Board, positions: PackedInt32Array, rng: RandomNumberGenerator,
		excluded: PackedInt32Array, hard: bool, cancel: Semaphore = null) -> Dictionary:
	if hard:
		var puzzle := _long_goal(board, positions, excluded, 10, cancel)
		if not puzzle.is_empty():
			return puzzle
	else:
		for budget in [2400, 24000]:
			var puzzle := make_puzzle(board, positions, rng, budget, excluded, 4, 7, cancel)
			if not puzzle.is_empty():
				return puzzle
	if cancel != null and cancel.try_wait():
		return {}
	return make_puzzle(board, positions, rng, 24000, excluded, 1, Solver.MAX_MOVES, cancel)


func _long_goal(board: Board, positions: PackedInt32Array, excluded: PackedInt32Array,
		minimum: int, cancel: Semaphore) -> Dictionary:
	var candidates: Array[Vector2i] = []
	var paths := {}
	var distances := {}
	for goal: int in board.targets:
		var piece := board.targets[goal]
		if piece < 0 or positions.has(goal) or excluded.has(goal):
			continue
		if _has_short_solo_route(board, positions, goal, piece, minimum):
			continue
		var mover := 0 if board.mirrors.is_empty() else piece
		if not paths.has(mover):
			paths[mover] = Solver.relaxed_predecessors(board, mover)
		var distance := Solver.relaxed_distances(paths[mover], goal)
		var bound := distance[positions[piece]]
		if bound == Solver.UNREACHABLE:
			continue
		distances[goal] = distance
		candidates.append(Vector2i(-bound, goal))
	candidates.sort()
	var solver := Solver.new()
	var fallback := {}
	# Give each candidate a cheap pass before investing in harder proofs.
	for budget in [3500, 36000, 120000]:
		for candidate in candidates:
			var goal := candidate.y
			if not distances.has(goal):
				continue
			if cancel != null and cancel.try_wait():
				cancel.post()
				return {}
			var result := solver.solve_colored(board, positions, goal, board.targets[goal],
					distances[goal], budget, cancel)
			if result.is_empty():
				continue
			if result.minimum >= minimum:
				return result
			distances.erase(goal)
			if result.minimum > fallback.get("minimum", 0):
				fallback = result
	return fallback
