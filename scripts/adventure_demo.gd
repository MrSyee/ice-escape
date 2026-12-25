extends "res://scripts/game.gd"

const World := preload("res://scripts/snow_village.gd")
var progress_path := "user://adventure-demo.cfg"
var stage := -1
var unlocked := false
@onready var home = $Home
@onready var map = $Map
@onready var lake: Texture2D = $Sky.texture
@onready var light: Color = $SkyTint.color
@onready var question: Label = %ReturnDialog/Center/Card/Inset/Content/Title


func _ready() -> void:
	move_child($Snow, $Layout.get_index())
	resized.connect(_fit_snow)
	_fit_snow()
	super()
	var config := ConfigFile.new()
	if config.load(progress_path) == OK:
		home.scores = config.get_value(World.NAME, "stars", [])
		home.placed = config.get_value("home", "decorations", {})
	home.changed.connect(_save_progress)
	home.adventure.connect(_show_map)
	home.modes.connect(_show_modes)
	map.enter_stage.connect(_play_stage)
	map.go_home.connect(_open_main_menu)
	var back := Button.new()
	back.text = "내 마을로"
	back.pressed.connect(_open_main_menu)
	%ClassicMode.get_parent().add_child(back)
	%ClassicMode.visibility_changed.connect(func(): back.visible = %ClassicMode.visible)


func _fit_snow() -> void:
	$Snow.position = Vector2(size.x / 2, 0)
	$Snow.emission_rect_extents = Vector2(size.x * 0.7, 120)


func _save_progress() -> void:
	var config := ConfigFile.new()
	config.set_value(World.NAME, "stars", home.scores)
	config.set_value("home", "decorations", home.placed)
	if config.save(progress_path) != OK:
		push_error("모험 기록을 저장할 수 없어요.")


func _open_main_menu() -> void:
	%MainMenu.hide()
	map.hide()
	home.refresh()


func _show_modes() -> void:
	home.hide()
	%MainMenu.show()
	%MainMenu/Center.show()
	_show_classic_menu(false)


func _show_map() -> void:
	home.hide()
	map.open(home.scores, unlocked)
	unlocked = false


func _play_stage(index: int) -> void:
	if index < 0 or index > home.scores.size() or index >= World.STAGES.size():
		return
	_save_classic()
	stage = index
	original = true
	board_number = 0
	view.show_goal_candidates = false
	map.hide()
	$Sky.texture = World.BACKGROUND
	$Snow.show()
	$Snow.emitting = true
	$SkyTint.color = Color(World.STAGES[index][3])
	%Menu.text = "지도"
	question.text = "눈꽃 마을 지도로 돌아갈까요?"
	_show_game()
	var round_data := World.puzzle(index)
	view.selected = round_data.puzzle.goal_piece
	_open_round(round_data)


func _refresh_round_hud() -> void:
	super()
	if stage >= 0:
		%Round.text = "%d / 10" % (stage + 1)
		%Goal.text = World.STAGES[stage][0]


func _show_clear_result() -> void:
	super()
	if stage < 0:
		return
	var earned := 3 if moves <= minimum else (2 if moves <= minimum + 5 else 1)
	if stage == home.scores.size():
		home.scores.append(earned)
		unlocked = true
		if stage in [0, 4, 9]:
			home.message("새 친구가 마을에 왔어요!")
		%ClearCounts.text += "\n물고기 +10   ·   " + ("시계탑의 종이 울렸어요!" if stage == 9 else "다음 길이 열렸어요!")
	else:
		home.scores[stage] = maxi(home.scores[stage], earned)
		%ClearCounts.text += "\n최고 기록  " + "★".repeat(home.scores[stage])
	_save_progress()
	next_round.text = "지도로"


func _advance_round() -> void:
	if stage < 0:
		super()
		return
	_hide_clear_result()
	_return_to_menu()


func _return_to_menu() -> void:
	if stage < 0:
		super()
		return
	_close_overlay()
	%Layout.hide()
	stage = -1
	%Menu.text = "메뉴"
	question.text = "메인 메뉴로 돌아갈까요?"
	$Sky.texture = lake
	$Snow.hide()
	$Snow.emitting = false
	$SkyTint.color = light
	_restore_classic()
	_show_map()
