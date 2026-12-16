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

const HOLD_DELAY := 0.18
const PERFECT_START := 0.68
const PERFECT_END := 0.90
const MAX_EXTRA := 3.0

const TANKS := ["황금 어항", "무지개 어항", "다이아 어항", "잭팟"]
const TARGETS := [[0, 8, 28, 98], [0, 20, 75, 275], [0, 55, 245, 880]]
const FLIGHT := 0.36
signal expanded
signal escaped(gate: Vector2i, points: int)
signal collided(cell: Vector2i)

var side_length := Board.SIZE
var tier := 0
var goals: Array
var banked := 0
var deposits: Array[int] = []
var full_tick := -1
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
var duration: float
var time_limit := INF
var focus := Vector2i.ZERO
var held: Array[Dictionary] = []
var charging := false
var charge_start := 0.0
var ready_at := 0.0
var boost_until := 0.0
var boost := 1.0
var perfects := 0
var radius: float


func _init(preset: int, expand := false) -> void:
	rules = PRESETS[preset].duplicate()
	goals = TARGETS[preset]
	if expand:
		side_length = 10
	duration = rules.seconds
	radius = preset + 1.0
	rng.seed = 1216
	# Keep an opening collision and the same targets for every comparison.
	var mid := (side_length >> 1) - 1
	idle[Vector2i(mid, mid)] = 2
	_launch(Vector2i(0, mid), Vector2i.RIGHT, 0)
	_restock()


func _launch(cell: Vector2i, direction: Vector2i, color: int) -> void:
	moving.append({ "cell": cell, "direction": direction, "color": color })


func _restock() -> void:
	var stock := 14 if side_length == Board.SIZE else roundi(side_length * side_length * 0.21)
	if charging or idle.size() >= stock:
		return
	var empty: Array[Vector2i] = []
	for x in side_length:
		for y in side_length:
			var cell := Vector2i(x, y)
			if cell not in idle:
				empty.append(cell)
	for piece in moving:
		empty.erase(piece.cell)
	while idle.size() < stock and not empty.is_empty():
		var spot: Vector2i = empty.pop_at(rng.randi_range(0, empty.size() - 1))
		idle[spot] = rng.randi_range(0, 4)


func begin_pull(cell: Vector2i, pressed_at: float) -> void:
	focus = cell
	charge_start = pressed_at
	charging = true


func perfect_window() -> bool:
	var age := elapsed - charge_start
	return charging and age >= PERFECT_START and age <= PERFECT_END


func _collect(reach: float) -> void:
	for i in range(moving.size() - 1, -1, -1):
		if focus.distance_to(moving[i].cell) <= reach:
			var piece: Dictionary = moving.pop_at(i)
			piece.caught = ticks * rules.step
			held.append(piece)
	for cell: Vector2i in idle.keys():
		if moving.size() + held.size() >= rules.limit:
			break
		if focus.distance_to(cell) <= reach:
			held.append({ "cell": cell, "color": idle[cell], "caught": ticks * rules.step })
			idle.erase(cell)


func cancel_pull() -> void:
	charging = false
	for piece in held:
		if piece.has("direction"):
			moving.append(piece)
		elif piece.cell not in idle:
			idle[piece.cell] = piece.color
	held.clear()


func release() -> int:
	var perfect := perfect_window()
	var tap := not charging
	if elapsed < ready_at or elapsed >= duration:
		return 0
	var reach := radius if tap else radius + 1.0
	_collect(reach * 2 if perfect else reach)
	charging = false
	var count := held.size()
	if count == 0:
		return 0
	# Fan out from the vortex in parallel lanes so the flock stays visible.
	for i in count:
		var piece := held[i]
		var cell: Vector2i = piece.cell
		var direction: Vector2i = Board.DIRECTIONS[i % 4]
		if tap and cell != focus:
			var offset := cell - focus
			direction = Vector2i(signi(offset.x), 0) if absi(offset.x) > absi(offset.y) else Vector2i(0, signi(offset.y))
		elif not tap:
			var side := Vector2i(-direction.y, direction.x)
			var row := floori(i / 4.0)
			var lane := ceili(row * 0.5) * (-1 if row % 2 else 1)
			cell = (focus + side * lane).clamp(Vector2i.ZERO, Vector2i.ONE * (side_length - 1))
		_launch(cell, direction, piece.color)
	held.clear()
	ready_at = elapsed + (0.95 if tap else 0.35)
	if elapsed >= boost_until or boost < 5:
		boost = 1.5 if tap else 2.0
		boost_until = elapsed + (0.55 if tap else 0.9)
	if perfect:
		perfects += 1
		boost = 5.0
		boost_until = elapsed + 1.1
		duration = minf(time_limit, minf(rules.seconds + MAX_EXTRA, duration + 0.5))
	return count


