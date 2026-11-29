extends Control

const Generator = preload("res://scripts/generator.gd")
const Solver = preload("res://scripts/solver.gd")
const GOAL_MARKS := ["◆", "▲", "●", "■", "✚"]

@onready var view = %Board
@onready var restart: Button = %Restart
@onready var hint: Button = %Hint
@onready var undo: Button = %Undo
@onready var clear_result: Control = %ClearResult
@onready var clear_panel: PanelContainer = %ClearPanel
@onready var retry: Button = %Retry
@onready var next_round: Button = %NextRound
var clear_tween: Tween
var move_history: Array[PackedInt32Array] = []
var initial_solution := PackedInt32Array()
var remaining_solution := PackedInt32Array()
var hint_cancel: Semaphore
var hint_solver := Solver.new()
var rng := RandomNumberGenerator.new()
var worker := Thread.new()
var round_number := 1
var board_number := 0
var moves := 0
var minimum := 0
var used_targets := PackedInt32Array()
var start_positions := PackedInt32Array()


func _ready() -> void:
	rng.randomize()
	view.piece_pressed.connect(_select)
	view.route_pressed.connect(_move)
	hint.pressed.connect(_hint_pressed)
	restart.pressed.connect(_restart_round)
	undo.pressed.connect(_undo_move)
	retry.pressed.connect(_retry_cleared_round)
	next_round.pressed.connect(_advance_round)
	clear_panel.resized.connect(func() -> void: clear_panel.pivot_offset = clear_panel.size * 0.5)
	_prepare(true)


func _prepare(new_board: bool) -> void:
	view.locked = true
	view.selected = -1
	restart.disabled = true
	undo.disabled = true
	hint.disabled = true
	worker.start(_build.bind(new_board, view.board, view.positions.duplicate(), rng.randi(),
			PackedInt32Array() if new_board else used_targets.duplicate()))
	set_process(true)


func _build(new_board: bool, board, positions: PackedInt32Array, seed_value: int,
		excluded: PackedInt32Array) -> Dictionary:
	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = seed_value
	var generator := Generator.new()
	var puzzle: Dictionary
	if new_board:
		while puzzle.is_empty():
			var layout: Dictionary = generator.make_board(local_rng)
			board = layout.board
			positions = layout.positions
			puzzle = generator.make_puzzle(board, positions, local_rng)
	else:
		for budget in [2400, 24000]:
			puzzle = generator.make_puzzle(board, positions, local_rng, budget, excluded)
			if not puzzle.is_empty():
				break
	return {"board": board, "positions": positions, "puzzle": puzzle, "new": new_board}


func _process(_delta: float) -> void:
	if worker.is_started() and not worker.is_alive():
		var result: Dictionary = worker.wait_to_finish()
		set_process(false)
		if hint_cancel != null:
			var cancelled := hint.disabled
			hint_cancel = null
			view.locked = false
			restart.disabled = false
			undo.disabled = move_history.is_empty()
			hint.disabled = false
			hint.text = "힌트"
			if cancelled:
				return
			if result.status == "solved":
				remaining_solution = result.solution
				_play_hint()
			elif result.status != "cancelled":
				hint.text = "경로 없음"
		else:
			_open_round(result)


func _open_round(result: Dictionary) -> void:
	var puzzle: Dictionary = result.puzzle
	if puzzle.is_empty():
		# Keep the board and the just-played round available for another approach.
		view.locked = false
		restart.disabled = false
		hint.disabled = false
		_undo_move()
		view.start_goal_beacon()
		%NoNextGoal.popup_centered()
		return
	if result.new:
		used_targets.clear()
		board_number += 1
		round_number = 1
	else:
		round_number += 1
	view.board = result.board
	view.positions = result.positions
	used_targets.append(puzzle.goal_cell)
	view.goal_cell = puzzle.goal_cell
	view.goal_piece = puzzle.goal_piece
	minimum = puzzle.minimum
	initial_solution = puzzle.solution.duplicate()
	remaining_solution = initial_solution.duplicate()
	hint.text = "힌트"
	move_history.clear()
	undo.disabled = true
	start_positions = view.positions.duplicate()
	moves = 0
	%Round.text = "%d / 5" % round_number
	%Moves.text = "0"
	var target: int = view.goal_piece
	%GoalMark.text = GOAL_MARKS[target] if target >= 0 else "✳"
	%GoalMark.modulate = view.COLORS[target] if target >= 0 else Color.WHITE
	view.queue_redraw()
	if result.new:
		await view.drop_board()
	view.start_goal_beacon()
	view.locked = false
	restart.disabled = false
	hint.disabled = false


