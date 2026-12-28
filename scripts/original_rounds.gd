extends RefCounted

const Board = preload("res://scripts/board.gd")
const Rank = preload("res://scripts/difficulty.gd")
const Atlas = preload("res://scripts/shape_atlas.gd")
const Corners = preload("res://scripts/corner_puzzles.gd")
const WallTrials = preload("res://scripts/wall_trials.gd")
const Solver = preload("res://scripts/solver.gd")

# Spaces cut away ice. Digits identify penguins, G marks the exit.
const ROUNDS := [
	{"rows": ["0..G", "...."], "piece": 0},
	{"rows": [".0..", "...G"], "piece": 0},
	{"rows": ["G.", ".0..", "  .."], "piece": 0},
	{"rows": [" G.", "....", " .0"], "piece": 0},
	{"rows": ["  ..", "  ..G", "0....", "  ...", "  .."], "piece": 0},
	{"rows": ["  G", " ...", "..0..", " ...", "  ."], "piece": 0},
	{"rows": [" ..G", ".....", "..0.1", ".....", " ..."], "piece": 0},
	{"rows": ["  ..", "  ..", "0....1", "G.....", "  .."], "piece": 1},
	{"rows": ["  ..", " .G..", "..0...", "...1..", " ....", "  .."], "piece": 0},
	{"rows": ["   .", "   ..", "...G..", ".0..1..", "......", "   ..", "   ."], "piece": 1},
	{"rows": ["...  ..", "G..  ..", "..0..1.", ".......", "  ..."], "piece": 0},
	{"rows": ["   ..", " .....", "...0...", "..1..2.", " ..G..", "   .."], "piece": 1},
]


# Shape, longest side and zero-based variant. The final round uses a classic layout.
const PICKS := [
	Vector3i(4, 6, 1), Vector3i(24, 6, 0), Vector3i(2, 8, 5),
	Vector3i(24, 9, 2), Vector3i(20, 16, 2), Vector3i(0, 15, 2),
	Vector3i(Rank.CLASSIC, 16, 0),
]
const SIZE_COMPARISON := -1
const COMPARISON_SIZES := [12, 14, 16]
const FIRST_TIER_COURSE := 100
const SPANS := [6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]


static func course_length(course: int, span: int) -> int:
	if course == SIZE_COMPARISON:
		return COMPARISON_SIZES.size()
	if course >= FIRST_TIER_COURSE:
		Rank.load_index()
		return Rank.pools[course - FIRST_TIER_COURSE].size()
	if course == 0:
		return 1 + PICKS.size()
	if course == 1:
		return ROUNDS.size()
	if course < 2 + Atlas.SHAPES.size():
		Rank.load_index()
		return Rank.shape_maps.get(Vector2i(course - 2, span), []).size()
	return WallTrials.PICKS.size()


static func course_round(course: int, span: int, index: int) -> Dictionary:
	if course == SIZE_COMPARISON:
		var start := COMPARISON_SIZES.find(span)
		return _comparison_round(COMPARISON_SIZES[(start + index) % COMPARISON_SIZES.size()], index)
	Rank.load_index()
	var first_wall_course := 2 + Atlas.SHAPES.size()
	if course >= first_wall_course and course < FIRST_TIER_COURSE:
		return WallTrials.build(index, course == first_wall_course)
	var key: int
	if (course == 1 and index < 4) or (course == 0 and index == 0):
		key = Rank.pools[0][index]
	elif course >= FIRST_TIER_COURSE:
		key = Rank.pools[course - FIRST_TIER_COURSE][index]
	elif course >= 2:
		key = Rank.shape_maps[Vector2i(course - 2, span)][index]
	elif course == 1 and index == 4:
		key = Rank.pools[1][0]
	else:
		var pick: Vector3i = PICKS[index - (1 if course == 0 else 5)]
		if pick.x == Rank.CLASSIC:
			key = Rank.pools[4][pick.z]
		else:
			for candidate in Rank.shape_maps[Vector2i(pick.x, pick.y)]:
				if Rank.parts(candidate).z == pick.z:
					key = candidate
					break
	var round_data := ranked_round(key)
	round_data.new = index == 0
	return round_data


