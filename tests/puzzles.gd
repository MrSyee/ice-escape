extends SceneTree

const Board = preload("res://scripts/board.gd")
const Solver = preload("res://scripts/solver.gd")
const Generator = preload("res://scripts/generator.gd")
var failures := 0
var checks := 0


func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


# A two-column snake with 31 straight sections; helpers are sealed outside.
func snake() -> Board:
	var board := Board.new()
	board.walls.fill(15)
	var at := 0
	for row in 16:
		var across := 1 if row % 2 == 0 else 3
		board.walls[at] &= ~(1 << across)
		at += 1 if across == 1 else -1
		board.walls[at] &= ~(1 << ((across + 2) % 4))
		if row < 15:
			board.walls[at] &= ~4
			at += 16
			board.walls[at] &= ~1
	return board


# The reference enumerates whole layers, with no heuristic or depth pruning.
func reference(board: Board, start: PackedInt32Array, goal: int, target: int, limit: int) -> int:
	var layer: Array[PackedInt32Array] = [start]
	var seen := {start: true}
	for depth in range(limit + 1):
		var next: Array[PackedInt32Array] = []
		for state in layer:
			if board.wins(state, goal, target):
				return depth
			if depth == limit:
				continue
			for i in state.size():
				for dir in 4:
					var endpoint := board.stop(state, i, dir)
					if endpoint < 0:
						continue
					var child := state.duplicate()
					child[i] = endpoint
					if not seen.has(child):
						seen[child] = true
						next.append(child)
		layer = next
	return -1


func replay(board: Board, start: PackedInt32Array, puzzle: Dictionary) -> PackedInt32Array:
	var state := start.duplicate()
	expect(puzzle.minimum == puzzle.solution.size(), "solution length")
	for action in puzzle.solution:
		var piece: int = action >> 2
		var dest := board.stop(state, piece, action % 4)
		expect(dest >= 0, "illegal action in solution")
		if dest < 0:
			return state
		state[piece] = dest
	expect(board.wins(state, puzzle.goal_cell, puzzle.goal_piece), "solution must reach exit")
	return state


func check_target_layout(board: Board, pieces: PackedInt32Array) -> void:
	var colors := PackedInt32Array()
	colors.resize(16)
	var common := 0
	expect(board.targets.size() == 17, "17 fixed targets")
	for cell in board.targets:
		var x := cell % 16
		var y := cell >> 4
		expect(x > 0 and x < 15 and y > 0 and y < 15 and not Board.CENTER.has(cell), "interior exit")
		expect(board.walls[cell] in [3, 6, 12, 9], "two perpendicular walls at every exit")
		expect(not pieces.has(cell) and not board.mirrors.has(cell), "exit free of starting pieces and mirrors")
		var piece := board.targets[cell]
		if piece == -1:
			common += 1
			var vertical := x in [7, 8] and y % 8 in [2, 3, 4, 5]
			var horizontal := y in [7, 8] and x % 8 in [2, 3, 4, 5]
			expect(vertical or horizontal, "common goal at middle of an inner seam")
			var face := (1 if x == 7 else 3) if vertical else (2 if y == 7 else 0)
			expect(bool(board.walls[cell] & (1 << face)), "common elbow lies along the seam")
		else:
			var quadrant := (x >> 3) + (y >> 3) * 2
			colors[quadrant * 4 + piece] += 1
	expect(common == 1 and colors.count(1) == 16, "one common exit and one of each color per quadrant")


