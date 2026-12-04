extends RefCounted

const Generator := preload("res://scripts/generator.gd")
const RoundData := preload("res://scripts/difficulty.gd")
const STARTER := "res://assets/classic-starter.json"

var directory: String
var used_in_session := {}


func _init(path := "user://classic-hard") -> void:
	directory = path


# The wall layout identifies a board even if its penguins or goal change.
func _marker(board: Generator.Board) -> String:
	return directory.path_join(board.walls.to_byte_array().hex_encode().sha256_text())


func _used(board: Generator.Board) -> bool:
	var marker := _marker(board)
	return used_in_session.has(marker) or DirAccess.dir_exists_absolute(marker)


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
	used_in_session[marker] = true
	return true


func prepare(rng: RandomNumberGenerator, cancel: Semaphore) -> Dictionary:
	var saved := _read()
	if not saved.is_empty() and not _used(saved.board):
		return saved
	var starter: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(STARTER))
	var opening := RoundData.restore_round(starter)
	opening.board.hard = true
	if not _used(opening.board):
		return opening
	while true:
		var generated := Generator.new().make_hard_board(rng, cancel)
		if generated.is_empty():
			return {}
		if not _used(generated.board):
			_write(generated)
			return generated
	return {}


func _read() -> Dictionary:
	var path := directory.path_join("reserve-v1")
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
	if not record is Dictionary or record.get("version") != 1:
		return {}
	var result := RoundData.restore_round(record)
	result.board.hard = true
	return result


func _write(result: Dictionary) -> void:
	var board: Generator.Board = result.board
	var payload := JSON.stringify({"version": 1, "walls": Array(board.walls),
			"targets": board.targets, "mirrors": board.mirrors, "positions": Array(result.positions),
			"goal": result.puzzle.goal_cell, "solution": Array(result.puzzle.solution)})
	var path := directory.path_join("reserve-v1")
	var temp := path + ".%d-%d.tmp" % [OS.get_process_id(), OS.get_thread_caller_id()]
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_warning("Could not save classic reserve: " + error_string(FileAccess.get_open_error()))
		return
	var written := file.store_string(payload.sha256_text() + "\n" + payload)
	file.flush()
	var error := file.get_error()
	file.close()
	if written and error == OK:
		error = DirAccess.rename_absolute(temp, path)
	if not written or error != OK:
		DirAccess.remove_absolute(temp)
		push_warning("Could not replace classic reserve: " + error_string(error))
