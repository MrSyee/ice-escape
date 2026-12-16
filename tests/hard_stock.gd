extends SceneTree

const Reserve := preload("res://scripts/hard_reserve.gd")
const Solver := preload("res://scripts/solver.gd")

var failures := 0


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error(label)


func layouts(stock: Reserve) -> Array:
	var walls := []
	for item in stock.available():
		walls.append(item.board.walls)
	return walls


func _initialize() -> void:
	var temp := DirAccess.create_temp("ice-stock")
	var path := temp.get_current_dir()
	var store := Reserve.new(path)
	var initial := store.available()
	check(initial.size() == 3, "three openings on clean install")
	for item in initial:
		var puzzle: Dictionary = item.puzzle
		var verified := Solver.new().solve(item.board, item.positions, puzzle.goal_cell, puzzle.goal_piece, 150000)
		check(verified.get("minimum", 0) == puzzle.minimum and puzzle.minimum >= 10, "certified opening")
	var rng := RandomNumberGenerator.new()
	rng.seed = 102
	var cancel := Semaphore.new()
	var chosen := store.prepare(rng, cancel)
	check(store.claim(chosen.board), "consume first opening")
	store = Reserve.new(path)
	var remaining := layouts(store)
	check(remaining.size() == 2 and not remaining.has(chosen.board.walls), "two survive immediate relaunch")
	store.refill(rng, cancel)
	store = Reserve.new(path)
	var topped_up := layouts(store)
	check(topped_up.size() == 3 and topped_up.has(remaining[0]) and topped_up.has(remaining[1]), "fill only the vacancy")
	var seed_before := rng.state
	store.refill(rng, cancel)
	check(rng.state == seed_before and layouts(store) == topped_up, "full pool skips generation")
	for left in [2, 1, 0]:
		var next := store.prepare(rng, cancel)
		check(store.claim(next.board), "distinct opening on consecutive start")
		store = Reserve.new(path)
		check(layouts(store).size() == left, "unconsumed slots survive exit")
	# Reopen a single-slot save exactly as written by 0.1.31.
	var legacy_dir := DirAccess.create_temp("ice-stock-v1")
	var legacy_records: Array = JSON.parse_string(FileAccess.get_file_as_string(Reserve.STARTER))
	var payload := JSON.stringify(legacy_records[2].merged({"version": 1}))
	var file := FileAccess.open(legacy_dir.get_current_dir().path_join("reserve-v1"), FileAccess.WRITE)
	file.store_string(payload.sha256_text() + "\n" + payload)
	file.close()
	var migrated := Reserve.new(legacy_dir.get_current_dir())
	check(migrated.prepare(rng, cancel).board.walls == initial[2].board.walls, "play original saved board first")
	migrated.refill(rng, cancel)
	check(migrated.available().size() == 3, "top up legacy reserve without duplicates")
	print("Hard stock failures: ", failures)
	quit(1 if failures else 0)