# Reconstruct connected wall shapes from the collision map, independent of
# the generator's placement bookkeeping. The base board owns perimeter/center.
func check_wall_shapes(board: Board) -> int:
	var base := Board.new()
	var graph := {}
	for cell in 256:
		var extra := board.walls[cell] & ~base.walls[cell]
		var top_left := Vector2i(cell % 16, cell >> 4)
		for dir in [1, 2]:
			if not (extra & (1 << dir)):
				continue
			var first := top_left + (Vector2i.RIGHT if dir == 1 else Vector2i.DOWN)
			var last := top_left + Vector2i.ONE
			if not graph.has(first):
				graph[first] = []
			if not graph.has(last):
				graph[last] = []
			graph[first].append(last)
			graph[last].append(first)
	var seen := {}
	var edge_halves := PackedInt32Array()
	edge_halves.resize(8)
	var stairs := {}
	var corners: Array[Vector2i] = []
	var orientations := PackedInt32Array()
	orientations.resize(16)
	for root: Vector2i in graph:
		if seen.has(root):
			continue
		var component: Array[Vector2i] = [root]
		seen[root] = true
		var cursor := 0
		while cursor < component.size():
			for neighbor: Vector2i in graph[component[cursor]]:
				if not seen.has(neighbor):
					component.append(neighbor)
					seen[neighbor] = true
			cursor += 1
		for v in component:
			expect(not (v.x in range(7, 10) and v.y in range(7, 10)), "no wall touching center island")
		if component.size() == 2:
			var attached := false
			for v in component:
				if v.y in [0, 16]:
					edge_halves[(0 if v.y == 0 else 2) + int(v.x >= 8)] += 1
					attached = true
				if v.x in [0, 16]:
					edge_halves[(4 if v.x == 0 else 6) + int(v.y >= 8)] += 1
					attached = true
			expect(attached, "single segment must join outer perimeter")
		else:
			expect(component.size() in [3, 4], "only simple elbows or stairs")
			var component_goals: Array[Vector2i] = []
			if component.size() in [3, 4]:
				for v in component:
					expect(v.x > 0 and v.x < 16 and v.y > 0 and v.y < 16, "bend detached from perimeter")
					if graph[v].size() == 2:
						var leg: Vector2i = graph[v][0] - v
						var other: Vector2i = graph[v][1] - v
						expect(leg.x * other.x + leg.y * other.y == 0, "right angle at each elbow")
						# The inside target-sized square touches both legs.
						var inside := v + (leg + other).min(Vector2i.ZERO)
						corners.append(inside)
						component_goals.append(inside)
						var q := (inside.x >> 3) + 2 * (inside.y >> 3)
						var dir := [3, 6, 12, 9].find(board.walls[inside.y * 16 + inside.x])
						expect(dir >= 0, "two corner walls around inside square")
						if dir >= 0:
							orientations[4 * q + dir] += 1
			if component.size() == 4:
				var incident := 0
				for vertex in component:
					incident += graph[vertex].size()
				expect(incident == 6, "exactly three distinct wall segments for two goals")
				expect(component_goals.size() == 2, "two perpendicular bends on staircase")
				if component_goals.size() == 2:
					var left := component_goals[0].min(component_goals[1])
					var right := left + Vector2i.RIGHT
					expect(left in component_goals and right in component_goals, "adjacent left and right goal cells")
					expect(board.walls[left.y * 16 + left.x] == 3 and board.walls[right.y * 16 + right.x] == 12, "left ㄱ and right ㄴ share the full divider")
					var q := (component_goals[0].x >> 3) + 2 * (component_goals[0].y >> 3)
					expect(not stairs.has(q), "one staircase per mirrored quadrant")
					stairs[q] = true
	var mirrored := {}
	for cell in board.mirrors:
		mirrored[((cell % 16) >> 3) + 2 * (cell >> 7)] = true
	expect(stairs == mirrored and stairs.size() == board.mirrors.size(), "mirror and staircase quadrants coincide")
	if not stairs.is_empty():
		expect((stairs.has(0) or stairs.has(2)) and (stairs.has(1) or stairs.has(3)), "stairs on both halves")
	expect(edge_halves.count(1) == 8, "one inward divider per outer half-edge")
	var counts := PackedInt32Array([0, 0, 0, 0])
	for corner in corners:
		counts[(corner.x >> 3) + 2 * (corner.y >> 3)] += 1
		var nearest := 16
		for neighbor in corners:
			if neighbor != corner:
				var gap := (neighbor - corner).abs()
				nearest = mini(nearest, maxi(gap.x, gap.y))
		expect(nearest >= 1 and nearest <= 4, "nearest elbow within four cells")
	for cell: int in board.targets:
		expect(Vector2i(cell % 16, cell >> 4) in corners, "every goal inside an actual elbow")
	expect(counts.count(4) + counts.count(5) == 4, "four to five corners per quadrant")
	expect(corners.size() == 17 and counts.count(5) == 1, "exactly one fifth elbow")
	expect(not orientations.has(0), "each quadrant has all four bend orientations")
	return corners.size()


func check_mirrors(board: Board) -> void:
	var cells := board.mirrors.keys()
	expect(cells.size() == 2, "exactly two mirrors on the whole board")
	if cells.size() != 2:
		return
	expect((board.mirrors[cells[0]] >> 1) != (board.mirrors[cells[1]] >> 1), "distinct mirror colors")
	var delta := Vector2i(cells[1] % 16 - cells[0] % 16, (cells[1] >> 4) - (cells[0] >> 4)).abs()
	expect(maxi(delta.x, delta.y) >= 3, "mirrors separated across the whole board")
	for cell: int in cells:
		var x := cell % 16
		var y := cell >> 4
		expect(x >= 2 and x <= 13 and y >= 2 and y <= 13, "mirror away from perimeter")
		for row in range(maxi(0, y - 1), mini(16, y + 2)):
			for col in range(maxi(0, x - 1), mini(16, x + 2)):
				expect(board.walls[row * 16 + col] == 0, "clear space around mirror")


