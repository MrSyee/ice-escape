extends SceneTree

const Rank = preload("res://scripts/difficulty.gd")
const Courses = preload("res://scripts/original_rounds.gd")
const Generator = preload("res://scripts/generator.gd")
const Corners = preload("res://scripts/corner_puzzles.gd")


func _initialize() -> void:
	var openings := {}
	var tiers := [[], [], [], [], []]
	for i in Courses.ROUNDS.size():
		var r := Courses.build(i)
		if r.board.fixed_cells.size() <= 12 and r.positions.size() == 1 and r.puzzle.minimum <= 2:
			var key := Rank.id(Rank.HANDMADE, maxi(r.board.extent.x, r.board.extent.y), i)
			tiers[0].append(key)
			openings[key] = far_opening(r, 1)
	Corners.load_patterns()
	for shape in Corners.shapes.size():
		for span in range(6, 17):
			for variant in 10:
				var r := Corners.build(shape, span, variant)
				var area: int = r.board.fixed_cells.size()
				var tier := 0
				if area >= 13 and area <= 24 and r.positions.size() == 1 and r.puzzle.minimum <= 5:
					tier = 2
				elif area >= 25 and area <= 160 and r.positions.size() >= 2:
					if Rank.can_solve_alone(r.board, r.positions, r.puzzle.goal_cell, 0):
						continue
					if area <= 64:
						tier = 3
					else:
						var helper_moves := 0
						for action: int in r.puzzle.solution:
							helper_moves += int(action >= 4)
						if helper_moves >= 2 and r.puzzle.minimum >= 5:
							tier = 4
				if tier > 0:
					var walls: Array = Corners.shapes[shape][span - 6][variant][1]
					var key := Rank.id(shape, span, variant, Rank.CORNER + walls.size())
					if tier == 2:
						var opening := far_opening(r, 2, int(walls[2]))
						if Rank.distance(opening[0], opening[1]) < 3:
							continue
						openings[key] = opening
					tiers[tier - 1].append(key)
	var classics := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 5212026
	var generator := Generator.new()
	while classics.size() < 10:
		var r := generator.make_board(rng)
		var puzzle := generator.make_puzzle(r.board, r.positions, rng)
		if puzzle.is_empty() or puzzle.goal_piece < 0 or puzzle.minimum < 5:
			continue
		if Rank.can_solve_alone(r.board, r.positions, puzzle.goal_cell, puzzle.goal_piece):
			continue
		var added := 0
		var empty := Rank.Board.new()
		for cell in 256:
			for dir in [1, 2]:
				if r.board.walls[cell] & (1 << dir) and not empty.walls[cell] & (1 << dir):
					added += 1
		tiers[4].append(Rank.id(Rank.CLASSIC, 16, classics.size(), Rank.CORNER + added))
		classics.append({"walls": Array(r.board.walls), "mirrors": r.board.mirrors, "targets": r.board.targets,
			"positions": Array(r.positions), "goal": puzzle.goal_cell, "solution": Array(puzzle.solution)})
	var file := FileAccess.open("res://assets/difficulty.json", FileAccess.WRITE)
	file.store_line(JSON.stringify({"tiers": tiers, "classics": classics, "openings": openings}))
	for tier: Array in tiers:
		print(tier.size())
	quit()


# Keep the beginner corner and its rim stop. Among valid shortest solutions,
# maximize the visible separation of start and goal on the grid.
static func far_opening(r: Dictionary, tier: int, rim := -1) -> Array:
	var board: Rank.Board = r.board
	var goal: int = r.puzzle.goal_cell
	var best := -1
	var tie := -1000
	var result := []
	var reverse := -1
	if rim >= 0:
		reverse = ((rim >> 2) + int(board.STEPS[rim % 4])) * 4 + (rim + 2) % 4
	for start: int in board.fixed_cells:
		var frontier := [start]
		var paths := {start: PackedInt32Array()}
		var via_rim := {start: false}
		var cursor := 0
		while cursor < frontier.size():
			var cell: int = frontier[cursor]
			cursor += 1
			var route: PackedInt32Array = paths[cell]
			var depth := route.size()
			var valid: bool = depth in [1, 2] if tier == 1 else (cell == goal and depth >= 3 and via_rim[cell])
			var separation := Rank.distance(start, cell)
			var preference := -Rank.distance(start, r.positions[0]) - 2 * Rank.distance(cell, goal)
			if valid and (separation > best or (separation == best and preference > tie)):
				best = separation
				tie = preference
				result = [start, cell, Array(route)]
			if depth >= (2 if tier == 1 else 5):
				continue
			for dir in 4:
				var end := board.stop(PackedInt32Array([cell]), 0, dir)
				if end < 0:
					continue
				var hit: bool = via_rim[cell]
				if rim >= 0:
					hit = hit or (end != goal and end * 4 + dir in [rim, reverse])
				if paths.has(end):
					# All parents of this breadth-first layer precede their children.
					if via_rim[end] or not hit or paths[end].size() != depth + 1:
						continue
				else:
					frontier.append(end)
				var path := route.duplicate()
				path.append(dir)
				paths[end] = path
				via_rim[end] = hit
	return result
