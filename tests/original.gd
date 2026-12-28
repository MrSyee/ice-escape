extends SceneTree

const Game := preload("res://scenes/game.tscn")
const Atlas := preload("res://scripts/shape_atlas.gd")
const SPANS := [6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
const BASIC_ROUNDS := 12
var game
var failures := 0
var clears := 0
var slides := 0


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


func choose(name: String, index: int) -> void:
	var options: OptionButton = game.get_node("%" + name)
	options.select(index)
	options.item_selected.emit(index)


func play_course(course: int, size_index: int, count: int) -> bool:
	press("OriginalMode")
	choose("Course", game.get_node("%Course").get_item_index(course))
	if course >= 2 and course < 2 + Atlas.SHAPES.size():
		choose("CourseSize", size_index)
	press("PlayCourse")
	for index in count:
		if not await settled():
			return false
		var location := "course=%d span=%d round=%d" % [course, SPANS[size_index], index + 1]
		check(game.round_number == index + 1, "Unexpected round number " + location)
		if course == 1 and index < 4:
			check(game.minimum <= 2 and game.minimum > 0, "Opening depth " + location)
		if course >= 2 and course < 2 + Atlas.SHAPES.size():
			check(maxi(game.view.board.extent.x, game.view.board.extent.y) == SPANS[size_index], "Wrong size " + location)
		if game.original_tier in [2, 3, 4]:
			var walls: int = game.view.board.walls[game.view.goal_cell]
			check(walls in [3,6,12,9] and game.minimum >= 3, "Expected interior corner puzzle " + location)
		if course >= game.OriginalRounds.FIRST_TIER_COURSE:
			check(game.original_tier == course - game.OriginalRounds.FIRST_TIER_COURSE + 1, "Wrong tier " + location)
		elif course >= 2 + Atlas.SHAPES.size():
			var pick: Vector4i = game.OriginalRounds.WallTrials.PICKS[index]
			var base := Atlas.build(pick.x, 8, pick.y)
			check(game.view.positions == base.positions and game.view.goal_cell == base.puzzle.goal_cell,
					"Wall comparison changed starting conditions " + location)
			var with_wall := course == 2 + Atlas.SHAPES.size()
			if with_wall:
				base.board.add_wall(pick.z, pick.w)
			check(game.view.board.walls == base.board.walls, "Wrong wall condition " + location)
		for action in game.initial_solution:
			var piece: int = action >> 2
			var start: int = game.view.positions[piece]
			var dest: int = game.view.board.stop(game.view.positions, piece, action % 4)
			var on_ice: bool = (dest >= 0 and dest not in game.view.board.CENTER) if game.view.board.fixed_cells.is_empty() else game.view.board.fixed_cells.has(dest)
			check(on_ice, "Solution left ice " + location)
			if game.view.selected != piece:
				click_cell(start)
			click_cell(dest)
			if not await settled():
				return false
			check(game.view.positions[piece] == dest, "Click failed to move piece " + location)
			slides += 1
		check(game.clear_result.visible, "Expected clear dialog " + location)
		if not game.clear_result.visible:
			return false
		clears += 1
		press("NextRound")
	check(game.get_node("%MainMenu").visible, "Final round did not return to menu")
	return failures == 0


func compare_sizes() -> bool:
	press("DeveloperMode")
	var row: Control = game.get_node("%SizeComparison")
	check(row.is_visible_in_tree(), "Developer size selector")
	for start in [12, 14, 16]:
		row.get_node("Size%d" % start).pressed.emit()
		for index in 3:
			if not await settled():
				return false
			var side: int = 12 + (start - 12 + index * 2) % 6
			var board = game.view.board
			check(board.extent == Vector2i(side, side), "Comparison size %d" % side)
			var dividers := Vector4i.ZERO
			for i in side:
				check((board.walls[i * 16 + side - 1] & 2) != 0, "Right edge")
				check((board.walls[(side - 1) * 16 + i] & 4) != 0, "Bottom edge")
				if i > 0:
					dividers.x += int(bool(board.walls[i] & 8))
					dividers.y += int(bool(board.walls[(side - 1) * 16 + i] & 8))
					dividers.z += int(bool(board.walls[i * 16] & 1))
					dividers.w += int(bool(board.walls[i * 16 + side - 1] & 1))
			check(dividers == Vector4i(2, 2, 2, 2), "Two dividers per edge")
			check(game.initial_solution == PackedInt32Array([0, 1, 0]), "Same three slides")
			click_cell(game.view.positions[0])
			for direction in [0, 1, 0]:
				click_cell(board.stop(game.view.positions, 0, direction))
				if not await settled():
					return false
			check(game.clear_result.visible, "Comparison cleared")
			if not game.clear_result.visible:
				return false
			press("NextRound")
		check(row.is_visible_in_tree(), "Return to size selector")
	press("ModeBack")
	return failures == 0


func swipe_button(piece: int, delta: Vector2) -> void:
	var button: Button = game.piece_bar.get_child(piece)
	var start := button.get_global_transform_with_canvas() * (button.size * 0.5)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = start if down else start + delta
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)
		check(game.arrow_button == (button if down else null), "Arrows follow button press and release")