# Independently group the perimeter by walking open edges between perimeter cells.
func check_edge_access(board: Board, pieces: PackedInt32Array) -> void:
	var groups := {}
	var count := 0
	for origin in 256:
		if not _is_edge(origin) or groups.has(origin):
			continue
		var fringe := [origin]
		groups[origin] = count
		while not fringe.is_empty():
			var cell: int = fringe.pop_back()
			for dir in 4:
				var adj := cell + int(Board.STEPS[dir])
				if board.walls[cell] & (1 << dir) or not _is_edge(adj) or groups.has(adj):
					continue
				groups[adj] = count
				fringe.append(adj)
		count += 1
	expect(count == 8 and groups.size() == 60, "60 perimeter cells split into eight sections")
	for piece in pieces.size():
		var state := pieces.duplicate()
		var pending := [state[piece]]
		var seen := {state[piece]: true}
		var stops := {}
		while not pending.is_empty() and stops.size() < 8:
			state[piece] = pending.pop_back()
			for dir in 4:
				var path := board.trace(state, piece, dir)
				if path.is_empty():
					continue
				var dest := path[-1]
				if groups.has(dest):
					stops[groups[dest]] = true
				if not seen.has(dest):
					seen[dest] = true
					pending.append(dest)
		expect(stops.size() == 8, "piece %d can stop in every perimeter section" % piece)


func _is_edge(cell: int) -> bool:
	return cell < 16 or cell >= 240 or cell % 16 == 0 or cell % 16 == 15


func check_no_crossing(board: Board) -> void:
	var pawns := PackedInt32Array([-1, -1, -1, -1, -1])
	var crossed := false
	for piece in pawns.size():
		for start in 256:
			if not _is_edge(start):
				continue
			pawns[piece] = start
			for dir in 4:
				for cell in board.trace(pawns, piece, dir):
					if absi(cell % 16 - start % 16) == 15 or absi((cell >> 4) - (start >> 4)) == 15:
						crossed = true
		pawns[piece] = -1
	expect(not crossed, "no piece reaches the opposite edge during a slide")


func check_crossing_fixtures(gen: Generator) -> void:
	var board := Board.new()
	board.walls.fill(15)
	# Carve a bent corridor from the left edge to the right edge.
	var cell := 64
	for dir: int in [1, 1, 1, 1, 2, 2, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]:
		board.walls[cell] &= ~(1 << dir)
		cell += int(Board.STEPS[dir])
		board.walls[cell] &= ~(1 << ((dir + 2) % 4))
	expect(not gen.has_edge_crossing(board), "bends without reflectors block a one-slide crossing")
	board.mirrors[68] = 1
	board.mirrors[116] = 3
	expect(gen.has_edge_crossing(board), "two turns can cross the board in one slide")
	board.add_wall(121, 1)
	expect(not gen.has_edge_crossing(board), "permanent wall stops the reflected crossing")
	expect(gen.has_edge_crossing(Board.new()), "reject unobstructed straight crossings")


