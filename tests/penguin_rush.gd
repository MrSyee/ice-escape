extends SceneTree

const Board := preload("res://scripts/rush_board.gd")
const Game := preload("res://scenes/game.tscn")
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failed += 1
		push_error(label)


func run() -> void:
	var board := Board.new()
	board.gates.append(Vector2i(3, -1))
	board.mirrors[Vector2i(3, 4)] = -1
	board.penguins.assign({Vector2i(0, 4): 0, Vector2i(2, 4): 1, Vector2i(3, 1): 2})
	var result := board.slide(board.routes(Vector2i(0, 4), Vector2i.RIGHT))
	check(result.count == 3 and board.penguins.is_empty(), "Reflected chain exits together")
	board.penguins[Vector2i(0, 2)] = 1
	board.penguins[Vector2i(2, 2)] = 2
	board.walls[Vector2i(5, 2)] = 2
	board.slide(board.routes(Vector2i(0, 2), Vector2i.RIGHT))
	check(board.penguins.get(Vector2i(3, 2)) == 1 and board.penguins.get(Vector2i(4, 2)) == 2,
		"Blocked chain packs in order")
	board.slide(board.routes(Vector2i(3, 2), Vector2i.RIGHT))
	check(board.walls.is_empty(), "Second hit breaks fragile wall")
	for level in Board.TIERS.size():
		for index in 250:
			board.rng.seed = index
			board.generate(level)
			var biggest := 0
			for cell: Vector2i in board.penguins:
				for direction: Vector2i in Board.DIRECTIONS:
					var route := board.trace(cell, direction)
					if route.escaped:
						var count := 0
						for step: Vector2i in route.path:
							if step in board.penguins:
								count += 1
						biggest = maxi(biggest, count)
			check(biggest >= Board.TIERS[level].combo, "Opening combo")
			for turn in 12:
				var start: Vector2i = board.penguins.keys()[turn % board.penguins.size()]
				var move := board.slide(board.routes(start, Board.DIRECTIONS[turn % 4]))
				check(board.penguins.size() + move.count == Board.TIERS[level].count, "Chain size")
				board.refill()
				check(board.has_escape(), "Escape after refill")
	var completed: bool = await check_game()
	check(completed, "Finished game checks")
	print("Penguin Rush: 1000 boards, 12000 moves, failures: ", failed)
	quit(int(failed > 0))