func check_piece_bar() -> void:
	root.size = Vector2i(480, 1040)
	game._create_piece_bar()
	game._layout_game()
	press("DeveloperMode")
	game.get_node("%SizeComparison/Size12").pressed.emit()
	if not await settled():
		return
	await process_frame
	check(game.swipe_demo != null and game.moves == 0, "Swipe demo starts without moving")
	swipe_button(1, Vector2(4, 2))
	check(game.view.selected == 1 and game.moves == 0, "Short tap selects without moving")
	swipe_button(1, Vector2.ZERO)
	check(game.view.selected == 1 and game.piece_bar.get_child(1).button_pressed, "Repeat tap keeps selection")
	check(game.swipe_demo == null, "Touch interrupts swipe demo")
	game._show_swipe_demo()
	check(game.swipe_demo == null, "Demo only plays once")
	var start: PackedInt32Array = game.view.positions.duplicate()
	for direction in 4:
		var destination: int = game.view.board.stop(start, 0, direction)
		swipe_button(0, game.view.DIRS[direction] * 60)
		if not await settled():
			return
		check(game.moves == 1 and game.view.positions[0] == destination, "Swipe direction %d" % direction)
		swipe_button(0, game.view.DIRS[direction] * 25)
		check(game.moves == 1 and not game.view.locked, "Blocked swipe stays put")
		game._undo_move()
		check(game.view.positions == start, "Undo swipe")


func run() -> void:
	var begin := Time.get_ticks_msec()
	var reserve_dir := DirAccess.create_temp("ice-test")
	game = Game.instantiate()
	game.hard_store.directory = reserve_dir.get_current_dir()
	game.settings_path = reserve_dir.get_current_dir().path_join("options.cfg")
	root.add_child(game)
	await preload("res://tests/opening.gd").enter_menu(game)
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "pace":
		var size_index := SPANS.find(int(args[1]))
		if size_index < 0:
			push_error("Expected a longest side between 6 and 16")
			quit(1)
			return
		await process_frame
		begin = Time.get_ticks_msec()
		var count: int = game.OriginalRounds.course_length(22, SPANS[size_index])
		if count == 0:
			print("No ranked maps for this size")
			quit()
			return
		var passed := await play_course(22, size_index, count) # Dumbbell, fixed shape set.
		print("Dumbbell span=%s: %d rounds, %d moves, %.3f seconds" %
				[args[1], clears, slides, (Time.get_ticks_msec() - begin) / 1000.0])
		quit(0 if passed else 1)
		return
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
	if not await compare_sizes():
		quit(1)
		return
	if not await play_course(0, 0, 8) or not await play_course(1, 0, BASIC_ROUNDS):
		quit(1)
		return
	if "exhaustive" in OS.get_cmdline_user_args():
		for shape in Atlas.SHAPES.size():
			for size_index in SPANS.size():
				var count: int = game.OriginalRounds.course_length(shape + 2, SPANS[size_index])
				if count > 0 and not await play_course(shape + 2, size_index, count):
					quit(1)
					return
	else:
		if not await play_course(2, 0, game.OriginalRounds.course_length(2, 6)):
			quit(1)
			return
	for tier in 5:
		var course: int = game.OriginalRounds.FIRST_TIER_COURSE + tier
		if not await play_course(course, 0, game.OriginalRounds.course_length(course, 0)):
			quit(1)
			return
	for course in [2 + Atlas.SHAPES.size(), 3 + Atlas.SHAPES.size()]:
		if not await play_course(course, 0, 10):
			quit(1)
			return
	press("ClassicMode")
	press("Continue")
	check(game.view.board == classic_board and game.view.positions == classic_positions, "Classic session restored")
	press("Menu")
	press("Leave")
	await check_piece_bar()
	print("Original UI: %d rounds cleared, %d moves, %d failures in %.2f s" %
			[clears, slides, failures, (Time.get_ticks_msec() - begin) / 1000.0])
	quit(1 if failures else 0)
