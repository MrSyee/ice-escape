extends SceneTree

const Rank = preload("res://scripts/difficulty.gd")
const Courses = preload("res://scripts/original_rounds.gd")
const Generator = preload("res://scripts/generator.gd")
const Corners = preload("res://scripts/corner_puzzles.gd")


func _initialize() -> void:
	var tiers := [[], [], [], [], []]
	for i in Courses.ROUNDS.size():
		var r := Courses.build(i)
		if r.board.fixed_cells.size() <= 12 and r.positions.size() == 1 and r.puzzle.minimum <= 2:
			tiers[0].append(Rank.id(Rank.HANDMADE, maxi(r.board.extent.x, r.board.extent.y), i))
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
					tiers[tier - 1].append(Rank.id(shape, span, variant, Rank.CORNER + walls.size()))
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
	file.store_line(JSON.stringify({"tiers": tiers, "classics": classics}))
	for tier: Array in tiers:
		print(tier.size())
	quit()
