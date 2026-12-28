extends RefCounted

const Board = preload("res://scripts/board.gd")
const Solver = preload("res://scripts/solver.gd")


enum Rules { MIXED, BASIC, MIRRORS, HARD }
enum Gimmick { NONE, MIRROR, TUNNEL, SEAL }
# Bump when hard board generation changes and regenerate classic-starter.json.
const HARD_MAP_VERSION := 2
const CENTERS := [Vector2i(2, 2), Vector2i(4, 4), Vector2i(3, 3), Vector2i(2, 4)]
# An unspecified size preserves legacy seeded layouts used by the course catalog.
var center_size := Vector2i(-1, -1)
var side := Board.SIZE
enum Band { EASY, MEDIUM, HARD }
const EASY_MAX := 3
const MEDIUM_MAX := 7
const HARD_MINIMUM := 10
const MOBILE_HARD_MINIMUM := 9
var next_hard_minimum := HARD_MINIMUM
const SCHEDULES := {
	Rules.BASIC: [Band.EASY, Band.MEDIUM, Band.EASY, Band.MEDIUM, Band.MEDIUM],
	Rules.MIRRORS: [Band.EASY, Band.MEDIUM, Band.HARD, Band.EASY, Band.MEDIUM],
	Rules.HARD: [Band.HARD, Band.EASY, Band.HARD, Band.MEDIUM, Band.HARD],
}
const HARD_SEARCH_BUDGET := 48000
const PREVIEW_BUDGETS := [3500, 36000]
const ROUND_BUDGETS := [3500, 36000, 120000]


func make_board(rng: RandomNumberGenerator, rules := Rules.MIRRORS, cancel: Semaphore = null) -> Dictionary:
	if rules == Rules.MIXED:
		rules = Rules.BASIC if rng.randi_range(0, 1) == 0 else Rules.MIRRORS
	var size := center_size
	if size == Vector2i.ZERO and side == Board.SIZE:
		size = CENTERS[rng.randi_range(0, CENTERS.size() - 1)]
	while cancel == null or not cancel.try_wait():
		if side < Board.SIZE and center_size == Vector2i.ZERO:
			size = CENTERS[rng.randi_range(0, CENTERS.size() - 1)]
		var board := _random_layout(rng, rules, size)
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


func make_opening(rng: RandomNumberGenerator, rules: Rules, excluded := PackedInt32Array(),
		max_moves := 10) -> Dictionary:
	while true:
		var layout := make_board(rng, rules)
		var puzzle := make_puzzle(layout.board, layout.positions, rng, 2400, excluded, 1, max_moves)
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
			if board.targets.has(cell) or board.mirrors.has(cell) or positions.has(cell) or board.holes.has(cell):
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


func _has_short_solo_route(board: Board, state: PackedInt32Array, goal: int, piece: int) -> bool:
	var positions := state.duplicate()
	var frontier := PackedInt32Array([positions[piece]])
	var visited := {positions[piece]: true}
	for depth in next_hard_minimum - 1:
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
		for step in board.extent.x - 1:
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


