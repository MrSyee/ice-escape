extends "res://scripts/game.gd"

const Rounds := preload("res://scripts/adventure_rounds.gd")
const World := preload("res://scripts/snow_village.gd")
const FRIEND_NAMES := ["초록", "파란", "노란", "검정"]
const Port := preload("res://scripts/sunset_port.gd")
var port := false
var sunset := preload("res://scripts/village_scenery.gd")._load("sunset.png")
var mission := ""
var stage := -1
var part := 0
var run_stars: Array = []
var runs := {World.NAME: {}, Port.NAME: {}}
var checkpoints := {World.NAME: {}, Port.NAME: {}}
var unlocked := false
var first_adventure := false
var visited := false
@onready var home = $Home
@onready var map = $Map
@onready var lake: Texture2D = $Sky.texture
@onready var light: Color = $SkyTint.color
@onready var question: Label = %ReturnDialog/Center/Card/Inset/Content/Title


# Called before this scene enters the tree, so _ready reads the reset state.
func reset_progress() -> Error:
	var config := ConfigFile.new()
	var error := config.load(progress_path)
	if error != OK:
		return OK if error == ERR_FILE_NOT_FOUND else error
	for region in runs:
		if config.has_section(region):
			config.erase_section(region)
	# Keep purchased decorations without charging them against future rewards.
	var prepaid := 0
	for item in config.get_value("home", "decorations", {}):
		prepaid += $Home.ITEMS[item][1]
	config.set_value("home", "prepaid", prepaid)
	config.set_value("home", "port", false)
	config.set_value("home", "visited", false)
	var temp := progress_path + ".reset"
	error = config.save(temp)
	if error != OK:
		return error
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(progress_path))


func _ready() -> void:
	use_lake_backdrop = false
	move_child($Snow, $Layout.get_index())
	resized.connect(_fit_snow)
	_fit_snow()
	super()
	var config := ConfigFile.new()
	if config.load(progress_path) == OK:
		for region in runs:
			var key := "team" if region == Port.NAME else "story"
			runs[region] = config.get_value(region, key + "_runs", {})
			checkpoints[region] = config.get_value(region, key + "_positions", {})
		home.scores = config.get_value(World.NAME, "stars", [])
		var last_stage := maxi(home.scores.size() - 1, 0)
		var previous_friends: int = World.STAGES[last_stage][5].size() - 1
		home.friends = config.get_value(World.NAME, "friends", previous_friends)
		home.port_scores = config.get_value(Port.NAME, "stars", [])
		port = home.scores.size() == 10 and config.get_value("home", "port", true)
		visited = config.get_value("home", "visited", false)
		home.prepaid = config.get_value("home", "prepaid", 0)
		home.placed = config.get_value("home", "decorations", {})
	home.changed.connect(_save_progress)
	home.adventure.connect(_show_map)
	home.modes.connect(_show_modes)
	map.enter_stage.connect(_play_stage)
	map.change_region.connect(_switch_region)
	map.go_home.connect(_open_main_menu)


func _fit_snow() -> void:
	$Snow.position = Vector2(size.x / 2, 0)
	$Snow.emission_rect_extents = Vector2(size.x * 0.7, 120)


func _save_progress() -> void:
	var config := ConfigFile.new()
	config.load(progress_path)
	for region in runs:
		var key := "team" if region == Port.NAME else "story"
		config.set_value(region, key + "_runs", runs[region])
		config.set_value(region, key + "_positions", checkpoints[region])
	config.set_value(World.NAME, "friends", home.friends)
	config.set_value(World.NAME, "stars", home.scores)
	config.set_value(Port.NAME, "stars", home.port_scores)
	config.set_value("home", "port", port)
	config.set_value("home", "visited", visited)
	config.set_value("home", "decorations", home.placed)
	if config.save(progress_path) != OK:
		push_error("모험 기록을 저장할 수 없어요.")


func _open_main_menu() -> void:
	%MainMenu.hide()
	map.hide()
	home.chicks = 0
	for i in World.STAGES.size():
		var done: int = World.STAGES[i][2].size() if i < home.scores.size() else runs[World.NAME].get(i, []).size()
		home.chicks += World.rescues(i, done).arrived
	home.refresh()
	if not visited and not home.scores.is_empty():
		visited = true
		_save_progress()


func _open_adventure(to_map: bool, first := false) -> void:
	%MainMenu.hide()
	if first and home.scores.is_empty():
		first_adventure = true
		_play_stage(0)
	elif to_map:
		_show_map()
	else:
		_open_main_menu()


func _show_modes() -> void:
	home.hide()
	%MainMenu.show()
	%MainMenu/Center.show()
	_show_classic_menu(false)


func _switch_region() -> void:
	if home.scores.size() == 10:
		port = not port
		_save_progress()
		_show_map()


func _scores() -> Array:
	return home.port_scores if port else home.scores


func _runs() -> Dictionary:
	return runs[Port.NAME if port else World.NAME]


func _part_count() -> int:
	return (Port.STAGES if port else World.STAGES)[stage][2].size()


