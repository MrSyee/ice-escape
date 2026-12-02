extends RefCounted

const Board = preload("res://scripts/board.gd")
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
