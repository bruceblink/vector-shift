extends Control
## 在甲板下方显示总用时和当前舱的累计目标。计时只由主场景推进。
const TimeTrial = preload("res://scripts/core/time_trial.gd")
const ONLINE := Color("65DACE")
const WARM := Color("EDBA78")
const MUTED := Color("ACBDC7")
var _timer := Label.new()
var _pace := Label.new()
var _target_ms := 0
var _stage: int
var _count: int
var _cleared := false

func _init(trial: TimeTrial, index: int) -> void:
	name = "TrialClock"
	position = Vector2(48, 638)
	size = Vector2(288, 64)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage = index
	_count = TimeTrial.SPRINT_ROOMS.size() if trial.sprint else 1
	_timer.add_theme_font_size_override("font_size", 21)
	_timer.add_theme_color_override("font_color", Color("EDF5F3"))
	add_child(_timer)
	_pace.add_theme_font_size_override("font_size", 16)
	_pace.add_theme_color_override("font_color", MUTED)
	_pace.position = Vector2(0, 28)
	add_child(_pace)
	if trial.previous.size() == _count and trial.previous[index] > 0:
		_target_ms = trial.previous[index]
		_pace.text = tr("Target  %.3f s") % (_target_ms / 1000.0)

func set_time(seconds: float) -> void:
	_timer.text = tr("TIME  %.3f s") % seconds

# 以同一轮最佳在当前舱的累计时间比较，文字与颜色同时表示快慢。
func show_split(milliseconds: int) -> void:
	_cleared = true
	var difference := milliseconds - _target_ms
	if _target_ms <= 0:
		_pace.text = tr("COMPLETE")
	elif difference == 0:
		_pace.text = tr("On pace")
	elif difference < 0:
		_pace.text = tr("%.3f s ahead") % (-difference / 1000.0)
	else:
		_pace.text = tr("%.3f s behind") % (difference / 1000.0)
	_pace.add_theme_color_override("font_color", WARM if _target_ms > 0 and difference > 0 else ONLINE)
	queue_redraw()

# 各段表示舱位，亮起表示已清场，暖色短线标记当前舱。
func _draw() -> void:
	var stride := (size.x + 10.0) / _count
	for index in range(_count):
		var start := Vector2(index * stride, 58)
		var end := start + Vector2(stride - 10.0, 0)
		var color := Color("3C505C")
		if index < _stage or (index == _stage and _cleared):
			color = ONLINE
		elif index == _stage:
			color = WARM
		draw_line(start, end, Color(color, 0.12), 9.0, true)
		draw_line(start, end, color, 3.0, true)
