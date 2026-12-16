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
	trial._process(25)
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
