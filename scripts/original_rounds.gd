extends RefCounted

const Board = preload("res://scripts/board.gd")
const Atlas = preload("res://scripts/shape_atlas.gd")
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


# Start on the eight-cell teaching board, then alternate reading stops and using helpers.
# Each entry stores a shape index, longest side and zero-based layout index.
const PICKS := [
	Vector3i(4, 6, 0),   # Arrow: first corner.
	Vector3i(9, 8, 1),   # Stairs: three short slides.
	Vector3i(2, 8, 4),   # Diamond: approach from the other side.
	Vector3i(5, 6, 0),   # Cross: one-move breather.
	Vector3i(12, 10, 5), # Horseshoe: move the helper first.
	Vector3i(20, 8, 7),  # Dumbbell: place the helper in the neck.
	Vector3i(24, 8, 8),  # Umbrella: vacate the handle so the helper can stop the return slide.
]
const SPANS := [6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
const SHAPE_ROUNDS := 10


static func course_length(course: int) -> int:
	match course:
		0: return 1 + PICKS.size()
		1: return ROUNDS.size()
		_: return SHAPE_ROUNDS


static func course_round(course: int, span: int, index: int) -> Dictionary:
	var first_wall_course := 2 + Atlas.SHAPES.size()
	if course >= first_wall_course:
		return WallTrials.build(index, course == first_wall_course)
	if course == 1 or (course == 0 and index == 0):
		return build(index)
	var result: Dictionary
	if course == 0:
		var pick: Vector3i = PICKS[index - 1]
		result = Atlas.build(pick.x, pick.y, pick.z)
	else:
		result = Atlas.build(course - 2, span, index)
	result.new = index == 0
	return result


static func build(index: int) -> Dictionary:
	var entry: Dictionary = ROUNDS[index]
	var board := Board.new(entry.rows)
	var positions := PackedInt32Array()
	var goal := -1
	for cell: int in board.fixed_cells:
		var row: String = entry.rows[cell >> 4]
		var mark := row[cell % Board.SIZE]
		if mark == "G":
			goal = cell
		elif mark.is_valid_int():
			var piece := int(mark)
			if piece >= positions.size():
				positions.resize(piece + 1)
			positions[piece] = cell
	board.targets[goal] = entry.piece
	var puzzle := Solver.new().solve(board, positions, goal, entry.piece)
	puzzle.goal_cell = goal
	puzzle.goal_piece = entry.piece
	return {"board": board, "positions": positions, "puzzle": puzzle, "new": index == 0}
