extends RefCounted

const Atlas = preload("res://scripts/shape_atlas.gd")
const Board = preload("res://scripts/board.gd")
static var shapes: Array = []


static func load_patterns() -> void:
	if shapes.is_empty():
		shapes = JSON.parse_string(FileAccess.get_file_as_string("res://assets/corner-puzzles.json"))


static func build(shape: int, span: int, variant: int) -> Dictionary:
	load_patterns()
	var entry: Array = shapes[shape][span - 6][variant]
	var rows := Atlas._scaled_rows(Atlas.SHAPES[shape].rows, span)
	for cell: int in PackedInt32Array(entry[0]):
		var y := cell >> 4
		var x := cell % 16
		rows[y] = rows[y].left(x) + "." + rows[y].substr(x + 1)
	var board := Board.new(rows)
	var walls := PackedInt32Array(entry[1])
	for edge in walls:
		board.add_wall(edge >> 2, edge % 4)
	var goal := walls[0] >> 2
	var solution := PackedInt32Array(entry[3])
	board.targets[goal] = 0
	return {"board": board, "positions": PackedInt32Array(entry[2]), "new": variant == 0,
		"puzzle": {"status": "solved", "minimum": solution.size(), "solution": solution,
			"goal_cell": goal, "goal_piece": 0}}
