extends SceneTree

const Game := preload("res://scenes/game.tscn")


static func enter_menu(game: Control) -> void:
	var opening = game.get_node("%Opening")
	await opening.title_revealed
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	game.get_viewport().push_input(key)
	key.pressed = false
	game.get_viewport().push_input(key)
	await opening.dismissed


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var game := Game.instantiate()
	var reserve_dir := DirAccess.create_temp("ice-opening")
	game.hard_store.directory = reserve_dir.get_current_dir()
	root.add_child(game)
	var menu: Control = game.get_node("%MainMenu/Center")
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	root.push_input(tap)
	if menu.visible:
		push_error("Early touch opened the menu during the entrance")
		quit(1)
		return
	await enter_menu(game)
	if not menu.is_visible_in_tree() or game.get_node("%ModeBack").visible \
			or root.gui_get_focus_owner() != game.get_node("%AdventureMode"):
		push_error("Opening input should land on the main menu")
		quit(1)
		return
	print("Opening entrance and menu input passed")
	quit()