func check_game() -> bool:
	var game := Game.instantiate()
	root.add_child(game)
	await process_frame
	game.get_node("%Opening").hide()
	game.get_node("%MainMenu/Center").show()
	game.get_node("%DeveloperMode").pressed.emit()
	check(game.get_node("%RushButton").is_visible_in_tree(), "Developer menu")
	game.get_node("%RushButton").pressed.emit()
	await process_frame
	var rush = game.get_node("PenguinRush")
	rush.set_process(false)
	rush.record_path = "user://rush-test-%d.cfg" % OS.get_process_id()
	rush.records.clear()
	rush.board.penguins.clear()
	rush.board.gates.assign([Vector2i(8, 0)])
	for x in 3:
		rush.board.penguins[Vector2i(x, 0)] = x
	rush.charge = 9
	var start: Vector2 = rush.canvas.global_position + rush._center(Vector2i.ZERO)
	for down in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.position = start if down else start + Vector2(60, 0)
		touch.pressed = down
		root.push_input(touch, true)
	check(rush.score == 600 and rush.started, "Touch swipe and combo")
	rush._process(0.16)
	check(rush.landed == 0 and rush.moves.back().progress > 0, "Chain slides before scoring feedback")
	rush._process(0.16)
	check(rush.landed == 3 and rush.popup == "+600", "Each arrival contributes to the combo")
	check(rush.board.fever and rush.board.walls.is_empty(), "Fever activation")
	rush.board.penguins.clear()
	for y in 3:
		rush.board.penguins[Vector2i(0, y)] = y
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = start + Vector2(0 if down else 60, rush.unit)
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = down
		root.push_input(mouse, true)
	check(rush.score == 2400 and rush.total == 6, "Mouse swipe, adjacent rows and triple points")
	rush.remaining = 39.0
	rush._process(8.1)
	check(not rush.board.fever and rush.board.tier == 1, "Timed difficulty")
	rush._process(31.0)
	check(rush.get_node("Result").visible and not rush.started, "Results")
	var saved := ConfigFile.new()
	check(saved.load(rush.record_path) == OK and saved.get_value("rush", "best", 0) == 2400, "High score")
	DirAccess.remove_absolute(rush.record_path)
	rush.get_node("Footer/Retry").pressed.emit()
	check(rush.score == 0 and rush.remaining == 60 and not rush.started, "Restart")
	check(rush.particles.is_empty() and not rush.get_node("Beat").playing, "Restart clears feedback")
	rush.board.penguins.assign({Vector2i(0, 1): 0})
	rush.board.walls.assign({Vector2i(3, 1): 1})
	rush.selected = Vector2i(0, 1)
	rush.preview = rush.board.routes(rush.selected, Vector2i.RIGHT)
	rush._play_move()
	rush._process(0.10)
	check(rush.old_hits == 1 and rush.particles.is_empty(), "Fragile wall stays visible until impact")
	rush._process(0.22)
	check(rush.old_hits == 0 and not rush.particles.is_empty(), "Ice breaks on impact")
	rush.get_node("Header/Top/Back").pressed.emit()
	await process_frame
	check(game.get_node("%RushButton").is_visible_in_tree(), "Return to developer menu")
	game.get_node("%ModeBack").pressed.emit()
	game.get_node("%FeverMode").pressed.emit()
	game.get_node("%ChainRush").pressed.emit()
	rush = game.get_node("PenguinRush")
	rush.set_process(false)
	await process_frame
	check(rush.record_path == "user://chain-rush.cfg", "Separate records")
	rush.record_path = "user://chain-test-%d.cfg" % OS.get_process_id()
	rush.records.clear()
	rush.board.penguins.assign({Vector2i(6, 0): 0, Vector2i(7, 0): 1})
	rush.board.gates.assign([Vector2i(8, 0)])
	rush.preview = rush.board.routes(Vector2i(6, 0), Vector2i.RIGHT)
	rush._play_move()
	rush._process(0.32)
	rush._process(0.46)
	check(rush.aquarium.count == 1 and rush.aquarium.flights.size() == 1, "Stagger combo arrivals")
	rush.get_node("Footer/Retry").pressed.emit()
	check(rush.aquarium.count == 0 and rush.aquarium.flights.is_empty(), "Restart clears fish in flight")
	rush.board.penguins.assign({Vector2i(7, 0): 0})
	rush.board.gates.assign([Vector2i(8, 0)])
	rush.charge = 11
	rush.aquarium.count = 11
	rush.preview = rush.board.routes(Vector2i(7, 0), Vector2i.RIGHT)
	rush._play_move()
	rush._process(0.32)
	var time_left: float = rush.remaining
	check(rush.aquarium.flights.size() == 1 and not rush.trial.started, "Fish flies from the exit")
	rush._process(0.45)
	check(rush.aquarium.count == 12 and not rush.trial.started, "Full aquarium before burst")
	rush._process(0.5)
	check(rush.aquarium.visible and rush.remaining == time_left, "Flood pauses the clock")
	rush._process(0.45)
	check(not rush.aquarium.visible and rush.remaining == time_left, "Reveal preserves race time")
	check(rush.trial.started and rush.trial.score == 100, "Twelfth escape starts chain")
	var trial = rush.trial
	check(trial.chain.side_length == 10 and trial.aquarium.visible, "First expansion and gold tank")
	var seen := [10]
	var total_points := [0]
	trial.chain.escaped.connect(func(_cell, points): total_points[0] += points)
	for frame in 720:
		if not trial.started:
			break
		if frame % 69 in [0, 45]:
			var event := InputEventScreenTouch.new()
			event.position = trial.canvas.get_global_rect().get_center()
			event.pressed = frame % 69 == 0
			root.push_input(event, true)
		rush._process(1.0 / 60)
		if trial.chain.side_length != seen.back():
			seen.append(trial.chain.side_length)
			check(trial.unit == trial.canvas.size.x / (trial.chain.side_length + 1), "Zoom uses actual grid size")
			check(trial.chain.rules.limit == 8 + 8 * trial.chain.tier, "Expansion raises the flock limit")
	check(seen == [10, 12, 14, 16] and trial.chain.stage == 4, "Perfect releases reach jackpot")
	check(trial.chain.perfects > 0 and trial.chain.score == total_points[0], "Jackpot counts payouts once")
	check(not rush.trial.visible and not rush.board.fever and rush.charge == 0, "Resume normal rush")
	check(rush.aquarium.visible and rush.aquarium.count == 0, "Empty tank after burst")
	check(rush.score == 100 + rush.trial.chain.score and rush.total == 1 + rush.trial.chain.combo, "Rush totals")
	rush.remaining = 1.0
	rush.trial.start_burst(2, rush.remaining, rush.score, true)
	check(trial.chain.side_length == 10 and trial.aquarium.count == 0, "Next fever resets the field")
	rush._process(1.1)
	check(rush.get_node("Result").visible and not rush.trial.started, "Rush ends inside chain")
	DirAccess.remove_absolute(rush.record_path)
	game.queue_free()
	await process_frame
	return true