func _hint_pressed() -> void:
	if hint_cancel != null:
		hint_cancel.post()
		hint.disabled = true
		return
	if view.locked:
		return
	if not remaining_solution.is_empty():
		_play_hint()
		return
	view.locked = true
	restart.disabled = true
	undo.disabled = true
	hint.text = "취소"
	hint_cancel = Semaphore.new()
	worker.start(hint_solver.solve.bind(view.board, view.positions.duplicate(), view.goal_cell,
			view.goal_piece, 2400, hint_cancel))
	set_process(true)


func _play_hint() -> void:
	if remaining_solution.is_empty():
		return
	var action := remaining_solution[0]
	_select(action >> 2)
	_move(action % 4)


func _select(piece: int) -> void:
	if not view.locked:
		view.selected = piece
		view.queue_redraw()


func _move(direction: int) -> void:
	if view.locked or view.selected < 0:
		return
	var piece: int = view.selected
	var route: PackedInt32Array = view.board.trace(view.positions, piece, direction)
	if route.is_empty():
		return
	view.locked = true
	restart.disabled = true
	undo.disabled = true
	hint.disabled = true
	var action := piece * 4 + direction
	if not remaining_solution.is_empty() and remaining_solution[0] == action:
		remaining_solution = remaining_solution.slice(1)
	else:
		remaining_solution.clear()
	hint.text = "힌트"
	await view.animate_move(piece, route)
	move_history.append(view.positions.duplicate())
	view.positions[piece] = route[-1]
	moves += 1
	%Moves.text = str(moves)
	view.queue_redraw()
	if view.board.wins(view.positions, view.goal_cell, view.goal_piece):
		view.selected = -1
		await view.celebrate()
		_show_clear_result()
	else:
		view.locked = false
		restart.disabled = false
		hint.disabled = false
		undo.disabled = false


func _show_clear_result() -> void:
	var stars := 1
	if moves <= minimum:
		stars = 3
	elif moves <= minimum + 5:
		stars = 2
	%ClearCounts.text = "클리어 횟수: %d\n최소 클리어 횟수: %d" % [moves, minimum]
	clear_result.self_modulate.a = 0.0
	clear_panel.modulate.a = 0.0
	clear_result.show()
	next_round.grab_focus()
	clear_tween = create_tween().set_parallel()
	clear_tween.tween_property(clear_result, "self_modulate:a", 1.0, 0.22)
	clear_tween.tween_property(clear_panel, "modulate:a", 1.0, 0.18)
	clear_tween.tween_property(clear_panel, "scale", Vector2.ONE, 0.28) \
			.from(Vector2.ONE * 0.92).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var star_slots: Array[Node] = %Stars.get_children()
	for i in star_slots.size():
		var star := star_slots[i] as Label
		var earned := i < stars
		star.text = "★" if earned else "☆"
		star.modulate.a = 0.0 if earned else 0.48
		star.scale = Vector2.ONE
		if earned:
			star.pivot_offset = star.size * 0.5
			var delay := 0.14 + i * 0.12
			clear_tween.tween_property(star, "modulate:a", 1.0, 0.12).set_delay(delay)
			clear_tween.tween_property(star, "scale", Vector2.ONE, 0.30).set_delay(delay) \
					.from(Vector2.ONE * 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _hide_clear_result() -> void:
	clear_tween.kill()
	clear_result.hide()


func _retry_cleared_round() -> void:
	_hide_clear_result()
	view.locked = false
	restart.disabled = false
	hint.disabled = false
	_restart_round()
	view.start_goal_beacon()


func _advance_round() -> void:
	_hide_clear_result()
	_prepare(round_number == 5)


func _undo_move() -> void:
	if view.locked or move_history.is_empty():
		return
	view.positions = move_history.pop_back()
	view.selected = -1
	moves = move_history.size()
	%Moves.text = str(moves)
	remaining_solution = initial_solution.duplicate() if moves == 0 else PackedInt32Array()
	hint.text = "힌트"
	undo.disabled = move_history.is_empty()
	view.queue_redraw()


func _restart_round() -> void:
	if view.locked:
		return
	move_history.clear()
	undo.disabled = true
	view.positions = start_positions.duplicate()
	remaining_solution = initial_solution.duplicate()
	hint.text = "힌트"
	view.selected = -1
	moves = 0
	%Moves.text = "0"
	view.queue_redraw()


func _exit_tree() -> void:
	if hint_cancel != null:
		hint_cancel.post()
	if worker.is_started():
		worker.wait_to_finish()
