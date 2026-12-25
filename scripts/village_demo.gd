extends "res://scripts/game.gd"

const RoundData := preload("res://scripts/difficulty.gd")
const LAYOUTS := [0, 2, 1]
# Goal cell, shortest actions and (for two mirror puzzles) a different starting cell.
const PUZZLES := [
	[[214, [0, 1, 2]], [149, [7, 14, 13]], [53, [0, 16, 1, 2, 3]]],
	[[44, [4, 5, 6]], [220, [8, 13, 14, 15]], [53, [4, 13, 12, 8, 11]]],
	[[42, [0, 0, 1], 131], [73, [13, 13, 14], 112], [148, [11, 8, 12, 9, 10]]],
]
var location := 0


func _ready() -> void:
	%MainMenu.hide()
	%Opening.process_mode = Node.PROCESS_MODE_DISABLED
	super()
	%Opening.title_revealed.disconnect(_play_sound.bind(CLEAR))
	%Menu.text = "마을"
	view.show_goal_candidates = false
	%ReturnDialog.get_node("Center/Card/Inset/Content/Title").text = "마을로 돌아갈까요?"
	$Walk.arrived.connect(_visit)
	# Each location is a single fixed puzzle. Skip random next-goal generation.
	original = true


func _prepare_hard_reserve() -> void:
	# The demo never consumes or generates boards in the player's classic reserve.
	pass


func _visit(index: int) -> void:
	location = index
	var region: int = $Walk.region
	var record: Dictionary = hard_store.starters[LAYOUTS[region]].duplicate(true)
	var puzzle: Array = PUZZLES[region][index]
	record.goal = puzzle[0]
	record.solution = puzzle[1]
	var result := RoundData.restore_round(record)
	if puzzle.size() > 2:
		result.positions[result.puzzle.goal_piece] = puzzle[2]
	$Walk.hide()
	_show_game()
	view.selected = -1
	_open_round(result)


func _refresh_round_hud() -> void:
	super()
	%Round.text = $Walk.NAMES[$Walk.region]
	%Round.add_theme_font_size_override("font_size", 15)
	%Goal.text = $Walk.PLACES[$Walk.region][location]


func _show_clear_result() -> void:
	super()
	next_round.text = "마을로"
	$Walk.complete(location)


func _advance_round() -> void:
	_hide_clear_result()
	_return_to_menu()


func _return_to_menu() -> void:
	_close_overlay()
	%Layout.hide()
	view.stop_goal_beacon()
	$Walk.resume(location)