func advance(delta: float) -> void:
	elapsed = minf(elapsed + delta, duration)
	while (ticks + 1) * rules.step <= elapsed + 0.000001:
		ticks += 1
		_step()
		if side_length > Board.SIZE:
			deposits.append(combo)
			if deposits.size() > roundi(FLIGHT / rules.step):
				banked = deposits.pop_front()
			if tier + 1 < goals.size() and banked >= goals[tier + 1]:
				if full_tick < 0:
					full_tick = ticks
				elif (ticks - full_tick) * rules.step >= 0.20:
					_expand()
		if charging:
			var age: float = ticks * rules.step - charge_start
			_collect((radius + 1.0) * smoothstep(0.0, PERFECT_END, age))


func _expand() -> void:
	full_tick = -1
	tier += 1
	stage = [0, 1, 2, 4][tier]
	side_length += 2
	rules.limit += 8
	rules.split = minf(0.9, rules.split + 0.18)
	radius += 0.5
	focus += Vector2i.ONE
	var previous := idle
	idle = {}
	for cell in previous:
		idle[cell + Vector2i.ONE] = previous[cell]
	for piece in moving + held:
		piece.cell += Vector2i.ONE
	expanded.emit()
	if tier == 3:
		# Cash out every remaining penguin once, including those held in the vortex.
		for cell in idle:
			_goal(cell)
		for piece in moving + held:
			_goal(piece.cell)
		idle.clear()
		moving.clear()
		held.clear()
	for i in mini(rules.limit - moving.size() - held.size(), 5 + tier * 3):
		_launch(Vector2i(1 + i % (side_length - 2), 0 if i % 2 else side_length - 1),
			Vector2i.DOWN if i % 2 else Vector2i.UP, i % 5)
	_restock()


func fraction() -> float:
	return clampf(elapsed / rules.step - ticks, 0, 1)


func _step() -> void:
	var field := Rect2i(0, 0, side_length, side_length)
	var boosted: bool = boost == 5 and ticks * rules.step < boost_until
	var limit: int = rules.limit
	if boosted:
		limit += floori(limit * 0.5)
	var previous := moving
	moving = []
	var branches: Array[Dictionary] = []
	var excess := maxi(0, previous.size() + held.size() - limit)
	for piece in previous:
		var direction: Vector2i = piece.direction
		var cell: Vector2i = piece.cell + direction
		var side := Vector2i(-direction.y, direction.x)
		if not field.has_point(cell):
			_goal(cell)
			# Let temporary extra penguins finish their trip before retiring them.
			if excess > 0:
				excess -= 1
				continue
			cell -= direction * side_length
			var split: bool = rng.randf() < rules.split or boosted
			var returns: bool = rng.randf() < rules.returns
			if split:
				var child := cell + side
				if not field.has_point(child):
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
		if moving.size() + held.size() >= limit:
			break
		if branch.cell in idle:
			collided.emit(branch.cell)
			idle.erase(branch.cell)
		_launch(branch.cell, branch.direction, branch.color)
	if moving.is_empty() and held.is_empty() and not idle.is_empty():
		var source: Vector2i = idle.keys()[rng.randi_range(0, idle.size() - 1)]
		_launch(source, turn if turn != Vector2i.ZERO else Board.DIRECTIONS[ticks % 4], idle[source])
		idle.erase(source)
	turn = Vector2i.ZERO
	_restock()


func _goal(gate: Vector2i) -> void:
	combo += 1
	if side_length == Board.SIZE and stage + 1 < THRESHOLDS.size() and combo >= THRESHOLDS[stage + 1]:
		stage += 1
	var points: int = 100 * MULTIPLIERS[stage]
	if ticks * rules.step < boost_until:
		points = roundi(points * boost)
	score += points
	escaped.emit(gate, points)
