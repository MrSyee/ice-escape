extends SceneTree

const Game := preload("res://scenes/game.tscn")
const Rounds := preload("res://scripts/original_rounds.gd")
const EXPECTED := [1, 2, 2, 2, 2, 1, 2, 2, 3, 4, 4, 5]
var game
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func settled() -> bool:
	var deadline := Time.get_ticks_msec() + 15000
	while game.view.locked and not game.clear_result.visible:
		if Time.get_ticks_msec() >= deadline:
			check(false, "Timed out waiting for input or round result")
			return false
		await process_frame
	return true


func press(name: String) -> void:
	game.get_node("%" + name).pressed.emit()


func click_cell(cell: int) -> void:
	var view: Control = game.view
	var area: Rect2 = view._board_rect()
	var center: Vector2 = view._cell_center(cell, area.size.x / view.board.extent.x)
	var event := InputEventMouseButton.new()
	event.position = view.get_global_transform_with_canvas() * (area.position + center)
	event.button_index = MOUSE_BUTTON_LEFT
	for down in [true, false]:
		event.pressed = down
		root.push_input(event, true)


func run() -> void:
	game = Game.instantiate()
	root.add_child(game)
	press("FeverMode")
	check(game.get_node("%FeverInfo").is_visible_in_tree(), "Fever entry")
	press("ModeBack")
	press("ClassicMode")
	press("Start")
	if not await settled():
		quit(1)
		return
	var classic_board = game.view.board
	var classic_positions: PackedInt32Array = game.view.positions.duplicate()
	press("Menu")
	press("Leave")
	press("OriginalMode")
	for index in Rounds.ROUNDS.size():
		if not await settled():
			break
		check(game.round_number == index + 1 and game.minimum == EXPECTED[index], "Fixed puzzle %d" % index)
		for action in game.initial_solution:
			var piece: int = action >> 2
			var start: int = game.view.positions[piece]
			var dest: int = game.view.board.stop(game.view.positions, piece, action % 4)
			check(game.view.board.fixed_cells.has(dest), "Solution stays on ice")
			click_cell(start)
			click_cell(dest)
			if not await settled():
				quit(1)
				return
		check(game.clear_result.visible, "Round cleared by clicking the board")
		if not game.clear_result.visible:
			break
		press("NextRound")
	check(game.get_node("%MainMenu").visible, "Final round returns to menu")
	press("ClassicMode")
	press("Continue")
	check(game.view.board == classic_board and game.view.positions == classic_positions, "Classic session restored")
	print("Original round checks finished with %d failures" % failures)
	quit(1 if failures else 0)
