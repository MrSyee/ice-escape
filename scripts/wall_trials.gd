extends RefCounted

const Atlas = preload("res://scripts/shape_atlas.gd")
const Board = preload("res://scripts/board.gd")
const Solver = preload("res://scripts/solver.gd")

# Shape, zero-based layout, cell and direction of a verified interior wall.
const PICKS := [
	Vector4i(22, 7, 55, 2),
	Vector4i(18, 9, 96, 2),
	Vector4i(2, 8, 82, 2),
	Vector4i(10, 8, 48, 1),
	Vector4i(15, 6, 2, 1),
	Vector4i(15, 7, 0, 2),
	Vector4i(22, 3, 66, 1),
	Vector4i(23, 0, 101, 1),
	Vector4i(9, 6, 52, 2),
	Vector4i(24, 2, 69, 2),
]


# Cross only an edge with a three-edge detour around a 2x2 block.
# Removing this one edge therefore cannot disconnect the ice.
static func candidates(board: Board) -> Array[Vector2i]:
	var edges: Array[Vector2i] = []
	for cell: int in board.fixed_cells:
		for dir in [1, 2]:
			if board.walls[cell] & (1 << dir):
				continue
			var neighbor: int = cell + Board.STEPS[dir]
			for side in [((dir + 1) % 4), ((dir + 3) % 4)]:
				if board.walls[cell] & (1 << side) or board.walls[neighbor] & (1 << side):
					continue
				edges.append(Vector2i(cell, dir))
				break
	return edges


static func place(round_data: Dictionary, edge: Vector2i) -> Dictionary:
	var board: Board = round_data.board
	board.add_wall(edge.x, edge.y)
	var goal: int = round_data.puzzle.goal_cell
	var piece: int = round_data.puzzle.goal_piece
	var result := Solver.new().solve(board, round_data.positions, goal, piece, 100000)
	result.goal_cell = goal
	result.goal_piece = piece
	round_data.puzzle = result
	return round_data


static func build(index: int, with_wall: bool) -> Dictionary:
	var pick: Vector4i = PICKS[index]
	var round_data := Atlas.build(pick.x, 8, pick.y)
	if with_wall:
		place(round_data, Vector2i(pick.z, pick.w))
	round_data.new = index == 0
	return round_data
