extends "res://tests/shape_play.gd"

const Corners = preload("res://scripts/corner_puzzles.gd")


func solo_with_stationary_helper(board: Board, start: PackedInt32Array, goal: int, limit: int) -> bool:
	var positions := start.duplicate()
	var frontier := PackedInt32Array([positions[0]])
	var seen := {positions[0]: true}
	for depth in limit:
		var next := PackedInt32Array()
		for cell in frontier:
			positions[0] = cell
			for dir in 4:
				var dest := board.stop(positions, 0, dir)
				if dest == goal:
					return true
				if dest >= 0 and not seen.has(dest):
					seen[dest] = true
					next.append(dest)
		frontier = next
	return false


func _initialize() -> void:
	var started := Time.get_ticks_msec()
	var played := 0
	var pairs := 0
	for shape in Atlas.SHAPES.size():
		for span: int in SPANS:
			for variant in VARIANTS:
				label = "%d/%d/%d" % [shape, span, variant]
				var r := Corners.build(shape, span, variant)
				var board: Board = r.board
				var positions: PackedInt32Array = r.positions.duplicate()
				var goal: int = r.puzzle.goal_cell
				var edges := PackedInt32Array(Corners.shapes[shape][span - 6][variant][1])
				var rim := edges[2]
				var reverse := ((rim >> 2) + int(Board.STEPS[rim % 4])) * 4 + (rim + 2) % 4
				if positions.size() == 2:
					check(not solo_with_stationary_helper(board, positions, goal, r.puzzle.minimum), "Helper must move for a shortest route")
				var touched_rim := false
				var moved_helper := false
				for dir in 4:
					check(board.fixed_cells.has(goal + int(Board.STEPS[dir])), "Interior goal")
				check(board.walls[goal] in [3, 6, 9, 12], "Corner at goal")
				check(breadth_first(board, positions, goal, 0).x == r.puzzle.minimum, "Certified minimum")
				var route: PackedInt32Array = r.puzzle.solution
				for i in route.size():
					var action := route[i]
					var piece := action >> 2
					var dest := board.stop(positions, piece, action % 4)
					check(dest >= 0, "Legal slide")
					positions[piece] = dest
					moved_helper = moved_helper or piece != 0
					if i < route.size() - 1 and dest * 4 + action % 4 in [rim, reverse]:
						touched_rim = true
				check(touched_rim and board.wins(positions, goal, 0), "Use rim before winning")
				check(route[-1] in [edges[0] % 4, edges[1] % 4], "Stop against the goal corner")
				check(positions.size() == 1 or moved_helper, "Use the second penguin")
				played += 1
				pairs += int(moved_helper)
	print("Corner boards: %d cleared, %d cooperative, %d failures, %.2f s" %
			[played, pairs, failures, (Time.get_ticks_msec() - started) / 1000.0])
	quit(1 if failures else 0)
