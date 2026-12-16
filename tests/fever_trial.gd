extends SceneTree

const Chain := preload("res://scripts/fever_chain.gd")
const Game := preload("res://scenes/game.tscn")
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failed += 1


func run() -> void:
	var previous_score := 0
	var opening := Chain.new(0).idle
	for level in Chain.PRESETS.size():
		var rush := Chain.new(level, true)
		rush.advance(30)
		check(rush.tier == 2, "Idle rush reaches diamond without automatic jackpot")
		var active := Chain.new(level, true)
		while active.elapsed < active.duration:
			active.begin_pull(Vector2i.ONE * (active.side_length >> 1), active.elapsed)
			active.advance(0.75)
			active.release()
			active.advance(0.4)
			var bounds := Rect2i(0, 0, active.side_length, active.side_length)
			for piece in active.moving + active.held:
				check(bounds.has_point(piece.cell), "Expanded field keeps every penguin in bounds")
		check(active.tier == 3 and active.score > rush.score, "Perfect releases earn jackpot at every preset")
		var model := Chain.new(level)
		check(model.idle == opening, "Shared initial field")
		var maximum := 0
		while model.elapsed < model.rules.seconds:
			model.advance(1.0 / 60.0)
			maximum = maxi(maximum, model.moving.size())
			check(model.moving.size() > 0 and maximum <= model.rules.limit, "Active chain within limit")
		var single_step := Chain.new(level)
		single_step.advance(30)
		check(model.score == single_step.score and model.combo == single_step.combo, "Frame-independent simulation")
		check(model.score > previous_score, "Upgrades improve hands-off score")
		previous_score = model.score
		print(model.rules.title, " combo=", model.combo, " peak=", maximum, " score=", model.score)
		if level == 2:
			check(model.stage == 4 and maximum == 36, "Full upgrade reaches jackpot")
	var powered := Chain.new(2)
	for i in 8:
		powered.begin_pull(Vector2i(3, 3), powered.elapsed)
		powered.advance(0.76)
		check(powered.release() > 0, "Collected a flock")
		check(powered.boost == 5 and powered.perfects == i + 1, "Timed perfect release")
		powered.advance(0.50)
	check(powered.duration == 23.0, "Time bonus capped at three seconds")
	check(powered.moving.size() > 36 and powered.moving.size() <= 54, "Extra slots for perfect splits")
	powered.advance(2.0)
	check(powered.moving.size() <= 36, "Temporary penguins leave at a gate")
	powered.advance(30)
	check(powered.score > previous_score, "Perfect releases beat passive playback")
	var completed: bool = await check_screen()
	check(completed, "Trial integration")
	quit(int(failed > 0))


func check_screen() -> bool:
	var game := Game.instantiate()
	root.add_child(game)
	await process_frame
	game.get_node("%Opening").hide()
	game.get_node("%MainMenu/Center").show()
	game.get_node("%DeveloperMode").pressed.emit()
	check(game.get_node("%TrialButton").is_visible_in_tree(), "Developer entry")
	game.get_node("%TrialButton").pressed.emit()
	await process_frame
	var trial = game.get_node("FeverTrial")
	trial.set_process(false)
	var buttons := trial.get_node("Footer/Levels")
	check(not trial.started and buttons.is_visible_in_tree(), "Choose before starting")
	for level in 3:
		buttons.get_child(level).pressed.emit()
		check(trial.started and trial.chain.combo == 0 and trial.remaining == Chain.PRESETS[level].seconds, "Immediate start")
		trial._process(0.7)
		check(trial.chain.moving.size() > 1, "Automatic collision")
		var center: Vector2 = trial.canvas.global_position + trial.canvas.size * 0.5
		for down in [true, false]:
			var event := InputEventScreenTouch.new()
			event.position = center if down else center + Vector2.DOWN * 60
			event.pressed = down
			root.push_input(event, true)
		check(trial.chain.turn == Vector2i.DOWN, "Swipe steers")
		trial._process(trial.chain.rules.step)
		check(trial.chain.turn == Vector2i.ZERO, "Steering applied once")
	buttons.get_child(2).pressed.emit()
	var spot: Vector2 = trial.canvas.global_position + trial._center(Vector2i(3, 3))
	press(spot, true)
	press(spot, false)
	check(trial.chain.boost == 1.5 and not trial.chain.charging, "Tap emits shockwave")
	trial._process(1.0)
	press(spot, true)
	trial._process(0.50)
	check(trial.chain.charging and not trial.chain.held.is_empty(), "Hold absorbs penguins")
	press(spot, false, true)
	check(not trial.chain.charging and trial.chain.held.is_empty() and trial.chain.perfects == 0, "Cancel restores flock")
	press(spot, true)
	trial._process(0.75)
	press(spot, false)
	check(trial.chain.perfects == 1 and trial.chain.duration == 20.5, "Perfect input extends timer")
	trial._process(0.5)
	check(not trial.fish.is_empty() and trial.collected_score < trial.chain.score, "Fish carry points to the HUD")
	press(spot, true)
	trial._process(1.05)
	press(spot, false)
	check(trial.chain.perfects == 1 and trial.chain.boost == 2, "Late release gives regular burst")
	trial._process(25)
	check(trial.collected_score == trial.chain.score and trial.fish.is_empty(), "Final rewards settled")
	check(trial.get_node("Result").visible and not trial.started, "Timed result")
	var score: int = trial.chain.score
	trial._process(1)
	check(trial.chain.score == score, "Score stops")
	buttons.get_child(0).pressed.emit()
	check(not trial.get_node("Result").visible and trial.chain.score == 0, "Retry")
	trial.get_node("Header/Top/Back").pressed.emit()
	await process_frame
	check(game.get_node("%TrialButton").is_visible_in_tree(), "Back to developer menu")
	game.queue_free()
	await process_frame
	return true


func press(point: Vector2, down: bool, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.pressed = down
	event.canceled = canceled
	root.push_input(event, true)
