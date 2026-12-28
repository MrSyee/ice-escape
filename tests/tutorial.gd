extends SceneTree

var game
var tutorial


func _initialize() -> void:
	run.call_deferred()


func tap(point: Vector2) -> void:
	for down in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.pressed = down
		touch.position = root.get_screen_transform() * point
		Input.parse_input_event(touch)
		Input.flush_buffered_events()


func press(control: Control) -> void:
	tap(control.get_global_rect().get_center())


func cell(index: int) -> void:
	var ice = tutorial.ice
	var rect: Rect2 = ice._board_rect()
	tap(ice.global_position + rect.position + ice._cell_center(index, rect.size.x / 6))


func run() -> void:
	game = load("res://scenes/game.tscn").instantiate()
	game.progress_path = "user://tutorial-test-%d.cfg" % Time.get_ticks_usec()
	root.add_child(game)
	game.get_node("%Opening").in_menu = true
	game._open_main_menu()
	await create_timer(0.4).timeout
	var entry: Control
	if game.dev_build:
		press(game.get_node("%DeveloperMode"))
		await create_timer(0.4).timeout
		entry = game.get_node("%TutorialButton")
		press(entry)
		await process_frame
		press(game.tutorial.get_node("Skip"))
		await process_frame
		assert(game.tutorial == null and entry.is_visible_in_tree())
	else:
		current_scene = game
		assert(not game.get_node("%ReplayTutorial").is_visible_in_tree())
		entry = game.get_node("%AdventureMode")
	press(entry)
	tutorial = game.tutorial
	await create_timer(1.7).timeout
	assert(tutorial.ice.locked and tutorial.ice.positions[0] == 65)
	cell(65)
	assert(tutorial.ice.selected == -1)
	press(tutorial.get_node("%Confirm"))
	cell(65)
	cell(64)
	assert(not tutorial.ice.locked and tutorial.ice.selected == 0)
	cell(67)
	await create_timer(1.4).timeout
	assert(tutorial.lesson == 1 and tutorial.ice.positions[0] == 69)
	press(tutorial.get_node("%Confirm"))
	cell(69)
	cell(64)
	await create_timer(0.6).timeout
	assert(tutorial.ice.positions[0] == 64)
	press(tutorial.get_node("Actions/Undo"))
	assert(tutorial.ice.positions[0] == 69)
	await create_timer(10.2).timeout
	assert("힌트" in tutorial.get_node("%Message").text)
	press(tutorial.get_node("Actions/Hint"))
	await create_timer(0.6).timeout
	assert(tutorial.ice.positions[0] in [5, 64])
	cell(0)
	await create_timer(1.4).timeout
	assert(tutorial.lesson == 2 and tutorial.ice.positions[0] == 0)
	press(tutorial.get_node("%Confirm"))
	var ice = tutorial.ice
	assert(ice.goal_cell == 18 and ice.board.walls[18] & 3 == 3)
	assert(ice.positions == PackedInt32Array([0, 81]))
	var solo = tutorial.Solver.new().solve(ice.board, PackedInt32Array([0]), 18, 0)
	assert(solo.status == "no_solution_within_limit")
	cell(0)
	cell(80)
	assert(not ice.locked)
	cell(81)
	cell(83)
	await create_timer(0.6).timeout
	assert(ice.positions == PackedInt32Array([0, 83]))
	press(tutorial.get_node("Actions/Undo"))
	assert(ice.positions == PackedInt32Array([0, 81]))
	press(tutorial.get_node("Actions/Hint"))
	await create_timer(0.6).timeout
	assert(ice.positions == PackedInt32Array([0, 83]))
	cell(0)
	for target in [80, 82, 18]:
		cell(target)
		await create_timer(0.6).timeout
		assert(ice.positions[0] == target)
	await create_timer(0.8).timeout
	assert(tutorial.lesson == 3 and ice.positions == PackedInt32Array([18, 83]))
	press(tutorial.get_node("%Confirm"))
	cell(83)
	cell(80)
	await create_timer(0.6).timeout
	assert(ice.positions == PackedInt32Array([18, 80]))
	cell(18)
	for target in [82, 83, 51]:
		cell(target)
		await create_timer(0.6).timeout
		assert(tutorial.ice.positions[0] == target)
	await create_timer(0.8).timeout
	assert(tutorial.lesson == 4)
	var save: String = game.progress_path
	if game.dev_build:
		press(tutorial.get_node("%Confirm"))
		await process_frame
		assert(game.tutorial == null and entry.is_visible_in_tree())
		assert(not FileAccess.file_exists(save))
	else:
		assert(tutorial.get_node("%Confirm").text == "모험 시작")
		press(tutorial.get_node("%Confirm"))
		await scene_changed
		assert(current_scene.stage == 0 and current_scene.part == 0)
		var config := ConfigFile.new()
		assert(config.load(save) == OK and config.get_value("home", "tutorial_seen"))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save))
	print("Tutorial touch flow passed")
	quit()
