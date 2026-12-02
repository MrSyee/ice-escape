extends RefCounted

const Board = preload("res://scripts/board.gd")

# A dot is ice. Keep every base mask within 6 × 6 so no enlargement loses a tile.
const SHAPES := [
	{"name": "직사각형", "rows": ["......", "......", "......"]},
	{"name": "직각삼각형", "rows": [".", "..", "...", "....", ".....", "......"]},
	{"name": "마름모", "rows": ["  .", " ...", ".....", " ...", "  ."]},
	{"name": "팔각형", "rows": [" ....", "......", "......", "......", "......", " ...."]},
	{"name": "화살표", "rows": ["   .", "   ..", "......", "   ..", "   ."]},
	{"name": "십자가", "rows": ["  .", "  .", ".....", "  .", "  ."]},
	{"name": "양끝 화살표", "rows": [" .  .", "......", " .  ."]},
	{"name": "모래시계", "rows": [".....", " ...", "  .", " ...", "....."]},
	{"name": "오각 지붕", "rows": ["  .", " ...", ".....", ".....", "....."]},
	{"name": "계단", "rows": ["..", " ..", "  ..", "   ..", "    .."]},
	{"name": "ㄴ자", "rows": ["..", "..", "..", "..", "....."]},
	{"name": "T자", "rows": ["......", "......", "  ..", "  ..", "  .."]},
	{"name": "말굽", "rows": ["..  ..", "..  ..", "..  ..", "......", " ...."]},
	{"name": "H자", "rows": [".   .", ".   .", ".....", ".   .", ".   ."]},
	{"name": "Z자", "rows": [".....", "   ..", "  ..", " ..", "....."]},
	{"name": "E자", "rows": [".....", ".", "....", ".", "....."]},
	{"name": "갈퀴", "rows": [". . .", ". . .", ".....", "  .", "  .", "  ."]},
	{"name": "빗살", "rows": [". . .", ". . .", ". . .", "......"]},
	{"name": "사각 고리", "rows": [".....", ".   .", ".   .", ".   .", "....."]},
	{"name": "나선", "rows": ["......", ".    .", ". .. .", ".  . .", ".... ."]},
	{"name": "아령", "rows": ["..  ..", "......", "..  .."]},
	{"name": "열쇠", "rows": ["...", ". .", "......", "    ..", "     ."]},
	{"name": "왕관", "rows": [".    .", ". .. .", "......", " ....", " ...."]},
	{"name": "돛단배", "rows": ["  .", "  ..", "  ...", "  .", "......", " ...."]},
	{"name": "우산", "rows": ["  ..", " ....", "......", "   .", " . .", " ..."]},
	{"name": "선인장", "rows": ["  .", ". .  .", "...  .", "  ....", "  .", "  ."]},
	{"name": "성벽", "rows": ["..  ..", "..  ..", "......", "......", "..  .."]},
	{"name": "이중 고리", "rows": [".....", ".   .", ".....", ".   .", "....."]},
	{"name": "풍차", "rows": ["  ...", "  .", ".....", "  . .", "... ."]},
	{"name": "저울", "rows": ["  .", ".....", ". . .", ". . .", "  .", " ..."]},
]


static func build(shape: int, span: int, variant: int) -> Dictionary:
	var board := Board.new(_scaled_rows(SHAPES[shape].rows, span))
	var cells := board.fixed_cells.keys()
	var rng := RandomNumberGenerator.new()
	rng.seed = (shape + 1) * 100000 + span
	# Sample starts without replacement across the ten variants.
	for i in range(cells.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: int = cells[i]
		cells[i] = cells[j]
		cells[j] = swap
	var positions := PackedInt32Array([cells[variant]])
	if variant >= 5:
		var offset := rng.randi_range(1, cells.size() - 1)
		positions.append(cells[(variant + offset) % cells.size()])
	var puzzle := _reachable_goal(board, positions, 2 + variant % 5, rng)
	board.targets[puzzle.goal_cell] = 0
	return {"board": board, "positions": positions, "puzzle": puzzle, "new": false}


static func _scaled_rows(mask: Array, span: int) -> Array[String]:
	var width := 0
	for row: String in mask:
		width = maxi(width, row.length())
	var factor := float(span) / maxi(width, mask.size())
	var columns := roundi(width * factor)
	var height := roundi(mask.size() * factor)
	var rows: Array[String] = []
	for y in height:
		var source: String = mask[floori(float(y * mask.size()) / height)]
		var row := ""
		for x in columns:
			var source_x := floori(float(x * width) / columns)
			row += source[source_x] if source_x < source.length() else " "
		rows.append(row)
	return rows


# Breadth-first search in actual move order certifies a shortest witness.
# Choose among cells first reached at the requested depth or the deepest
# available depth. A helper may move but only penguin zero can score.
static func _reachable_goal(board: Board, start: PackedInt32Array, target_depth: int,
		rng: RandomNumberGenerator) -> Dictionary:
	var states: Array[PackedInt32Array] = [start]
	var parents := PackedInt32Array([-1])
	var actions := PackedInt32Array([-1])
	var seen := {_state_key(start): true}
	var goals := {}
	for cell in start:
		goals[cell] = true
	var candidates := PackedInt32Array()
	var first := 0
	for depth in range(1, target_depth + 1):
		var end := states.size()
		var at_depth := PackedInt32Array()
		for current in range(first, end):
			var positions := states[current]
			for piece in positions.size():
				for direction in 4:
					var dest := board.stop(positions, piece, direction)
					if dest < 0:
						continue
					var next := positions.duplicate()
					next[piece] = dest
					var key := _state_key(next)
					if seen.has(key):
						continue
					seen[key] = true
					states.append(next)
					parents.append(current)
					actions.append(piece * 4 + direction)
					if piece == 0 and not goals.has(dest):
						goals[dest] = true
						at_depth.append(states.size() - 1)
		if not at_depth.is_empty():
			candidates = at_depth
		first = end
		if states.size() == end:
			break
	var index := candidates[rng.randi_range(0, candidates.size() - 1)]
	var goal := states[index][0]
	var route := PackedInt32Array()
	while parents[index] >= 0:
		route.append(actions[index])
		index = parents[index]
	route.reverse()
	return {"status": "solved", "minimum": route.size(), "solution": route,
			"goal_cell": goal, "goal_piece": 0}


static func _state_key(positions: PackedInt32Array) -> int:
	if positions.size() == 1:
		return positions[0]
	return (positions[0] << 8) | positions[1]