func _random_layout(rng: RandomNumberGenerator, rules: Rules, size: Vector2i) -> Board:
	var half := side >> 1
	var center := Rect2i(half - 1, half - 1, 2, 2)
	if size.x > 0:
		center = Rect2i(Vector2i(rng.randi_range(half - 2, half + 2 - size.x), rng.randi_range(half - 2, half + 2 - size.y)), size)
	var board := Board.new([], center, side)
	var mirror_quadrants: Array[int] = []
	if rules == Rules.MIRRORS:
		mirror_quadrants = [2 * rng.randi_range(0, 1), 1 + 2 * rng.randi_range(0, 1)]
	var covered_rows := {}
	var covered_columns := {}
	for x in range(center.position.x, center.end.x):
		covered_columns[x] = true
	for y in range(center.position.y, center.end.y):
		covered_rows[y] = true
	var reserved: Dictionary[Vector2i, bool] = {}
	for y in range(center.position.y, center.end.y + 1):
		for x in range(center.position.x, center.end.x + 1):
			reserved[Vector2i(x, y)] = true
	var corners: Array[Vector2i] = []
	# Put the bonus elbow on either inner seam, away from its endpoints.
	var quadrant_common := rng.randi_range(0, 3)
	var origin_common := Vector2i(quadrant_common % 2, quadrant_common >> 1) * half
	var offset := rng.randi_range(2, half - 3)
	var pos: Vector2i
	var face: int
	if rng.randi_range(0, 1) == 0:
		pos = Vector2i(half - 1 if origin_common.x == 0 else half, origin_common.y + offset)
		face = 1 if origin_common.x == 0 else 3
	else:
		pos = Vector2i(origin_common.x + offset, half - 1 if origin_common.y == 0 else half)
		face = 2 if origin_common.y == 0 else 0
	if not _available(pos.y * 16 + pos.x, reserved):
		return null
	var seam := pos.y * 16 + pos.x
	board.add_wall(seam, face)
	board.add_wall(seam, (face + (1 if rng.randi_range(0, 1) else 3)) % 4)
	board.targets[seam] = -1
	_reserve(pos, reserved)
	corners.append(pos)
	covered_rows[pos.y] = true
	covered_columns[pos.x] = true
	for quadrant in 4:
		var origin := Vector2i(quadrant % 2, quadrant >> 1) * half
		_place_edge_walls(board, origin, reserved, rng)
		var sites: Array[int] = []
		for y in range(origin.y + 1, origin.y + half - 1):
			for x in range(origin.x + 1, origin.x + half - 1):
				sites.append(y * 16 + x)
		# Shifting the island can expose a seam that needs its own stopping wall.
		var seam_x := half - 1 if origin.x == 0 else half
		var seam_y := half - 1 if origin.y == 0 else half
		for i in range(2, half - 2):
			if not covered_columns.has(seam_x):
				sites.append((origin.y + i) * 16 + seam_x)
			if not covered_rows.has(seam_y):
				sites.append(seam_y * 16 + origin.x + i)
		var directions: Array[int] = [0, 1, 2, 3]
		var first_color := 0
		if quadrant in mirror_quadrants:
			var pairs: Array[int] = []
			for cell in sites:
				if cell % 16 < origin.x + half - 2 and _available(cell, reserved) and _available(cell + 1, reserved):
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
				board.targets[cell] = (i + quadrant) % 4 if side < Board.SIZE else i
				corners.append(corner)
				directions.erase(dir)
			first_color = 2
		# Smaller quadrants have fewer corners. Keep one independent corner beside a mirror pair.
		var count := maxi(half - 4, first_color + 1)
		for i in range(first_color, count):
			var cell := _pick_corner(sites, reserved, covered_rows, covered_columns, rng)
			if cell < 0:
				return null
			covered_rows[cell >> 4] = true
			covered_columns[cell % 16] = true
			var dir: int = directions.pop_at(rng.randi_range(0, directions.size() - 1))
			board.add_wall(cell, dir)
			board.add_wall(cell, (dir + 1) % 4)
			board.targets[cell] = (i + quadrant) % 4 if side < Board.SIZE else i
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
	var last := board.extent.x - 1
	for piece in positions.size():
		for offset in board.extent.x:
			var starts := [last * 16 + offset, offset * 16, offset, offset * 16 + last]
			for dir in 4:
				positions[piece] = starts[dir]
				var dest := board.stop(positions, piece, dir)
				if dest < 0:
					continue
				if (dir == 0 and dest < 16) or (dir == 1 and dest % 16 == last) \
						or (dir == 2 and dest >= last * 16) or (dir == 3 and dest % 16 == 0):
					return true
		positions[piece] = -1
	return false


func _place_mirrors(board: Board, rng: RandomNumberGenerator, quadrants: Array[int]) -> bool:
	var sites: Array[Vector2i] = []
	var radius := 1 if side == Board.SIZE else 0
	var half := side >> 1
	for y in range(2, side - 2):
		for x in range(2, side - 2):
			var clear := true
			for row in range(y - radius, y + radius + 1):
				for column in range(x - radius, x + radius + 1):
					if board.walls[row * Board.SIZE + column] != 0:
						clear = false
			if clear:
				sites.append(Vector2i(x, y))
	var left_sites := sites.filter(func(p: Vector2i): return p.x < half and (p.y >= half) == (quadrants[0] == 2))
	var right_sites := sites.filter(func(p: Vector2i): return p.x >= half and (p.y >= half) == (quadrants[1] == 3))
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
	var x := origin.x + rng.randi_range(2, (side >> 1) - 2)
	var y := origin.y + rng.randi_range(2, (side >> 1) - 2)
	board.add_wall((0 if top else side - 1) * 16 + x, 3)
	board.add_wall(y * 16 + (0 if left else side - 1), 0)
	reserved[Vector2i(x, 1 if top else side - 1)] = true
	reserved[Vector2i(1 if left else side - 1, y)] = true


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


static func band_for(moves: int, hard_minimum := HARD_MINIMUM) -> int:
	if moves >= hard_minimum:
		return Band.HARD
	if moves > EASY_MAX and moves <= MEDIUM_MAX:
		return Band.MEDIUM
	return Band.EASY if moves >= 1 and moves <= EASY_MAX else -1