func check_goal_schedule() -> void:
	var easy := Generator.Band.EASY
	var medium := Generator.Band.MEDIUM
	var hard := Generator.Band.HARD
	for n in range(1, 31):
		var expected := easy if n <= 3 else medium if n <= 7 else -1 if n <= 9 else hard
		expect(Generator.band_for(n) == expected, "move band %d" % n)
	for tier in [Generator.Rules.BASIC, Generator.Rules.MIRRORS, Generator.Rules.HARD]:
		var plan := Generator.remaining_bands(tier, PackedInt32Array())
		expect(plan.size() == 5 and plan.count(easy) == [0, 2, 2, 1][tier]
				and plan.count(medium) == [0, 3, 2, 1][tier]
				and plan.count(hard) == [0, 0, 1, 3][tier], "five-round quotas")
	expect(Generator.remaining_bands(Generator.Rules.HARD, PackedInt32Array([10, 5])) == [hard, easy, hard],
			"swapping a medium round defers the easy one")
	var board := snake()
	board.targets[32] = 0
	board.targets[113] = 0
	var rng := RandomNumberGenerator.new()
	var gen := Generator.new()
	var start := PackedInt32Array([0, 8, 9, 10, 11])
	var goal := gen.select_goal(board, start, rng, PackedInt32Array(), [medium, hard])
	var end := replay(board, start, goal)
	expect(goal.has("preview") and goal.preview.positions == end, "preview starts after the chosen route")
	if not goal.has("preview"):
		return
	var used := PackedInt32Array([goal.goal_cell])
	var future := gen.select_goal(board, end, rng, used, [hard], null, goal.preview)
	expect(future.minimum == 10 and future.goal_cell == 113, "preview certifies a fresh ten-move goal")
	replay(board, end, future)
	var other := gen.select_goal(board, start, rng, used, [hard], null, goal.preview)
	expect(other.minimum == 14, "a different finish invalidates the preview")
	replay(board, start, other)
	var gap := snake()
	gap.targets[64] = 0
	gap.targets[65] = 0
	expect(gen.select_goal(gap, start, rng, PackedInt32Array(), [hard]).is_empty(),
			"eight and nine moves are outside all bands even on fallback")


