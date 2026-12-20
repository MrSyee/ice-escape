extends SceneTree

const Game = preload("res://scenes/game.tscn")
const Catalog = preload("res://scripts/map_catalog.gd")
const Solver = preload("res://scripts/solver.gd")
const FeverMaps = preload("res://scripts/fever_maps.gd")

var game
var screen
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failed += 1
		push_error(label)

func press(node: Node, button: String) -> void:
	node.get_node("%" + button).pressed.emit()

func choose(button: OptionButton, id: int) -> void:
	var index := button.get_item_index(id)
	button.select(index)
	button.item_selected.emit(index)

func cell_position(cell: int) -> Vector2:
	var view: Control = screen.ice
	var rect: Rect2 = view._board_rect()
	var center: Vector2 = view._cell_center(cell, rect.size.x / view.board.extent.x)
	return view.get_global_transform_with_canvas() * (rect.position + center)


func click_cell(cell: int) -> void:
	var event := InputEventMouseButton.new()
	event.position = cell_position(cell)
	event.button_index = MOUSE_BUTTON_LEFT
	for down in [true, false]:
		event.pressed = down
		root.push_input(event, true)


func touch_cell(cell: int) -> void:
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = root.get_stretch_transform() * cell_position(cell)
		event.window_id = root.get_window_id()
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func clear_current() -> bool:
	var r: Dictionary = screen.current
	if screen.mode == screen.Mode.NORMAL:
		var tier := mini(5, 1 + floori(screen.normal_score / 2.0))
		if tier == 5:
			check(screen.key == -1 and r.board.fixed_cells.is_empty() and r.board.mirrors.is_empty(),
				"Tier five uses a mirrorless 16x16 classic opening")
			check(r.puzzle.minimum <= 10 and not screen.ice.show_goal_candidates,
				"Tier five shows only the current goal and retains its ten-move limit")
		else:
			check(Catalog.Rank.grades[screen.key] == tier, "Sequential fever difficulty")
		check(r.positions.size() == [1, 1, 2, 3, 5][tier - 1], "Fever penguin count by tier")
		check(screen.ice.selected == 0, "Red penguin is selected on each normal board")
	var solution := Solver.new().solve(r.board, r.positions.duplicate(), r.puzzle.goal_cell, r.puzzle.goal_piece, 100000)
	if solution.status != "solved":
		check(false, "Test puzzle must have a route")
		return false
	for action: int in solution.solution:
		screen._select(action >> 2)
		await screen._move(action % 4)
	return true

func finish_pause(expected: int) -> void:
	check(screen.mode == expected and screen.get_node("%Curtain").visible, "Transition announcement")
	var remaining: int = screen.deadline - screen.pause_started
	var clock: String = screen.get_node("%Clock").text
	var pause_end: int = screen.pause_started + screen.pause_length
	click_cell(0)
	screen.update_clock(pause_end - 1)
	check(screen.mode == expected and screen.get_node("%Clock").text == clock, "Transition holds clock and input")
	screen.update_clock(pause_end)
	var restored: int = screen.deadline - pause_end
	if expected == screen.Mode.OUTRO and screen.mode == screen.Mode.NORMAL and screen.key == -1:
		check(restored >= remaining, "Classic generation does not consume the restored time")
	else:
		check(restored == remaining, "Paused milliseconds restored")