# Consume the actual minima, so a swapped round still counts toward the quota.
static func remaining_bands(rules: Rules, played: PackedInt32Array, hard_minimum := HARD_MINIMUM) -> Array:
	var left: Array = SCHEDULES[rules].duplicate()
	for moves in played:
		_consume_band(left, band_for(moves, hard_minimum))
	return left


static func _consume_band(left: Array, band: int) -> void:
	# Swapping easy and medium keeps the hard rounds separated.
	if left.front() == Band.EASY and band == Band.MEDIUM and left.has(band) and left.has(Band.HARD):
		left[left.find(band)] = Band.EASY
		left.pop_front()
	elif left.has(band):
		left.erase(band)
	else:
		left.pop_front()


func select_goal(board: Board, positions: PackedInt32Array, rng: RandomNumberGenerator,
		excluded: PackedInt32Array, bands: Array, cancel: Semaphore = null,
		preview: Dictionary = {}) -> Dictionary:
	var tried := {}
	var order := bands.duplicate()
	# If an easy exit is missing, try another short round before consecutive hard goals.
	if order.front() == Band.EASY and order.has(Band.MEDIUM):
		order.erase(Band.MEDIUM)
		order.insert(1, Band.MEDIUM)
	for band: int in order + [Band.MEDIUM, Band.EASY]:
		if tried.has(band):
			continue
		tried[band] = true
		if cancel != null and cancel.try_wait():
			return {}
		if band == Band.HARD:
			if not preview.is_empty() and preview.positions == positions \
					and not excluded.has(preview.puzzle.goal_cell):
				return preview.puzzle
			var long_goal := _long_goal(board, positions, excluded, cancel)
			if not long_goal.is_empty():
				return long_goal
			continue
		var next := bands.duplicate()
		_consume_band(next, band)
		var goal := _short_goal(board, positions, rng, excluded, band,
				-1 if next.is_empty() else next.front(), cancel)
		if not goal.is_empty():
			return goal
	if cancel != null and cancel.try_wait():
		return {}
	# Apply the same hard threshold to common exits.
	if bands.has(Band.HARD):
		return make_puzzle(board, positions, rng, 24000, excluded, next_hard_minimum, Solver.MAX_MOVES, cancel)
	return {}


func _short_goal(board: Board, positions: PackedInt32Array, rng: RandomNumberGenerator,
		excluded: PackedInt32Array, band: int, next: int, cancel: Semaphore) -> Dictionary:
	var low := 1 if band == Band.EASY else EASY_MAX + 1
	var high := EASY_MAX if band == Band.EASY else MEDIUM_MAX
	var skipped := excluded.duplicate()
	var first := {}
	# Project one shortest route per candidate. A different player finish
	# invalidates the prediction when select_goal checks the next round.
	for attempt in 4:
		var puzzle := make_puzzle(board, positions, rng, 2400, skipped, low, high, cancel)
		if puzzle.is_empty() and attempt == 0 and band == Band.MEDIUM:
			puzzle = make_puzzle(board, positions, rng, 24000, skipped, low, high, cancel)
		if puzzle.is_empty():
			break
		if next != Band.HARD and next != Band.EASY:
			return puzzle
		if first.is_empty():
			first = puzzle
		var end := positions.duplicate()
		for action in puzzle.solution:
			end[action >> 2] = board.stop(end, action >> 2, action % 4)
		var used := excluded.duplicate()
		used.append(puzzle.goal_cell)
		if next == Band.HARD:
			var future := _long_goal(board, end, used, cancel, true)
			if not future.is_empty():
				puzzle.preview = {"positions": end, "puzzle": future}
				return puzzle
		elif not make_puzzle(board, end, rng, 2400, used, 1, EASY_MAX, cancel).is_empty():
			return puzzle
		skipped.append(puzzle.goal_cell)
	return first


func _long_goal(board: Board, positions: PackedInt32Array, excluded: PackedInt32Array,
		cancel: Semaphore, preview := false) -> Dictionary:
	var candidates: Array[Vector2i] = []
	var paths := {}
	var distances := {}
	for goal: int in board.targets:
		var piece := board.targets[goal]
		if piece < 0 or positions.has(goal) or excluded.has(goal):
			continue
		if _has_short_solo_route(board, positions, goal, piece):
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
	# Give each candidate a cheap pass before investing in harder proofs.
	for budget in (PREVIEW_BUDGETS if preview else ROUND_BUDGETS):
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
			if result.minimum >= next_hard_minimum:
				return result
			distances.erase(goal)
	return {}
