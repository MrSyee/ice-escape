extends RefCounted

const Generator := preload("res://scripts/generator.gd")
const RoundData := preload("res://scripts/difficulty.gd")
const STARTER := "res://assets/classic-starter.json"

const CAPACITY := 3

var directory: String
var starters: Array
var generation_lock := Mutex.new()
var history_lock := Mutex.new()
var used_in_session := {}


func _init(path := "user://classic-hard") -> void:
	directory = path
	starters = JSON.parse_string(FileAccess.get_file_as_string(STARTER))


# The wall layout identifies a board even if its penguins or goal change.
func _marker(board: Generator.Board) -> String:
	return directory.path_join(board.walls.to_byte_array().hex_encode().sha256_text())


func _used(board: Generator.Board) -> bool:
	var marker := _marker(board)
	history_lock.lock()
	var used := used_in_session.has(marker) or DirAccess.dir_exists_absolute(marker)
	history_lock.unlock()
	return used


# Creating a directory reserves the layout atomically, including across app instances.
func claim(board: Generator.Board) -> bool:
	if _used(board):
		return false
	DirAccess.make_dir_recursive_absolute(directory)
	var marker := _marker(board)
	var error := DirAccess.make_dir_absolute(marker)
	if error != OK:
		if DirAccess.dir_exists_absolute(marker):
			return false
		push_warning("Could not persist classic board history: " + error_string(error))
	history_lock.lock()
	used_in_session[marker] = true
	history_lock.unlock()
	return true


func prepare(rng: RandomNumberGenerator, cancel: Semaphore) -> Dictionary:
	var ready := available()
	if not ready.is_empty():
		return ready.front()
	# A reader can use any completed slot while another slot is generating.
	generation_lock.lock()
	ready = available()
	var result: Dictionary
	if ready.is_empty():
		result = _fill_one(ready, rng, cancel)
	else:
		result = ready.front()
	generation_lock.unlock()
	return result


func refill(rng: RandomNumberGenerator, cancel: Semaphore) -> void:
	while true:
		generation_lock.lock()
		var ready := available()
		var filled := false
		if ready.size() < CAPACITY:
			var result := _fill_one(ready, rng, cancel)
			filled = result.get("stored", false)
		generation_lock.unlock()
		if not filled:
			return


func available() -> Array[Dictionary]:
	var ready: Array[Dictionary] = []
	var layouts := {}
	for slot in CAPACITY:
		var item := _read(slot)
		if item.is_empty():
			# Refill existing stale slots instead of masking them with a starter.
			if FileAccess.file_exists(_path(slot)) or not _current(starters[slot]):
				continue
			item = RoundData.restore_round(starters[slot])
			item.board.hard = true
		var layout := _marker(item.board)
		if _used(item.board) or layouts.has(layout):
			continue
		layouts[layout] = true
		item.slot = slot
		ready.append(item)
	ready.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.get("queued_at", 0) < b.get("queued_at", 0)
	)
	return ready


func _fill_one(ready: Array[Dictionary], rng: RandomNumberGenerator, cancel: Semaphore) -> Dictionary:
	var slots := {}
	var layouts := {}
	for item in ready:
		slots[item.slot] = true
		layouts[_marker(item.board)] = true
	var slot := 0
	while slots.has(slot):
		slot += 1
	while true:
		var generator := Generator.new()
		generator.center_size = Vector2i.ZERO
		var generated := generator.make_hard_board(rng, cancel)
		if generated.is_empty():
			return {}
		if not _used(generated.board) and not layouts.has(_marker(generated.board)):
			generated.stored = _write(generated, slot)
			return generated
	return {}


func _path(slot: int) -> String:
	# Keep the previous single-slot save as slot zero.
	return directory.path_join("reserve-v1" if slot == 0 else "reserve-v1-%d" % slot)


func _current(record: Dictionary) -> bool:
	# Movable islands shipped before explicit revisions. Only that release
	# has a center but no generator_version.
	return record.has("center") and record.get("generator_version", 2) == Generator.HARD_MAP_VERSION


func _read(slot: int) -> Dictionary:
	var path := _path(slot)
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var checksum := file.get_line()
	var payload := file.get_buffer(file.get_length() - file.get_position()).get_string_from_utf8()
	if payload.sha256_text() != checksum:
		return {}
	var record = JSON.parse_string(payload)
	if not record is Dictionary or record.get("version") != 1 or not _current(record):
		return {}
	var result := RoundData.restore_round(record)
	result.board.hard = true
	result.queued_at = record.get("queued_at", -1)
	return result


func _write(result: Dictionary, slot: int) -> bool:
	var board: Generator.Board = result.board
	var payload := JSON.stringify({"version": 1, "generator_version": Generator.HARD_MAP_VERSION,
			"queued_at": Time.get_unix_time_from_system(), "walls": Array(board.walls),
			"center": [board.island.position.x, board.island.position.y, board.island.size.x, board.island.size.y],
			"targets": board.targets, "mirrors": board.mirrors, "positions": Array(result.positions),
			"goal": result.puzzle.goal_cell, "solution": Array(result.puzzle.solution)})
	var path := _path(slot)
	var temp := path + ".%d-%d.tmp" % [OS.get_process_id(), OS.get_thread_caller_id()]
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_warning("Could not save classic reserve: " + error_string(FileAccess.get_open_error()))
		return false
	var written := file.store_string(payload.sha256_text() + "\n" + payload)
	file.flush()
	var error := file.get_error()
	file.close()
	if written and error == OK:
		error = DirAccess.rename_absolute(temp, path)
	if not written or error != OK:
		DirAccess.remove_absolute(temp)
		push_warning("Could not replace classic reserve: " + error_string(error))
		return false
	return true
