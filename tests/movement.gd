extends SceneTree

const Board := preload("res://scripts/board.gd")
const BoardView := preload("res://scripts/board_view.gd")
var passed := 0
var failed := 0


func check(actual: Variant, expected: Variant, description: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failed += 1
		push_error("%s: expected %s, got %s" % [description, expected, actual])


func _initialize() -> void:
	var board := Board.new()
	var pieces := PackedInt32Array([34, 38, 112, 202, 141])
	check(board.trace(pieces, 0, 1), PackedInt32Array([35, 36, 37]), "stop before another piece")
	var moved := pieces.duplicate()
	moved[0] = board.stop(pieces, 0, 1)
	check(board.wins(moved, 37, 0), true, "straight one-move exit")
	check(board.wins(moved, 35, 0), false, "crossed exit")
	check(board.wins(moved, 37, 1), false, "wrong color")
	check(board.wins(pieces, 141, -1), true, "common exit accepts black")
	check(board.stop(pieces, 2, 3), -1, "blocked immediately at edge")
	check(board.stop(pieces, 2, 1), 118, "central obstacle")
	for direction in 4:
		var obstacle_board := Board.new()
		var adjacent: int = 34 + Board.STEPS[direction]
		obstacle_board.add_wall(adjacent, direction)
		check(obstacle_board.stop(pieces, 0, direction), adjacent, "wall in direction %d" % direction)
		var beyond: int = adjacent + Board.STEPS[direction]
		check(obstacle_board.stop(PackedInt32Array([beyond]), 0, (direction + 2) % 4), -1, "wall from reverse side")
	board.mirrors[35] = 0
	check(board.stop(pieces, 0, 1), 37, "matching mirror passes through")
	board.mirrors[35] = 2
	check(board.trace(pieces, 0, 1), PackedInt32Array([35, 19, 3]), "slash turns rightward movement upward")
	moved[0] = board.stop(pieces, 0, 1)
	check(board.wins(moved, 3, 0), true, "single reflected move clears")
	board.mirrors[19] = 5
	board.add_wall(17, 3)
	check(board.trace(pieces, 0, 1), PackedInt32Array([35, 19, 18, 17]), "two turns in one move")
	board.add_wall(35, 0)
	check(board.stop(pieces, 0, 1), -1, "cannot finish on mirror")
	check(board.trace(pieces, 0, 1).is_empty(), true, "invalid preview cleared")
	board.mirrors[35] = 0
	board.add_wall(35, 1)
	check(board.stop(pieces, 0, 1), -1, "cannot finish on matching mirror")

	var black_board := Board.new()
	for color in 4:
		black_board.mirrors[142] = color * 2
		check(black_board.stop(pieces, 4, 1), 14, "black reflects on color %d" % color)

	var start := BoardView.slide_profile(0.0, 0.30, 0.32)
	var speeding_up := BoardView.slide_profile(0.15, 0.30, 0.32)
	var cruising := BoardView.slide_profile(0.50, 0.30, 0.32)
	var braking := BoardView.slide_profile(0.85, 0.30, 0.32)
	var stop := BoardView.slide_profile(1.0, 0.30, 0.32)
	check(start, Vector2.ZERO, "animation starts at rest")
	check(stop, Vector2(1.0, 0.0), "animation ends at rest on the destination")
	check(speeding_up.y > 0.0 and speeding_up.y < cruising.y and braking.y > 0.0 and braking.y < cruising.y,
		true, "velocity rises and falls")
	var previous := start.x
	for i in range(1, 101):
		var sample := BoardView.slide_profile(i / 100.0, 0.45, 0.05)
		check(sample.x >= previous and sample.x <= 1.0, true, "asymmetric slide stays on its route")
		previous = sample.x

	var cycle_board := Board.new()
	var cycle_pieces := PackedInt32Array([35])
	cycle_board.mirrors = {34: 2, 37: 3, 69: 2, 66: 3}
	check(cycle_board.stop(cycle_pieces, 0, 1), -1, "reflected cycle")
	check(cycle_board.trace(cycle_pieces, 0, 1).is_empty(), true, "cycle has no selectable path")
	print("movement: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)
