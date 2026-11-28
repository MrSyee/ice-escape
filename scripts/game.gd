extends Control

const Generator = preload("res://scripts/generator.gd")
const GOAL_MARKS := ["◆", "▲", "●", "■", "✚"]

@onready var view = %Board
@onready var restart: Button = %Restart
var rng := RandomNumberGenerator.new()
var worker := Thread.new()
var round_number := 1
var board_number := 0
var moves := 0
var minimum := 0
var start_positions := PackedInt32Array()


func _ready() -> void:
	rng.randomize()
	view.piece_pressed.connect(_select)
	view.route_pressed.connect(_move)
	restart.pressed.connect(_restart_round)
	_prepare(true)


func _prepare(new_board: bool) -> void:
	view.locked = true
	view.selected = -1
	restart.disabled = true
	%Minimum.text = "…"
	worker.start(_build.bind(new_board, view.board, view.positions.duplicate(), rng.randi()))
	set_process(true)


func _build(new_board: bool, board, positions: PackedInt32Array, seed_value: int) -> Dictionary:
	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = seed_value
	var generator := Generator.new()
	if new_board:
		var layout: Dictionary = generator.make_board(local_rng)
		board = layout.board
		positions = layout.positions
	var puzzle: Dictionary = generator.make_puzzle(board, positions, local_rng)
	return {"board": board, "positions": positions, "puzzle": puzzle, "new": new_board}


func _process(_delta: float) -> void:
	if worker.is_started() and not worker.is_alive():
		var result: Dictionary = worker.wait_to_finish()
		set_process(false)
		_open_round(result)


func _open_round(result: Dictionary) -> void:
	var puzzle: Dictionary = result.puzzle
	if result.new:
		board_number += 1
		round_number = 1
	else:
		round_number += 1
	view.board = result.board
	view.positions = result.positions
	view.goal_cell = puzzle.goal_cell
	view.goal_piece = puzzle.goal_piece
	minimum = puzzle.minimum
	start_positions = view.positions.duplicate()
	moves = 0
	%Round.text = "%d / 5" % round_number
	%Minimum.text = str(minimum)
	%Moves.text = "0"
	var target: int = view.goal_piece
	%GoalMark.text = GOAL_MARKS[target] if target >= 0 else "✳"
	%GoalMark.modulate = view.COLORS[target] if target >= 0 else Color.WHITE
	view.queue_redraw()
	if result.new:
		await view.drop_board()
	view.locked = false
	restart.disabled = false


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
	await view.animate_move(piece, route)
	view.positions[piece] = route[-1]
	moves += 1
	%Moves.text = str(moves)
	view.queue_redraw()
	if view.board.wins(view.positions, view.goal_cell, view.goal_piece):
		view.selected = -1
		await view.celebrate()
		_prepare(round_number == 5)
	else:
		view.locked = false
		restart.disabled = false


func _restart_round() -> void:
	if view.locked:
		return
	view.positions = start_positions.duplicate()
	view.selected = -1
	moves = 0
	%Moves.text = "0"
	view.queue_redraw()


func _exit_tree() -> void:
	if worker.is_started():
		worker.wait_to_finish()
