extends "res://scripts/generator.gd"

# Fresh search state for each worker. Never move the seal on the displayed board.
var _cancel: Semaphore
var _distances := {}
var _before := {}
var _solver := Solver.new()
var _seal_offset := 0


func _cancelled() -> bool:
	if _cancel == null or not _cancel.try_wait():
		return false
	_cancel.post()
	return true


func _place_holes(board: Board, positions: PackedInt32Array, rng: RandomNumberGenerator, count: int) -> bool:
	var cells: Array[int] = []
	for cell in 256:
		if board.walls[cell] or positions.has(cell) or board.targets.has(cell):
			continue
		var clear := true
		for step: int in Board.STEPS:
			if positions.has(cell + step) or board.targets.has(cell + step):
				clear = false
		if clear:
			cells.append(cell)
	while not cells.is_empty():
		var cell: int = cells.pop_at(rng.randi_range(0, cells.size() - 1))
		var valid := true
		for other in board.holes:
			var dx := absi(cell % 16 - other % 16)
			var dy := absi((cell >> 4) - (other >> 4))
			if dx == 0 or dy == 0 or dx + dy < (6 if board.holes.size() % 2 and other == board.holes[-1] else 3):
				valid = false
		if valid:
			board.holes.append(cell)
			if board.holes.size() == count:
				return true
	return false


func _variants(board: Board) -> Array[Board]:
	var choices: Array[Board] = []
	if board.holes.size() != 4:
		choices.append(board)
		return choices
	for i in board.holes.size():
		var cell := board.holes[(i + _seal_offset) % board.holes.size()]
		if cell == board.seal:
			continue
		var other := Board.new([], board.island)
		other.walls = board.walls
		other.targets = board.targets
		other.holes = board.holes
		other.seal = cell
		other.required_rounds = board.required_rounds
		choices.append(other)
	return choices


func _distance_to(board: Board, goal: int) -> PackedInt32Array:
	if not _distances.has(goal):
		var mover := board.targets[goal] if not board.mirrors.is_empty() else 0
		if not _before.has(mover):
			_before[mover] = Solver.relaxed_predecessors(board, mover)
		_distances[goal] = Solver.relaxed_distances(_before[mover], goal)
	return _distances[goal]


func _solve(board: Board, state: PackedInt32Array, goal: int, budget: int, limit: int) -> Dictionary:
	var piece := board.targets[goal]
	if piece >= 0:
		return _solver.solve_colored(board, state, goal, piece, _distance_to(board, goal), budget, _cancel, limit)
	_solver.batch_cancel = _cancel
	var result := _solver.solve(board, state, goal, piece, budget, null, limit)
	if result.status != "solved":
		return {}
	result.goal_cell = goal
	result.goal_piece = piece
	return result


func _candidate(board: Board, state: PackedInt32Array, puzzle: Dictionary, reward: bool) -> Dictionary:
	var end := state.duplicate()
	var opened := false
	var opener := -1
	var shared := false
	var used := false
	for action: int in puzzle.solution:
		var piece := action >> 2
		var dir := action % 4
		if board.holes.is_empty():
			used = used or board.reflects(end, piece, dir)
			end[piece] = board.stop(end, piece, dir)
		else:
			var move := board.tunnel_move(end, piece, dir, opened)
			if not opened and move & Board.OPEN:
				opener = piece
			if move & Board.USED:
				used = true
				shared = shared or (opener >= 0 and opener != piece)
			opened = bool(move & Board.OPEN)
			end[piece] = move & 255
	var priority := 0
	if reward and used:
		# A budget cut-off is not proof that the gimmick is necessary.
		var check := Solver.new()
		check.batch_cancel = _cancel
		check.forbid_gimmick = true
		var alt := check.solve(board, state, puzzle.goal_cell, puzzle.goal_piece, 1600, null, puzzle.minimum)
		if alt.status == "no_solution_within_limit":
			priority = 2 if shared else 1
	return {"board": board, "puzzle": puzzle, "end": end, "priority": priority}


func _options(board: Board, state: PackedInt32Array, goals: Array[int], band: int,
		preview: bool, reward: bool) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var order := goals.duplicate()
	var limit := EASY_MAX if band == Band.EASY else MEDIUM_MAX
	if band == Band.HARD:
		limit = Solver.MAX_MOVES
		order = order.filter(func(g: int) -> bool: return board.targets[g] >= 0)
		order.sort_custom(func(a: int, b: int) -> bool:
			return _distance_to(board, a)[state[board.targets[a]]] > _distance_to(board, b)[state[board.targets[b]]])
	var variants := _variants(board)
	for variant in variants:
		var tried := {}
		var first := options.size()
		var budgets := [700, 12000] if band == Band.HARD and not preview else [400 if preview else 480]
		for budget: int in budgets:
			for goal in order:
				if _cancelled():
					return []
				if tried.has(goal) or state.has(goal):
					continue
				var piece := board.targets[goal]
				if piece >= 0:
					var bound := _distance_to(board, goal)[state[piece]]
					if bound > limit or (band == Band.HARD and bound < (4 if budget > 700 else 3)):
						continue
				if band == Band.HARD and _has_short_solo_route(variant, state, goal, piece):
					tried[goal] = true
					continue
				var result := _solve(variant, state, goal, budget, limit)
				if result.is_empty():
					continue
				tried[goal] = true
				if band_for(result.minimum) != band:
					continue
				if preview:
					return [result]
				options.append(_candidate(variant, state, result, reward))
				if band == Band.HARD or options.size() >= 5 or (variants.size() > 1 and options.size() - first >= 2):
					break
			if not options.is_empty() and options.back().board == variant:
				break
		if options.size() >= 5 or (not options.is_empty() and (not reward or band == Band.HARD)):
			break
	options.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.priority > b.priority)
	return options


