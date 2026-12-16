extends RefCounted

const Board := preload("res://scripts/rush_board.gd")
const PRESETS := [
	{ "title": "초기", "seconds": 8, "step": 0.12, "returns": 0.10, "split": 0.05, "limit": 8 },
	{ "title": "중반", "seconds": 12, "step": 0.10, "returns": 0.50, "split": 0.25, "limit": 18 },
	{ "title": "풀강화", "seconds": 20, "step": 0.08, "returns": 0.85, "split": 0.60, "limit": 36 },
]
const THRESHOLDS := [0, 15, 40, 80, 150]
const STAGES := ["피버", "슈퍼 피버", "메가 피버", "울트라 피버", "잭팟"]
const MULTIPLIERS := [3, 5, 10, 20, 50]

signal escaped(gate: Vector2i, points: int)
signal collided(cell: Vector2i)

var rules: Dictionary
var rng := RandomNumberGenerator.new()
var idle: Dictionary[Vector2i, int] = {}
var moving: Array[Dictionary] = []
var combo := 0
var stage := 0
var score := 0
var elapsed := 0.0
var ticks := 0
var turn := Vector2i.ZERO


func _init(preset: int) -> void:
	rules = PRESETS[preset]
	rng.seed = 1216
	# Keep an opening collision and the same targets for every comparison.
	idle[Vector2i(3, 3)] = 2
	_launch(Vector2i(0, 3), Vector2i.RIGHT, 0)
	_restock()


func _launch(cell: Vector2i, direction: Vector2i, color: int) -> void:
	moving.append({ "cell": cell, "direction": direction, "color": color })


func _restock() -> void:
	if idle.size() >= 14:
		return
	var empty: Array[Vector2i] = []
	for x in Board.SIZE:
		for y in Board.SIZE:
			var cell := Vector2i(x, y)
			if cell not in idle:
				empty.append(cell)
	for piece in moving:
		empty.erase(piece.cell)
	while idle.size() < 14 and not empty.is_empty():
		var spot: Vector2i = empty.pop_at(rng.randi_range(0, empty.size() - 1))
		idle[spot] = rng.randi_range(0, 4)


func advance(delta: float) -> void:
	elapsed = minf(elapsed + delta, rules.seconds)
	while (ticks + 1) * rules.step <= elapsed + 0.000001:
		ticks += 1
		_step()


func fraction() -> float:
	return clampf(elapsed / rules.step - ticks, 0, 1)


func _step() -> void:
	var previous := moving
	moving = []
	var branches: Array[Dictionary] = []
	for piece in previous:
		var direction: Vector2i = piece.direction
		var cell: Vector2i = piece.cell + direction
		var side := Vector2i(-direction.y, direction.x)
		if not Board.FIELD.has_point(cell):
			_goal(cell)
			cell -= direction * Board.SIZE
			var split: bool = rng.randf() < rules.split
			var returns: bool = rng.randf() < rules.returns
			if split:
				var child := cell + side
				if not Board.FIELD.has_point(child):
					child = cell - side
				branches.append({ "cell": child, "direction": direction, "color": 2 })
			elif not returns:
				continue
		if cell in idle:
			collided.emit(cell)
			if rng.randf() < 0.5:
				side = -side
			branches.append({ "cell": cell, "direction": side, "color": idle[cell] })
			idle.erase(cell)
		_launch(cell, turn if turn != Vector2i.ZERO else direction, piece.color)
	for branch in branches:
		if moving.size() >= rules.limit:
			break
		if branch.cell in idle:
			collided.emit(branch.cell)
			idle.erase(branch.cell)
		_launch(branch.cell, branch.direction, branch.color)
	if moving.is_empty():
		var source: Vector2i = idle.keys()[rng.randi_range(0, idle.size() - 1)]
		_launch(source, turn if turn != Vector2i.ZERO else Board.DIRECTIONS[ticks % 4], idle[source])
		idle.erase(source)
	turn = Vector2i.ZERO
	_restock()


func _goal(gate: Vector2i) -> void:
	combo += 1
	if stage + 1 < THRESHOLDS.size() and combo >= THRESHOLDS[stage + 1]:
		stage += 1
	var points: int = 100 * MULTIPLIERS[stage]
	score += points
	escaped.emit(gate, points)