func run() -> void:
	Catalog.load_index()
	for key in Catalog.Rank.pools[3]:
		var r := FeverMaps.normal_round(key)
		var solution := Solver.new().solve(r.board, r.positions, r.puzzle.goal_cell, r.puzzle.goal_piece, 100000)
		check(r.positions.size() == 3 and solution.get("minimum", -1) == r.puzzle.minimum,
			"Three-penguin shortest route for fever board %d" % key)
		check(r.puzzle.minimum >= Catalog.minima[key], "Advanced fever route is at least as long as the practice route")
		check(not Catalog.Rank.can_solve_alone(r.board, r.positions, r.puzzle.goal_cell, 0),
			"Advanced fever board requires a helper")
		var play: PackedInt32Array = r.positions.duplicate()
		var used := 0
		for action: int in r.puzzle.solution:
			var piece := action >> 2
			var dest: int = r.board.stop(play, piece, action % 4)
			check(dest >= 0, "Certified fever move is playable")
			if dest < 0:
				break
			play[piece] = dest
			used |= 1 << piece
		check(used == 7 and r.board.wins(play, r.puzzle.goal_cell, r.puzzle.goal_piece),
			"Certified shortest route moves all three penguins")
	var reserve_dir := DirAccess.create_temp("ice-test")
	game = Game.instantiate()
	game.hard_store.directory = reserve_dir.get_current_dir()
	root.add_child(game)
	await preload("res://tests/opening.gd").enter_menu(game)
	game.view.slide_speed = 1.0
	press(game,"OriginalMode")
	press(game,"BrowseMaps")
	screen = game.map_modes
	check(is_equal_approx(screen.ice.slide_speed, 1.0), "Practice follows the chosen slide speed")
	var browser = screen.get_node("%Browser")
	check(Catalog.minima.size() == 32431 and browser.matches.size() == 29599, "Complete map inventory")
	for tier in range(1, 6):
		choose(screen.get_node("%Tier"), tier)
		check(browser.matches.size() == Catalog.Rank.pools[tier - 1].size() and not browser.matches.is_empty(), "Tier filter coverage")
		for found: int in browser.matches:
			check(Catalog.Rank.grades[found] == tier, "Tier membership")
			var r := Catalog.build(found)
			if tier <= 2:
				check(Catalog.Rank.distance(r.positions[0], r.puzzle.goal_cell) >= 3, "Distant opening")
				check(r.puzzle.minimum == Catalog.minima[found], "Catalog reflects new opening")
			var area: int = r.board.fixed_cells.size() if tier < 5 else 252
			check(area >= [1,13,25,65,161][tier - 1] and area <= [12,24,64,160,256][tier - 1], "Playable area within tier")
			if tier == 5:
				check(r.board.fixed_cells.is_empty() and r.positions.size() == 5 and r.board.mirrors.size() == 2, "Classic layout")
			var play: PackedInt32Array = r.positions.duplicate()
			for action: int in r.puzzle.solution:
				var piece := action >> 2
				var dest: int = r.board.stop(play, piece, action % 4)
				check(dest >= 0, "Playable certified move")
				play[piece] = dest
			check(r.board.wins(play, r.puzzle.goal_cell, r.puzzle.goal_piece), "Certified route reaches goal")
			if tier >= 3:
				check(not Catalog.Rank.can_solve_alone(r.board, r.positions, r.puzzle.goal_cell, r.puzzle.goal_piece), "No solo route even with detours")
		press(screen,"Open")
		await clear_current()
		check(screen.cleared, "Playable filtered tier")
		press(screen,"Leave")
	choose(screen.get_node("%Tier"), 0)
	press(screen,"Next")
	check(browser.page == 1 and not screen.get_node("%Prev").disabled, "Result pagination")
	press(screen,"Prev")
	for name in ["Span","WallFilter","Depth"]:
		var filter: OptionButton = screen.get_node("%" + name)
		var index := filter.item_count - 1
		if name in ["Span","Depth"]:
			index -= 1
		choose(filter, filter.get_item_id(index))
	check(not browser.matches.is_empty(),"Range filters produce results")
	for found: int in browser.matches:
		var p := Catalog.parts(found)
		check(p.y >= 6 and p.y <= 8 and Catalog.wall_count(p.w) <= 2 and Catalog.minima[found] <= 3, "Range filters match")
	var shape: OptionButton = screen.get_node("%Shape")
	choose(shape, 25) # Umbrella
	choose(screen.get_node("%Span"),8)
	choose(screen.get_node("%WallFilter"),3) # two walls
	choose(screen.get_node("%Depth"),6)
	var umbrella := Catalog.id(24,8,2,2)
	check(browser.matches.has(umbrella), "All four filters permit verified umbrella")
	screen.get_node("%Results").select(browser.matches.find(umbrella))
	press(screen,"Open")
	var saved_path := "user://fever-test-%d.cfg" % OS.get_process_id()
	screen.picks_file = saved_path
	screen.load_favorites()
	check(screen.get_node("%Pick").disabled, "Unranked maps cannot enter fever")
	var impossible := Catalog.id(24,8,2,3)
	var compare: OptionButton = screen.get_node("%Compare")
	choose(compare, screen.same_setup.find(impossible))
	check(screen.key == impossible and screen.get_node("%Pick").disabled, "Impossible neighbor shown without favorite")
	choose(compare, screen.same_setup.find(umbrella))
	await process_frame
	var piece_cell: int = screen.ice.positions[0]
	touch_cell(piece_cell)
	check(screen.ice.selected == 0, "Touch selects a penguin on the practice board")
	touch_cell(piece_cell)
	check(screen.ice.selected == -1, "Touching the selected penguin again deselects it")
	touch_cell(piece_cell)
	var board: RefCounted = screen.ice.board
	var water := -1
	for cell in board.extent.x:
		if not board.fixed_cells.has(cell):
			water = cell
			break
	check(water >= 0, "Umbrella top row includes water")
	if water >= 0:
		touch_cell(water)
		check(screen.ice.selected == -1 and screen.moves == 0, "Touching water outside the ice deselects without moving")
	await clear_current()
	check(screen.cleared and screen.moves == 6, "Practice map completes")
	press(screen,"Leave")
	var old_classic: int = Catalog.Rank.pools[4][0]
	screen.open_map(old_classic)
	check(screen.get_node("%Pick").disabled and screen.ice.show_goal_candidates,
		"Catalog tier five stays available for practice")
	screen.favorites[old_classic] = true
	screen._update_pick()
	check(not screen.get_node("%Pick").disabled, "Existing classic favorite can be removed")
	press(screen,"Pick")
	check(not screen.favorites.has(old_classic), "Old classic favorite removed")
	press(screen,"Leave")
	var intro: int = Catalog.Rank.pools[0][1]
	screen.open_map(intro)
	press(screen,"Pick")
	screen.load_favorites()
	check(screen.favorites.has(intro), "Ranked favorite saved")
	press(screen,"Leave")
	press(screen,"BrowserBack")
	await process_frame
	press(game,"ModeBack")
	press(game,"FeverMode")
	game.view.slide_speed = 0.3
	press(game,"FeverStart")
	check(is_equal_approx(game.map_modes.ice.slide_speed, 0.6), "Fever ignores the slow option")
	game.map_modes.closed.emit()
	await process_frame
	game.view.slide_speed = 1.0
	press(game,"FeverStart")
	screen = game.map_modes
	check(is_equal_approx(screen.ice.slide_speed, 0.6), "Fever ignores the fast option")
	screen.picks_file = saved_path
	screen.load_favorites()
	check(screen.key == Catalog.id(30,4,0) and screen.get_node("%Clock").text == "2:00", "Two-minute eight-cell opening")
	check(screen.ice.selected == 0, "Opening starts with the red penguin selected")
	await process_frame
	check(Catalog.Rank.distance(screen.ice.positions[0], screen.ice.goal_cell) == 4, "Opening spans opposite corners")
	for action: int in screen.current.puzzle.solution:
		var dest: int = screen.ice.board.stop(screen.ice.positions, 0, action)
		click_cell(dest)
		check(screen.busy, "Tapping the route slides the red penguin immediately")
		while screen.busy:
			await process_frame
	check(screen.get_node("%Gauge").max_value == 7 and screen.get_node("%Status").text.contains("/ 7"), "Seven-point gauge")
	check(screen.key == intro and screen.charge == 3, "Exact favorite enters fever rotation")
	for activation in range(1,4):
		while screen.mode == screen.Mode.NORMAL and screen.normal_score < 20:
			if not await clear_current():
				break
		finish_pause(screen.Mode.INTRO)
		if screen.mode != screen.Mode.BURST:
			check(false,"Gauge must trigger burst")
			quit(1)
			return
		check(screen.burst_end - (screen.pause_started + screen.pause_length) == 6000, "Six-second burst")
		check(is_equal_approx(screen.ice.slide_speed, 0.6), "The burst also runs at normal speed")
		check(screen.activations == activation and screen.charge == 0,"Burst count")
		await process_frame
		var wave_taps: int = [7, 6, 8][activation - 1]
		for i in wave_taps:
			var scored: int = screen.bonus_score
			var direction: int = [1, 3, 0, 2][floori(scored / 5.0) % 4]
			var piece := scored % 5
			var route: PackedInt32Array = screen.ice.board.trace(screen.ice.positions, piece, direction)
			check(screen.ice.positions.size() == 5 and screen.ice.positions.count(-1) == piece,
				"Five lanes, with cleared progress carried across activations")
			check(screen.ice.goal_piece == piece and screen.ice.board.targets.size() == 5
				and route.size() == 7 and route[-1] == screen.ice.goal_cell,
				"Five penguins per direction, in right-left-up-down order")
			if i == 0:
				touch_cell(0)
			else:
				click_cell(0)
			check(screen.busy and screen.ice.moving_piece == piece, "One board tap starts one penguin")
			while screen.busy:
				await process_frame
			await process_frame
			check(screen.bonus_score == scored + 1 and screen.ice.moving_piece == -1,
				"The next penguin stays until another tap")
		check(screen.burst_clears == wave_taps, "Each tap earns one bonus point")
		screen.burst_end = Time.get_ticks_msec()
		screen.update_clock(Time.get_ticks_msec())
		finish_pause(screen.Mode.OUTRO)
		check(screen.mode == screen.Mode.NORMAL, "Burst returns to normal")
	for i in 6:
		await clear_current()
	check(screen.activations == 3 and screen.charge == 0, "Maximum three activations")
	game.rng.seed = 3845
	var seed_value: int = game.rng.randi()
	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = seed_value
	var classic: Dictionary = game.Generator.new().make_opening(local_rng, game.Generator.Rules.BASIC)
	game.rng.seed = 3845
	screen._next_normal()
	check(screen.ice.board.walls == classic.board.walls and screen.ice.positions == classic.positions
		and screen.current.puzzle == classic.puzzle, "Fever tier five retains the original opening range")
	var opening: Dictionary = screen.current
	press(screen,"Reset")
	check(screen.ice.board == opening.board and screen.ice.positions == opening.positions,
		"Reset keeps the generated classic opening")
	# Expire an in-flight winning move before its tween arrives.
	screen._load_board(Catalog.id(30,4,0),Catalog.Courses.build(0))
	screen._select(0)
	screen._move(1)
	var scored: int = screen.normal_score
	screen.update_clock(screen.deadline)
	while screen.busy:
		await process_frame
	check(screen.mode == screen.Mode.FINISHED and screen.normal_score == scored,"Deadline prevents late points")
	press(screen,"Replay")
	check(is_equal_approx(screen.ice.slide_speed, 0.6), "Replay keeps normal speed")
	check(screen.normal_score == 0 and screen.bonus_score == 0 and screen.activations == 0,"Fresh replay")
	# The first board also has a three-slide detour. Two extra slides earn one point.
	var detour: PackedInt32Array = screen.current.puzzle.solution.duplicate()
	var first := detour[0]
	detour.insert(0, (first + 2) % 4)
	detour.insert(0, first)
	for dir in detour:
		screen._select(0)
		await screen._move(dir)
	check(screen.charge == 1, "Longer clear still scores")
	screen._start_burst()
	finish_pause(screen.Mode.INTRO)
	await process_frame
	click_cell(0)
	click_cell(0)
	click_cell(0)
	check(screen.busy and screen.ice.moving_piece == 0, "Rapid taps start only the first penguin")
	while screen.busy:
		await process_frame
	screen.update_clock(Time.get_ticks_msec() + 650)
	await process_frame
	check(not screen.busy and screen.bonus_score == 1, "No deferred launch after rapid taps")
	touch_cell(0)
	check(screen.busy and screen.ice.moving_piece == 1, "A fresh touch starts the second penguin immediately")
	while screen.busy:
		await process_frame
	check(screen.bonus_score == 2, "Fresh touch scores once")
	click_cell(0)
	screen.burst_end = Time.get_ticks_msec()
	while screen.busy:
		await process_frame
	finish_pause(screen.Mode.OUTRO)
	check(screen.mode == screen.Mode.NORMAL and screen.bonus_score == 2, "No score for a late arrival")
	screen._start_burst()
	finish_pause(screen.Mode.INTRO)
	screen.deadline = Time.get_ticks_msec()
	screen.update_clock(screen.deadline)
	finish_pause(screen.Mode.OUTRO)
	check(screen.mode == screen.Mode.FINISHED and screen.get_node("%Clock").text == "0:00", "Session ends after final burst outro")
	screen.closed.emit()
	await process_frame
	press(game, "ChainPuzzle")
	screen = game.map_modes
	for round_index in 3:
		if not await clear_current():
			break
	finish_pause(screen.Mode.INTRO)
	var trial = screen.trial
	check(trial.visible and trial.started and trial.score == 300, "Puzzle points carry into the chain")
	check(not trial.get_node("Footer/Levels").visible, "No preset switches in a race")
	screen.update_clock(screen.burst_started + 8000)
	check(not trial.visible and screen.bonus_score == trial.chain.score and screen.bonus_score > 0, "Bank all fish")
	finish_pause(screen.Mode.OUTRO)
	check(screen.mode == screen.Mode.NORMAL and screen._points() == 300 + trial.chain.score, "Next puzzle keeps points")
	screen._start_burst()
	screen.deadline = screen.pause_started + 900
	finish_pause(screen.Mode.INTRO)
	check(trial.remaining == 0.9 and trial.chain.rules.seconds == 12, "Second burst capped by race clock")
	screen.update_clock(screen.deadline)
	finish_pause(screen.Mode.OUTRO)
	check(screen.mode == screen.Mode.FINISHED, "Chain ends with race")
	press(screen, "Replay")
	check(screen._points() == 0 and screen.activations == 0, "Chain replay")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(saved_path))
	print("Map browser and fever checks: %d failures" % failed)
	quit(1 if failed else 0)
