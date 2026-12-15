extends RefCounted

const SIZE := 8
const FIELD := Rect2i(0, 0, SIZE, SIZE)
const DIRECTIONS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const TIERS := [
	{ "name": "입문", "count": 14, "gates": 6, "walls": 2, "mirrors": 0, "fragile": 1, "combo": 4 },
	{ "name": "초급", "count": 13, "gates": 5, "walls": 3, "mirrors": 1, "fragile": 1, "combo": 3 },
	{ "name": "중급", "count": 12, "gates": 4, "walls": 4, "mirrors": 2, "fragile": 2, "combo": 3 },
	{ "name": "중상급", "count": 10, "gates": 3, "walls": 6, "mirrors": 3, "fragile": 3, "combo": 2 },
]

var rng := RandomNumberGenerator.new()
var penguins: Dictionary[Vector2i, int] = {}
var walls: Dictionary[Vector2i, int] = {} # -1 is solid, positive values are remaining hits.
var mirrors: Dictionary[Vector2i, int] = {}
var gates: Array[Vector2i] = []
var tier := 0
var fever := false


func generate(level: int) -> void:
	tier = level
	fever = false
	penguins.clear()
	walls.clear()
	mirrors.clear()
	gates.clear()
	var rules: Dictionary = TIERS[tier]
	var edges: Array[Vector2i] = []
	for i in SIZE:
		edges.append_array([Vector2i(i, -1), Vector2i(i, SIZE), Vector2i(-1, i), Vector2i(SIZE, i)])
	for i in rules.gates:
		gates.append(_take(edges))

	# Reserve a clear line for a combo, then sample the remaining interior.
	var lane: Array[Vector2i] = []
	var inward := gates[0].clamp(Vector2i.ZERO, Vector2i.ONE * (SIZE - 1)) - gates[0]
	for i in SIZE:
		lane.append(gates[0] + inward * (i + 1))
	var interior: Array[Vector2i] = []
	for x in range(1, SIZE - 1):
		for y in range(1, SIZE - 1):
			if Vector2i(x, y) not in lane:
				interior.append(Vector2i(x, y))
	for i in rules.walls:
		walls[_take(interior)] = -1
	for i in rules.fragile:
		walls[_take(interior)] = 2
	for i in rules.mirrors:
		mirrors[_take(interior)] = rng.randi_range(0, 1) * 2 - 1
	for i in rules.combo:
		penguins[_take(lane)] = rng.randi_range(0, 4)
	refill()


func _take(cells: Array[Vector2i]) -> Vector2i:
	return cells.pop_at(rng.randi_range(0, cells.size() - 1))


func start_fever() -> void:
	fever = true
	walls.clear()
	mirrors.clear()


func refill() -> void:
	var target: int = TIERS[tier].count
	if penguins.size() < target:
		var empty: Array[Vector2i] = []
		for x in SIZE:
			for y in SIZE:
				var cell := Vector2i(x, y)
				if cell not in penguins and cell not in mirrors and cell not in walls:
					empty.append(cell)
		while penguins.size() < target:
			penguins[_take(empty)] = rng.randi_range(0, 4)
	if fever or has_escape():
		return
	# Gate-adjacent cells are always free of obstacles.
	var source: Vector2i = penguins.keys()[rng.randi_range(0, target - 1)]
	var gate := gates[rng.randi_range(0, gates.size() - 1)]
	penguins[gate.clamp(Vector2i.ZERO, Vector2i.ONE * (SIZE - 1))] = penguins[source]
	penguins.erase(source)


func has_escape() -> bool:
	for cell: Vector2i in penguins:
		for direction: Vector2i in DIRECTIONS:
			if trace(cell, direction).escaped:
				return true
	return false


func trace(start: Vector2i, direction: Vector2i) -> Dictionary:
	var path: Array[Vector2i] = [start]
	var cell := start + direction
	while FIELD.has_point(cell) and cell not in walls and cell not in path:
		path.append(cell)
		if cell in mirrors:
			direction = Vector2i(direction.y, direction.x) * mirrors[cell]
		cell += direction
	var escaped := not FIELD.has_point(cell) and (fever or cell in gates)
	if escaped:
		path.append(cell)
	return { "path": path, "escaped": escaped, "hit": cell }


func routes(start: Vector2i, direction: Vector2i) -> Array[Dictionary]:
	var lines: Array[Dictionary] = [trace(start, direction)]
	if fever:
		var side := Vector2i(direction.y, -direction.x)
		for offset: int in [-1, 1]:
			var cell := start + side * offset
			while FIELD.has_point(cell) and cell not in penguins:
				cell += direction
			if cell in penguins:
				lines.append(trace(cell, direction))
	return lines


# Pack the front penguin first. Store each path so animation follows the same turns.
func slide(lines: Array[Dictionary]) -> Dictionary:
	var moves: Array[Dictionary] = []
	var count := 0
	var cracked := false
	for line in lines:
		var hit: Vector2i = line.hit
		if walls.get(hit, 0) > 0:
			cracked = true
			walls[hit] -= 1
			if walls[hit] == 0:
				walls.erase(hit)
		var path: Array[Vector2i] = line.path
		var first_move := moves.size()
		var end := path.size() - 1
		for i in range(end, -1, -1):
			var cell := path[i]
			if cell not in penguins:
				continue
			var color := penguins[cell]
			penguins.erase(cell)
			if line.escaped:
				count += 1
			else:
				while path[end] in mirrors:
					end -= 1
				penguins[path[end]] = color
			var order := moves.size() - first_move
			moves.append({ "color": color, "path": path.slice(i, end + 1), "delay": i + order })
			if not line.escaped:
				end -= 1
		# Touching pieces start together. Only empty cells delay a collision.
		var followers := moves.size() - first_move - 1
		for index in range(first_move, moves.size()):
			moves[index].delay -= followers
			moves[index].duration = path.size() - 1
	return { "moves": moves, "count": count, "cracked": cracked }
