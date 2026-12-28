extends "res://tests/rounds.gd"

# The board from the reported four-move puzzle, indexed in reading order.
static func reported_board() -> Dictionary:
	var board := Board.new()
	for cell in [22, 26, 33, 52, 56, 70, 75, 77, 153, 163, 170, 176, 178, 200, 206, 211]:
		board.add_wall(cell, 1)
	for cell in [10, 18, 37, 41, 44, 51, 54, 60, 142, 153, 162, 177, 185, 190, 212, 214]:
		board.add_wall(cell, 2)
	# Also supply fixed corner targets for the round that follows this legacy puzzle.
	board.targets.assign({26: 2, 34: 0, 53: 1, 57: 3, 76: -1})
	board.mirrors.assign({43: 2, 97: 2, 99: 0, 109: 4, 148: 7, 157: 7, 166: 5, 204: 1})
	var positions := PackedInt32Array([122, 147, 255, 96, 153])
	var puzzle := Solver.new().solve(board, positions, 128, 1)
	puzzle.goal_cell = 128
	puzzle.goal_piece = 1
	return {"new": true, "board": board, "positions": positions, "puzzle": puzzle}


func run() -> void:
	root.size = Vector2i(480, 800)
	var reserve_dir := DirAccess.create_temp("ice-test")
	game = Game.instantiate()
	game.hard_store.directory = reserve_dir.get_current_dir()
	root.add_child(game)
	await preload("res://tests/opening.gd").enter_menu(game)
	game.get_node("%Start").pressed.emit()
	view = game.view
	if not await idle():
		finish()
		return
	var layout := reported_board()
	check(layout.puzzle.minimum == 4, "reported position requires four slides")
	var direct: PackedInt32Array = layout.positions.duplicate()
	direct[1] = layout.board.stop(direct, 1, 3)
	check(direct[1] == 144 and layout.board.stop(direct, 1, 0) == 112, "two slides overshoot exit 128")
	var landings: Array[float] = []
	view.penguin_landed.connect(func(): landings.append(view.landing_time))
	var cue: Label = game.get_node("%StartCue")
	game._open_round(layout)
	await cue.visibility_changed
	check(view.locked and cue.text == "Ready", "ready waits for landing and keeps input locked")
	check(landings.size() == layout.positions.size(), "one sound per penguin landing")
	for i in landings.size():
		var contact: float = view.fall_seconds + i * view.LANDING_INTERVAL
		check(absf(landings[i] - contact) < 0.05, "sound coincides with contact")
	await create_timer(0.63).timeout
	check(view.locked and cue.text == "Ready", "ready holds before the whistle")
	await create_timer(0.35).timeout
	check(view.locked and cue.visible and cue.text == "Start!", "start keeps input locked")
	await create_timer(0.32).timeout
	check(view.locked and cue.visible, "start stays visible through the whistle")
	await idle()
	check(not cue.visible and not view.locked, "input opens after start fades")
	check(game.undo.disabled, "empty history disables undo")
	if not await move(0, 1):
		finish()
		return
	check(game.remaining_solution.is_empty(), "manual detour invalidates plan")
	var detour: PackedInt32Array = view.positions.duplicate()
	var exact := Solver.new().solve(view.board, view.positions, 128, 1, 100000)
	click_at(game.hint.get_global_rect().get_center())
	click_at(game.hint.get_global_rect().get_center())
	await idle()
	check(game.moves == 1, "cancelled search leaves positions alone")
	click_at(game.hint.get_global_rect().get_center())
	await idle()
	var after := Solver.new().solve(view.board, view.positions, 128, 1, 100000)
	check(game.moves == 2 and after.minimum == exact.minimum - 1, "hint after detour is optimal from current state")
	click_at(game.undo.get_global_rect().get_center())
	check(view.positions == detour and game.moves == 1 and game.get_node("%Moves").text == "1", "undo hint restores manual endpoint and counter")
	click_at(game.undo.get_global_rect().get_center())
	check(view.positions == game.start_positions and game.moves == 0 and game.undo.disabled, "undo manual move restores start")
	click_at(game.hint.get_global_rect().get_center())
	check(game.undo.disabled, "undo is locked during animation")
	click_at(game.undo.get_global_rect().get_center())
	await idle()
	check(game.moves == 1 and game.remaining_solution.size() == 3, "hint after undo uses restored position")
	click_at(game.restart.get_global_rect().get_center())
	check(game.undo.disabled and game.move_history.is_empty(), "restart clears undo history")
	for step in 4:
		click_at(game.hint.get_global_rect().get_center())
		if step == 0:
			click_at(game.hint.get_global_rect().get_center())
		await idle(true)
		if step < 3:
			check(game.moves == step + 1 and game.round_number == 1, "one hint advances one move")
	check(game.clear_result.visible and game.moves == 4, "four hints clear reported puzzle")
	click_at(game.next_round.get_global_rect().get_center())
	await idle()
	check(game.round_number == 2, "next advances after hint clear")
	check(game.undo.disabled and game.move_history.is_empty(), "round boundary clears undo history")
	finish()
