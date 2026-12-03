extends "res://tests/shape_play.gd"

const DENSITIES := [0, 1, 2, 3, 4, 6, 8, 12, 16, 24]
const SIZES := [6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]


const Layout = preload("res://scripts/density_layout.gd")


func original_route_wins(r: Dictionary) -> bool:
	var pos: PackedInt32Array = r.positions.duplicate()
	for action: int in r.puzzle.solution:
		var dest: int = r.board.stop(pos, action >> 2, action % 4)
		if dest < 0:
			return false
		pos[action >> 2] = dest
	return r.board.wins(pos, r.puzzle.goal_cell, 0)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		if args.size() < 5 or args[0] != "play":
			push_error("Expected: play SHAPE SPAN VARIANT WALLS [MOVES...]")
			quit(1)
			return
		var shape := int(args[1]) - 1
		var span := int(args[2])
		var variant := int(args[3]) - 1
		if shape < 0 or shape >= Atlas.SHAPES.size() or span not in SIZES or variant < 0 or variant >= 10 or not args[4].is_valid_int():
			push_error("Invalid shape, span, variant or wall count")
			quit(1)
			return
		inspect_round(Layout.layout(shape, span, variant), int(args[4]), args.slice(5))
		return
	print("shape\tspan\tvariant\tcells\tcapacity\twalls\tminimum\tgreedy\told_wins")
	for shape in Atlas.SHAPES.size():
		for span: int in SIZES:
			for variant in 10:
				var r := Layout.layout(shape, span, variant)
				var added := 0
				for count: int in DENSITIES:
					if count > r.edges.size():
						break
					while added < count:
						var edge: Vector2i = r.edges[added]
						r.board.add_wall(edge.x, edge.y)
						added += 1
					var minimum := breadth_first(r.board, r.positions, r.puzzle.goal_cell, 0).x
					var greedy := greedy_play(r.board, r.positions, r.puzzle.goal_cell, 0)
					if (count == 0 and minimum != r.puzzle.minimum) or (minimum < 0 and greedy > 0):
						push_error("Inconsistent reachability")
						quit(1)
						return
					print("%s\t%d\t%d\t%d\t%d\t%d\t%d\t%d\t%d" % [Atlas.SHAPES[shape].name, span,
							variant + 1, r.board.fixed_cells.size(), r.edges.size(), count, minimum,
							greedy, int(original_route_wins(r))])
	quit()


func inspect_round(r: Dictionary, count: int, actions: PackedStringArray) -> void:
	if count < 0 or count > r.edges.size():
		push_error("Wall count exceeds connected layout capacity")
		quit(1)
		return
	print("Walls ", r.edges.slice(0, count), " (cell = 16*y+x, 1=right, 2=down)")
	for edge: Vector2i in r.edges.slice(0, count):
		r.board.add_wall(edge.x, edge.y)
	var pos: PackedInt32Array = r.positions.duplicate()
	for action in actions:
		var dir := "URDL".find(action.right(1))
		var piece := int(action.left(1))
		if action.length() != 2 or not action.left(1).is_valid_int() or dir < 0 or piece >= pos.size() or piece < 0:
			quit(1)
			return
		var trail: PackedInt32Array = r.board.trace(pos, piece, dir)
		if trail.is_empty():
			print("Blocked ", action)
			quit(1)
			return
		pos[piece] = trail[-1]
		print(action, " -> ", trail[-1])
	for y in r.board.extent.y:
		var row := ""
		var bottom := ""
		for x in r.board.extent.x:
			var cell: int = y * 16 + x
			if not r.board.fixed_cells.has(cell):
				row += "  "
				bottom += "  "
				continue
			row += str(pos.find(cell)) if pos.has(cell) else ("G" if cell == r.puzzle.goal_cell else ".")
			row += "|" if r.board.walls[cell] & 2 else " "
			bottom += "- " if r.board.walls[cell] & 4 else "  "
		print(row)
		print(bottom)
	print("Positions ", pos, " goal ", r.puzzle.goal_cell, " win ", r.board.wins(pos,r.puzzle.goal_cell,0))
	quit()
