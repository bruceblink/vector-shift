extends ColorRect
## 复盘覆盖装配菜单。只读取完赛时的快照，再战复用菜单的冲刺入口。
const TimeTrial = preload("res://scripts/core/time_trial.gd")
const Station = preload("res://scripts/world/assembly_station.gd")
const MenuArt = preload("res://scripts/ui/menu_art.gd")
const BAYS := [Station.REBOUND_BAY, Station.CALIBRATION_BAY, Station.SPLIT_BRAKE_BAY]
const INK := Color("EAF3EF")
const MUTED := Color("ABC1C9")
const COOL := Color("76E4CF")
const WARM := Color("F6BF80")

var _entry: Button
var again := Button.new()
var back := Button.new()
var panel := PanelContainer.new()
var rows: Array[HBoxContainer] = []
var total_difference: Label
var status: Label

func _init(trial: TimeTrial, result: TimeTrial.Result, entry: Button) -> void:
	name = "SprintReview"
	_entry = entry
	color = Color("07131BEC")
	mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.theme = MenuArt.dialog_theme()
	panel.add_theme_stylebox_override("panel", MenuArt.dialog_panel(32, 14))
	center.add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 20)
	panel.add_child(stack)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	stack.add_child(header)
	_label(header, tr("Sprint review"), 26, INK).size_flags_horizontal = SIZE_EXPAND_FILL
	_label(header, _time(trial.splits.back()), 34, INK)
	if trial.previous.size() == trial.splits.size():
		total_difference = _difference(header, trial.splits.back() - trial.previous.back())
	var titles := _row(stack)
	_label(titles, tr("Bay"), 15, MUTED, 412)
	_label(titles, tr("This run"), 15, MUTED, 140, true)
	_label(titles, tr("Previous best run"), 15, MUTED, 168, true)
	_label(titles, tr("Difference"), 15, MUTED, 184, true)
	var segments := TimeTrial.durations(trial.splits)
	var previous := TimeTrial.durations(trial.previous)
	for index in range(segments.size()):
		var row := _row(stack)
		rows.append(row)
		_add_bay(row, index, segments[index], segments.max())
		_label(row, _time(segments[index]), 20, INK, 140, true)
		if previous.is_empty():
			_label(row, "—", 18, MUTED, 168, true)
			_label(row, "—", 18, MUTED, 184, true)
		else:
			_label(row, _time(previous[index]), 18, MUTED, 168, true)
			_difference(row, segments[index] - previous[index])
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 14)
	stack.add_child(actions)
	status = _label(actions, "", 17, COOL)
	status.size_flags_horizontal = SIZE_EXPAND_FILL
	if result == TimeTrial.Result.SAVE_FAILED:
		status.text = tr("Personal best could not be saved")
		status.add_theme_color_override("font_color", WARM)
	elif result == TimeTrial.Result.IMPROVED:
		status.text = tr("First clear") if trial.previous.is_empty() else tr("New personal best")
	back.text = "Back to loadout"
	back.pressed.connect(_close)
	again.text = "Race again"
	again.theme_type_variation = "PrimaryButton"
	again.pressed.connect(_entry.pressed.emit, CONNECT_ONE_SHOT)
	for button in [back, again]:
		button.custom_minimum_size = Vector2(180, 46)
		actions.add_child(button)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	MenuArt.link_dialog_controls(back, again)
	again.grab_focus()

# 用实际舱室墙面标识关卡。同样长的最慢分段都保留标记。
func _add_bay(row: HBoxContainer, index: int, duration: int, longest: int) -> void:
	var preview := TextureRect.new()
	preview.texture = Station.dispatch_wall_texture(TimeTrial.SPRINT_ROOMS[index])
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	preview.custom_minimum_size = Vector2(122, 62)
	row.add_child(preview)
	var info := VBoxContainer.new()
	info.custom_minimum_size.x = 274
	info.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(info)
	_label(info, tr(BAYS[index]), 17, INK)
	if duration == longest:
		_label(info, tr("Longest"), 14, WARM)
	var bar := ColorRect.new()
	bar.color = WARM if duration == longest else COOL
	bar.custom_minimum_size = Vector2(246.0 * duration / longest, 3)
	bar.size_flags_horizontal = SIZE_SHRINK_BEGIN
	info.add_child(bar)

func _row(stack: VBoxContainer) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	stack.add_child(row)
	return row

func _label(parent: Control, value: String, font_size: int, tint: Color, width := 0, right := false) -> Label:
	var label := Label.new()
	label.text = value
	label.custom_minimum_size.x = width
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)
	return label

func _time(milliseconds: int) -> String:
	return tr("%.3f s") % (milliseconds / 1000.0)

# 分段差和总差均使用整数毫秒，颜色之外用文字说明快慢。
func _difference(parent: Control, delta: int) -> Label:
	if delta == 0:
		return _label(parent, tr("Even"), 18, MUTED, 184, true)
	var message := tr("%.3f s faster" if delta < 0 else "%.3f s slower") % (absi(delta) / 1000.0)
	return _label(parent, message, 18, COOL if delta < 0 else WARM, 184, true)

func _close() -> void:
	_entry.grab_focus()
	queue_free()

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()