static func ranked_round(key: int) -> Dictionary:
	var p := Rank.parts(key)
	var result: Dictionary
	match p.x:
		Rank.HANDMADE: result = build(p.z)
		Rank.CLASSIC: result = Rank.classic_round(p.z)
		_: result = Corners.build(p.x, p.y, p.z)
	result.tier = Rank.grades[key]
	if Rank.openings.has(key):
		var entry := Rank.openings[key]
		var goal := int(entry[1])
		result.positions[0] = int(entry[0])
		result.board.targets.clear()
		result.board.targets[goal] = 0
		result.puzzle.goal_cell = goal
		result.puzzle.solution = PackedInt32Array(entry[2])
		result.puzzle.minimum = entry[2].size()
	return result


static func build(index: int) -> Dictionary:
	return build_shape(ROUNDS[index], index == 0)


static func build_shape(entry: Dictionary, first := true) -> Dictionary:
	var board := Board.new(entry.rows)
	# Each interior edge encodes a cell and a direction in the low two bits.
	for edge: int in entry.get("walls", []):
		board.add_wall(edge >> 2, edge & 3)
	var pairs := {"A": [], "B": []}
	var positions := PackedInt32Array()
	var goal := -1
	for cell: int in board.fixed_cells:
		var row: String = entry.rows[cell >> 4]
		var mark := row[cell % Board.SIZE]
		if pairs.has(mark):
			pairs[mark].append(cell)
		if mark == "G":
			goal = cell
		elif mark.is_valid_int():
			var piece := int(mark)
			if piece >= positions.size():
				positions.resize(piece + 1)
			positions[piece] = cell
	for pair in pairs.values():
		board.holes.append_array(PackedInt32Array(pair))
	if entry.get("guard", false):
		board.seal = board.holes[0]
	board.targets[goal] = entry.piece
	var puzzle := Solver.new().solve(board, positions, goal, entry.piece)
	puzzle.goal_cell = goal
	puzzle.goal_piece = entry.piece
	return {"board": board, "positions": positions, "puzzle": puzzle, "new": first}


# Keep the same three slides at each size. Cell IDs always use a 16-column stride.
static func _comparison_round(side: int, index: int) -> Dictionary:
	var mid := side >> 1
	var board := Board.new([], Rect2i(mid - 1, mid - 1, 2, 2))
	board.extent = Vector2i(side, side)
	for i in side:
		board.add_wall(i * Board.SIZE + side - 1, 1)
		board.add_wall((side - 1) * Board.SIZE + i, 2)
	# One divider per half-edge, as on a classic board.
	for x: int in [3, side - 2]:
		board.add_wall(x, 3)
		board.add_wall((side - 1) * Board.SIZE + x, 3)
	for y: int in [3, side - 5]:
		board.add_wall(y * Board.SIZE, 0)
	for y: int in [3, side - 3]:
		board.add_wall(y * Board.SIZE + side - 1, 0)
	# Each corner stores x, y and the first of two clockwise wall directions.
	for corner: Vector3i in [
		Vector3i(2, 4, 3), Vector3i(side - 4, 4, 1), Vector3i(side - 4, 1, 0),
		Vector3i(1, 1, 2), Vector3i(mid - 1, 2, 0), Vector3i(side - 2, 3, 2),
		Vector3i(4, mid + 1, 1), Vector3i(1, side - 4, 2), Vector3i(mid, side - 2, 3),
		Vector3i(side - 3, side - 3, 0), Vector3i(side - 2, mid, 1),
	]:
		var cell := corner.y * Board.SIZE + corner.x
		board.add_wall(cell, corner.z)
		board.add_wall(cell, (corner.z + 1) % 4)
	var positions := PackedInt32Array([
		(side - 3) * Board.SIZE + 2, 2 * Board.SIZE + 3, mid * Board.SIZE + side - 3,
		(side - 2) * Board.SIZE + mid + 2, Board.SIZE + side - 2,
	])
	var goal := Board.SIZE + side - 4
	board.targets[goal] = 0
	var puzzle := Solver.new().solve(board, positions, goal, 0)
	puzzle.goal_cell = goal
	puzzle.goal_piece = 0
	return {"board": board, "positions": positions, "puzzle": puzzle, "new": index == 0}