func _show_map() -> void:
	home.hide()
	map.open(_scores(), unlocked, port, home.scores.size() == 10, _runs())
	unlocked = false


func _play_stage(index: int) -> void:
	if index < 0 or index > _scores().size() or index >= World.STAGES.size():
		return
	_save_classic()
	stage = index
	if not port and World.STAGES[stage][5].size() > home.friends + 1:
		home.friends = World.STAGES[stage][5].size() - 1
		home.message("%s 펭귄이 마을에 왔어요!" % FRIEND_NAMES[home.friends - 1])
		_save_progress()
	run_stars = _runs().get(index, [])
	part = run_stars.size()
	original = true
	board_number = 0
	view.show_goal_candidates = false
	map.hide()
	$Sky.texture = sunset if port else World.BACKGROUND
	$Snow.visible = not port
	$Snow.emitting = not port
	$SkyTint.color = Color.TRANSPARENT if port else Color(World.STAGES[index][3])
	%Menu.text = "지도"
	question.text = (Port.NAME if port else World.NAME) + " 지도로 돌아갈까요?"
	if first_adventure:
		%Menu.text = "메뉴"
		question.text = "메인 메뉴로 돌아갈까요?"
	_show_game()
	_play_part(true)


func _play_part(entering := false) -> void:
	var data: Array = (Port.STAGES if port else World.STAGES)[stage]
	var saved: Dictionary = checkpoints[Port.NAME if port else World.NAME]
	var positions: PackedInt32Array = saved.get(stage, PackedInt32Array(data[5]))
	var board = Rounds.make_board(data, port) if entering else view.board
	var round_data := Rounds.puzzle(data, part, board, positions)
	if not port:
		mission = data[2][part][2]
		view.goal_icon = World.ICONS[mission]
		view.carriers = World.rescues(stage, part).carriers
	view.selected = round_data.puzzle.goal_piece
	_open_round(round_data, true)


func _refresh_round_hud() -> void:
	super()
	if stage >= 0:
		%Round.text = "%d / %d" % [part + 1, _part_count()]
		%Goal.text = Port.STAGES[stage][0] if port else World.STAGES[stage][0] + " · " + mission
		if not port:
			%GoalMark.text = ""


func _show_clear_result() -> void:
	super()
	if stage < 0:
		return
	var earned := 3 if moves <= minimum else (2 if moves <= minimum + 5 else 1)
	if part == run_stars.size():
		run_stars.append(earned)
	else:
		run_stars[part] = maxi(run_stars[part], earned)
	var saved: Dictionary = checkpoints[Port.NAME if port else World.NAME]
	if part + 1 < _part_count():
		var remaining: PackedInt32Array = view.positions.duplicate()
		if mission == World.EXIT:
			assert(view.goal_piece == remaining.size() - 1)
			remaining.resize(remaining.size() - 1)
		saved[stage] = remaining
		_runs()[stage] = run_stars
		_save_progress()
		var done := "%d / %d판 완료" % [part + 1, _part_count()]
		if not port:
			if earned < 3:
				clear_panel.get_node("Inset/Content/Title").text = "임무 성공!"
			var report := "탈출 성공"
			if mission == World.FOOD:
				report = "식량 확보"
			elif mission == World.BABY:
				report = "아기 구조 성공"
			done = report + "  ·  " + done
		%ClearCounts.text += "\n" + done
		next_round.text = "다음 판"
		return
	saved.erase(stage)
	_runs().erase(stage)
	var rating: int = run_stars.min()
	if stage == _scores().size():
		_scores().append(rating)
		unlocked = true
		%ClearCounts.text += "\n물고기 +10   ·   " + ("다음 길이 열렸어요!" if stage < 9 else ("등대가 켜졌어요!" if port else "노을 포구가 열렸어요!"))
	else:
		_scores()[stage] = maxi(_scores()[stage], rating)
		%ClearCounts.text += "\n최고 기록  " + "★".repeat(_scores()[stage])
	_save_progress()
	next_round.text = "노을 포구로" if stage == 9 and not port else "지도로"
	if first_adventure:
		next_round.text = "내 마을로"


func _advance_round() -> void:
	if stage < 0:
		super()
		return
	_hide_clear_result()
	if part + 1 < _part_count():
		part += 1
		_play_part()
		return
	if stage == 9 and not port:
		port = true
		unlocked = false
		_save_progress()
	_return_to_menu()


func _return_to_menu() -> void:
	if stage < 0:
		super()
		return
	_close_overlay()
	%Layout.hide()
	stage = -1
	mission = ""
	view.goal_icon = null
	view.carriers.clear()
	%Menu.text = "메뉴"
	question.text = "메인 메뉴로 돌아갈까요?"
	$Sky.texture = lake
	$Snow.hide()
	$Snow.emitting = false
	$SkyTint.color = light
	_restore_classic()
	if first_adventure:
		first_adventure = false
		if home.scores.is_empty():
			_show_modes()
		else:
			_open_main_menu()
	else:
		_show_map()