func _pick(board: Board, state: PackedInt32Array, rng: RandomNumberGenerator, excluded: PackedInt32Array,
		bands: Array, reward: bool, fresh: bool) -> Dictionary:
	var goals: Array[int] = []
	for goal in board.targets:
		if not excluded.has(goal):
			goals.insert(rng.randi_range(0, goals.size()), goal)
	var tried := {}
	var order := [bands.front()] if fresh else bands + [Band.MEDIUM, Band.EASY, Band.HARD]
	for band: int in order:
		if tried.has(band) or _cancelled():
			continue
		tried[band] = true
		var choices := _options(board, state, goals, band, false, reward)
		if choices.is_empty():
			continue
		var left := bands.duplicate()
		_consume_band(left, band)
		if not left.is_empty() and left.front() != Band.MEDIUM:
			for i in mini(5, choices.size()):
				var candidate := choices[i]
				var unused := goals.duplicate()
				unused.erase(candidate.puzzle.goal_cell)
				if not _options(candidate.board, candidate.end, unused, left.front(), true, false).is_empty():
					return candidate
		return choices.front()
	if side < Board.SIZE and not fresh:
		# Few exits remain on a small board. Retry without the distance shortlist.
		for goal in goals:
			if state.has(goal) or _cancelled():
				continue
			var puzzle := _solve(board, state, goal, HARD_SEARCH_BUDGET, Solver.MAX_MOVES)
			if not puzzle.is_empty() and band_for(puzzle.minimum) >= 0:
				return _candidate(board, state, puzzle, false)
	return {}


func _hard_start(board: Board, state: PackedInt32Array, rng: RandomNumberGenerator) -> Dictionary:
	# Prefer a distant target while keeping the tunnel exits clear.
	var choices: Array[Vector3i] = []
	for goal in board.targets:
		if board.targets[goal] < 0:
			continue
		var distances := _distance_to(board, goal)
		for cell in 256:
			if distances[cell] < 5 or distances[cell] == Solver.UNREACHABLE:
				continue
			if state.has(cell) or board.targets.has(cell) or board.mirrors.has(cell) or board.holes.has(cell):
				continue
			var clear := true
			for step: int in Board.STEPS:
				if board.holes.has(cell + step):
					clear = false
			if clear:
				choices.append(Vector3i(-distances[cell] * 256 + rng.randi_range(0, 255), goal, cell))
	choices.sort()
	var variants := _variants(board)
	for index in mini(8, choices.size()):
		if _cancelled():
			return {}
		board = variants[index % variants.size()]
		var candidate := choices[index]
		var piece := board.targets[candidate.y]
		var test := state.duplicate()
		test[piece] = candidate.z
		if side < Board.SIZE and not all_pieces_reach_edges(board, test):
			continue
		if _has_short_solo_route(board, test, candidate.y, piece):
			continue
		var result := _solve(board, test, candidate.y, 10000, Solver.MAX_MOVES)
		if result.get("minimum", 0) >= HARD_MINIMUM:
			state[piece] = candidate.z
			return _candidate(board, state, result, true)
	return {}


func generate(rng: RandomNumberGenerator, rules: Rules, gimmick: int, size: Vector2i,
		board: Board, state: PackedInt32Array, excluded: PackedInt32Array, played: PackedInt32Array,
		cancel: Semaphore) -> Dictionary:
	_cancel = cancel
	center_size = size
	var fresh := board == null
	if gimmick == Gimmick.SEAL:
		_seal_offset = rng.randi_range(0, 3)
	var bands := remaining_bands(rules, PackedInt32Array() if fresh else played)
	while not _cancelled():
		_before.clear()
		_distances.clear()
		var choice := {}
		if fresh:
			var layout_rules := Rules.MIRRORS if gimmick == Gimmick.MIRROR else Rules.BASIC
			if side < Board.SIZE and rules == Rules.HARD:
				layout_rules = Rules.MIXED
			var layout := make_board(rng, layout_rules, cancel)
			if layout.is_empty():
				return {}
			board = layout.board
			state = layout.positions
			if gimmick >= Gimmick.TUNNEL and not _place_holes(board, state, rng, 4 if gimmick == Gimmick.SEAL else 2):
				continue
			if rules == Rules.HARD:
				choice = _hard_start(board, state, rng)
				if choice.is_empty():
					continue
				if side < Board.SIZE:
					board.hard = true
		var reward := gimmick != Gimmick.SEAL or board.required_rounds < (1 if rules == Rules.HARD else 2)
		if choice.is_empty():
			choice = _pick(board, state, rng, excluded, bands, reward, fresh)
		if choice.is_empty():
			if fresh:
				continue
			return {"board": board, "positions": state, "puzzle": {}, "new": false}
		if choice.priority > 0 and gimmick == Gimmick.SEAL:
			choice.board.required_rounds += 1
		return {"board": choice.board, "positions": state, "puzzle": choice.puzzle, "new": fresh}
	return {}
