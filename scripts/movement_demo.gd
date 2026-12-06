extends ColorRect

signal closed

const Board = preload("res://scripts/board.gd")
const View = preload("res://scripts/board_view.gd")

var playback: Tween
var playback_time := 0.0

@onready var ice: View = %DemoIce
@onready var sliders: Array[HSlider] = [%Acceleration, %Braking, %Blur, %IceSpray]
@onready var values: Array[Label] = [%AccelerationValue, %BrakingValue, %BlurValue, %IceSprayValue]


func _ready() -> void:
	ice.board = Board.new([".........", ".........", ".........", ".........",
		".........", ".........", "........."])
	ice.positions = PackedInt32Array([48])
	ice.locked = true
	for slider in sliders:
		slider.value_changed.connect(_update_tuning)
	%DemoBack.pressed.connect(func(): closed.emit())
	%PlayHorizontal.pressed.connect(_play.bind(true))
	%PlayVertical.pressed.connect(_play.bind(false))
	%ResetMotion.pressed.connect(_reset_tuning)
	%IceSize.value_changed.connect(_update_ice_size)
	for i in range(1, 11):
		%PlaybackRate.add_item("%.1f배 이동" % (i / 10.0))
	%PlaybackRate.item_selected.connect(_set_playback_rate)
	%EffectPreview.item_selected.connect(_preview_effects)
	%Timeline.value_changed.connect(_seek)
	%PausePlayback.pressed.connect(_toggle_pause)
	_prepare_route(true)
	_update_pause_button()
	%PlayHorizontal.grab_focus()


func fit_area(area: Rect2) -> void:
	var landscape := area.size.x > area.size.y
	%Body.vertical = not landscape
	var width := minf(1080.0 if landscape else 720.0, area.size.x)
	%DemoContent.position = Vector2(area.get_center().x - width * 0.5, area.position.y)
	%DemoContent.size = Vector2(width, area.size.y)


func set_tuning(tuning: Vector4) -> void:
	for i in sliders.size():
		sliders[i].set_value_no_signal(tuning[i] * 100.0)
	_update_tuning(0.0)


func set_ice_spray_scale(value: float) -> void:
	%IceSize.set_value_no_signal(value)
	_update_ice_size(%IceSize.value)


func set_preview_speed(rate: float) -> void:
	var index := clampi(roundi(rate * 10.0) - 1, 0, 9)
	%PlaybackRate.select(index)
	_set_playback_rate(index)


func _reset_tuning() -> void:
	set_tuning(View.DEFAULT_MOTION_TUNING)
	set_ice_spray_scale(View.DEFAULT_ICE_SPRAY_SCALE)


func _update_ice_size(value: float) -> void:
	ice.ice_spray_scale = value
	%IceSizeValue.text = "%.1f배" % value
	ice.queue_redraw()


func _update_tuning(_value: float) -> void:
	var tuning := Vector4.ZERO
	for i in sliders.size():
		values[i].text = "%d%%" % int(sliders[i].value)
		tuning[i] = sliders[i].value / 100.0
	ice.motion_tuning = tuning
	_set_frame(playback_time)


func _prepare_route(horizontal: bool) -> void:
	var direction := 1 if horizontal else 0
	var start := 48 if horizontal else 100
	var finish := 56 if horizontal else 4
	if ice.positions[0] == finish:
		start = finish
		direction = (direction + 2) % 4
	ice.positions[0] = start
	var route: PackedInt32Array = ice.board.trace(ice.positions, 0, direction)
	ice.prepare_slide(0, route)
	_set_frame(0.0)


func _play(horizontal: bool) -> void:
	_stop_playback()
	_prepare_route(horizontal)
	_resume_playback()


func _set_frame(time: float) -> void:
	playback_time = time
	ice.set_slide_frame(time, ice.motion_tuning.x, ice.motion_tuning.y, ice.slide_speed)
	ice.positions[0] = ice.motion_path[-1] if time >= 1.0 else ice.motion_path[0]
	%Timeline.set_value_no_signal(time)
	%TimelineValue.text = "%d%%" % roundi(time * 100.0)
	var phase := "일정 속도"
	if time <= 0.0 or time >= 1.0:
		phase = "정지"
	elif time < ice.motion_tuning.x:
		phase = "가속"
	elif time > 1.0 - ice.motion_tuning.y:
		phase = "감속"
	%SpeedReadout.text = "%s · %.1f칸/초" % [phase, ice.motion_speed]


func _seek(time: float) -> void:
	_stop_playback()
	_set_frame(time)
	_update_pause_button()


func _stop_playback() -> void:
	if playback != null:
		playback.kill()
		playback = null


func _resume_playback() -> void:
	playback = create_tween().set_speed_scale(ice.slide_speed)
	playback.tween_method(_set_frame, playback_time, 1.0, ice.motion_duration * (1.0 - playback_time))
	playback.finished.connect(func():
		playback = null
		_update_pause_button()
	)
	_update_pause_button()


func _toggle_pause() -> void:
	if playback == null:
		_resume_playback()
	elif playback.is_running():
		playback.pause()
	else:
		playback.play()
	_update_pause_button()


func _update_pause_button() -> void:
	%PausePlayback.disabled = playback_time >= 1.0
	%PausePlayback.text = "일시정지" if playback != null and playback.is_running() else "계속 재생"


func _set_playback_rate(index: int) -> void:
	ice.slide_speed = (index + 1) / 10.0
	if playback != null:
		playback.set_speed_scale(ice.slide_speed)
	_set_frame(playback_time)


func _preview_effects(index: int) -> void:
	ice.show_motion_blur = index in [0, 1]
	ice.show_ice_spray = index in [0, 2]
	ice.queue_redraw()