func _initialize() -> void:
	check_goal_schedule()
	var board := snake()
	var solver := Solver.new()
	var start := PackedInt32Array([0, 8, 9, 10, 11])
	for cell in [0, 1, 17, 16, 241, 240]:
		var exact := reference(board, start, cell, 0, 31)
		var result := solver.solve(board, start, cell, 0)
		if cell == 240:
			expect(exact == 31 and result.status == "no_solution_within_limit", "31 boundary")
		else:
			expect(result.status == "solved" and result.minimum == exact, "snake BFS %d" % cell)
			if cell == 241:
				expect(result.minimum == 30, "30 must be playable")
				result.goal_cell = cell
				result.goal_piece = 0
				replay(board, start, result)
	expect(solver.solve(board, start, 7, 0).status == "no_solution_within_limit", "unreachable goal")
	expect(solver.solve(board, start, 16, 0, 0).status == "budget", "budget distinct from unsolvable")
	var gen := Generator.new()
	check_crossing_fixtures(gen)
	var pocket := Board.new()
	pocket.add_wall(2, 1)
	for cell in 3:
		pocket.add_wall(cell, 2)
	expect(not gen.guarantees_mobility(pocket), "reject isolated three-cell pocket")
	expect(gen.guarantees_mobility(Board.new()), "open board guarantees mobility")
	var rng := RandomNumberGenerator.new()
	board.targets[32] = 0
	board.targets[81] = 0
	var range_used := PackedInt32Array([8, 9])
	var long_goal := gen.select_goal(board, start, rng, range_used, [Generator.Band.HARD])
	expect(long_goal.minimum == 10, "hard range includes ten")
	replay(board, start, long_goal)
	var medium := gen.select_goal(board, start, rng, range_used, [Generator.Band.MEDIUM])
	expect(medium.minimum == 4, "medium range includes four")
	replay(board, start, medium)
	range_used.append(81)
	expect(gen.select_goal(board, start, rng, range_used, [Generator.Band.HARD]).minimum == 4, "used exit excluded on fallback")
	var stop := Semaphore.new()
	stop.post()
	expect(gen.select_goal(board, start, rng, range_used, [Generator.Band.MEDIUM], stop).is_empty(), "cancel pending selection")
	var mixed_counts := {}
	for layout_seed in 128:
		rng.seed = layout_seed
		var rules: Generator.Rules = [Generator.Rules.BASIC, Generator.Rules.MIRRORS, Generator.Rules.MIXED][layout_seed % 3]
		var deal := gen.make_board(rng, rules)
		var sampled: Board = deal.board
		check_no_crossing(sampled)
		check_edge_access(sampled, deal.positions)
		if layout_seed == 0:
			# Seal only the black penguin inside an interior cell.
			var stranded: PackedInt32Array = deal.positions.duplicate()
			var trap := 33
			while stranded.has(trap):
				trap += 1
			stranded[4] = trap
			var sealed := Board.new()
			sealed.walls = sampled.walls.duplicate()
			sealed.mirrors = sampled.mirrors.duplicate()
			for dir in 4:
				sealed.add_wall(trap, dir)
			expect(not gen.all_pieces_reach_edges(sealed, stranded), "reject deal with a trapped penguin")
		check_target_layout(sampled, deal.positions)
		check_wall_shapes(sampled)
		if rules == Generator.Rules.MIXED:
			mixed_counts[sampled.mirrors.size()] = true
		else:
			expect(sampled.mirrors.size() == (2 if rules == Generator.Rules.MIRRORS else 0), "selected mirror rule")
		if not sampled.mirrors.is_empty():
			check_mirrors(sampled)
	expect(mixed_counts.size() == 2, "mixed rules generate both types")
	var hard_walls := {}
	for seed_value in [102, 103, 109]:
		rng.seed = seed_value
		var sample := gen.make_hard_board(rng)
		var puzzle: Dictionary = sample.puzzle
		var verified := solver.solve(sample.board, sample.positions, puzzle.goal_cell, puzzle.goal_piece, 150000)
		expect(verified.get("minimum", 0) == puzzle.minimum and puzzle.minimum >= 10, "generated hard minimum")
		expect(sample.board.hard and not hard_walls.has(sample.board.walls), "fresh hard geometry")
		hard_walls[sample.board.walls] = true
		check_target_layout(sample.board, sample.positions)
		check_wall_shapes(sample.board)
		check_edge_access(sample.board, sample.positions)
		replay(sample.board, sample.positions, puzzle)
	# Same fixed goal, two starting positions, independently certified minima.
	rng.seed = 1014
	var hard := gen.make_board(rng, Generator.Rules.BASIC)
	var long_route := solver.solve(hard.board, hard.positions, 36, 1, 100000)
	expect(long_route.get("minimum") == 11, "generated eleven-move classic puzzle")
	if long_route.status == "solved":
		long_route.goal_cell = 36
		long_route.goal_piece = 1
		replay(hard.board, hard.positions, long_route)
		var moved: PackedInt32Array = hard.positions.duplicate()
		var action: int = long_route.solution[0]
		moved[action >> 2] = hard.board.stop(moved, action >> 2, action % 4)
		expect(solver.solve(hard.board, moved, 36, 1, 100000).get("minimum") == 10, "first move changes same goal to ten moves")
	var wall_sets: Dictionary = {}
	for seed_value in [2, 5, 8, 23, 36, 41]:
		rng.seed = seed_value
		var deal := gen.make_board(rng)
		var generated: Board = deal.board
		wall_sets[generated.walls] = true
		expect(gen.guarantees_mobility(generated), "every successor position remains playable")
		var pieces: PackedInt32Array = deal.positions
		check_target_layout(generated, pieces)
		var original_targets := generated.targets.duplicate()
		var paths: Array[PackedInt32Array] = []
		paths.resize(pieces.size() * Board.PATHS_PER_PIECE)
		var used := PackedInt32Array()
		for round_idx in 5:
			var puzzle := gen.make_puzzle(generated, pieces, rng, 2400, used)
			expect(not puzzle.is_empty(), "drawable fixed exit at round %d" % round_idx)
			if puzzle.is_empty():
				break
			expect(generated.targets.get(puzzle.goal_cell, -2) == puzzle.goal_piece, "cell keeps its fixed target color")
			expect(not pieces.has(puzzle.goal_cell) and not used.has(puzzle.goal_cell), "only vacant, unused exits drawn")
			used.append(puzzle.goal_cell)
			for piece in pieces.size():
				for dir in 4:
					expect(generated.cached_stop(pieces, piece, dir, paths) == generated.stop(pieces, piece, dir),
							"cached stop must match real movement across rounds")
			if puzzle.minimum <= 3:
				expect(reference(generated, pieces, puzzle.goal_cell, puzzle.goal_piece, puzzle.minimum) == puzzle.minimum, "generated BFS")
			pieces = replay(generated, pieces, puzzle)
		expect(original_targets == generated.targets, "same targets throughout five rounds")
		expect(gen.make_puzzle(generated, pieces, rng, 0).is_empty(), "budget expiry does not promote an arbitrary square")
		expect(gen.make_puzzle(generated, pieces, rng, 2400, PackedInt32Array(generated.targets.keys())).is_empty(), "used targets stay exhausted")
	var common := Board.new()
	common.add_wall(17, 0)
	common.add_wall(17, 3)
	common.targets[17] = -1
	var near := PackedInt32Array([0, 4, 8, 12, 18])
	var common_puzzle := gen.make_puzzle(common, near, rng)
	expect(common_puzzle.minimum == 1 and common_puzzle.solution[0] >> 2 == 4, "black piece can solve the common target")
	near[4] = 17
	expect(gen.make_puzzle(common, near, rng).is_empty(), "occupied target cannot be drawn")
	expect(wall_sets.size() == 6, "distinct layouts")
	print("Puzzle tests: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
