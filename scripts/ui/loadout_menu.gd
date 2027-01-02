extends Control
## 进入房间前的装备选择。使用原生 Godot 控件，实时显示资源计算结果。
const Driver = preload("res://scripts/equipment/vector_driver.gd")
const Catalog = preload("res://scripts/equipment/equipment_catalog.gd")
const Report = preload("res://scripts/core/playtest_report.gd")
const Unlocks = preload("res://scripts/equipment/station_unlocks.gd")
const Rewards = preload("res://scripts/equipment/station_rewards.gd")
const UpgradeMenu = preload("res://scripts/ui/station_upgrade_menu.gd")
const AudioSettings = preload("res://scripts/ui/audio_settings.gd")
const AudioSettingsPanel = preload("res://scripts/ui/audio_settings_panel.gd")
const MenuArt = preload("res://scripts/ui/menu_art.gd")
const ProgressDialog = preload("res://scripts/ui/station_progress_dialog.gd")
const TimeTrial = preload("res://scripts/core/time_trial.gd")
const TrialButton = preload("res://scripts/ui/trial_button.gd")
const SLOT_ICONS := [MenuArt.IMPULSE, MenuArt.RANGE, MenuArt.REACTION, MenuArt.CAPACITY]
const ACCENT := Color("65DACE")
const INK := Color("DEE5DF")
const MUTED := Color("A8B6BF")
const PANEL := Color("202E39")

signal start_requested(driver: Driver, indices: Array[int])
signal station_requested(driver: Driver, indices: Array[int])
signal station_continue_requested
signal station_discard_requested
signal time_trial_requested(course: TimeTrial.Course)

var initial_indices: Array[int] = [0, 0, 0, 0]
var slot_selectors: Array[OptionButton] = []
var slot_descriptions: Array[Label] = []
var start_button: Button
var station_button: Button
var station_continue_button: Button
var station_discard_button: Button
var time_trial_button: TrialButton
var sprint_button: TrialButton
var intercept_button: TrialButton
var _time_trial_summary: Array[int] = []
var _station_has_suspension := false
var _discard_suspension_armed := false
var language_button: Button
var audio_settings_button: Button
var _audio_settings_panel: AudioSettingsPanel
var audio_settings_path := AudioSettings.PATH
var _completed_summary: Array = []
var reset_button: Button
var preview_stats: Dictionary = {}
var _stats_labels: Dictionary = {}
var _submitted := false
var _run_note: Label
var report_button: Button
var station_report_button: Button
var _station_report: Dictionary = {}
var _reuse_seed_button: Button
var _report_dialog: AcceptDialog
var _report_rows: Array[Dictionary] = []
var _playtest_report: Dictionary = {}
var _report_save_button: Button
var _report_save_status := ""
var _save_detail := ""
var _save_ok := false
var _strategy_note: Label
var _station_progress_label: Label
var _station_progress: Dictionary = {}
var unlocks_button: Button
var _unlocks_dialog: ProgressDialog
var _recent_unlocks: PackedStringArray = []
var _instruction_note: Label
var seed_input: LineEdit
var _seed_label: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	AudioSettings.apply_saved_volume(audio_settings_path)
	_build_interface()
	_apply_indices(initial_indices)
	_refresh_preview()
	slot_selectors[0].grab_focus()

func _build_interface() -> void:
	MenuArt.add_background(self)
	var margins := MarginContainer.new()
	add_child(margins)
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 42)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	margins.add_child(page)
	var heading := HBoxContainer.new()
	page.add_child(heading)
	var title := _add_label(heading, "VECTOR SHIFT  /  LOADOUT", 16, ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	language_button = Button.new()
	language_button.text = "中文 / English"
	language_button.pressed.connect(_toggle_language)
	heading.add_child(language_button)
	audio_settings_button = Button.new()
	audio_settings_button.name = "AudioSettings"
	audio_settings_button.text = tr("AUDIO SETTINGS")
	audio_settings_button.pressed.connect(_open_audio_settings)
	heading.add_child(audio_settings_button)
	station_button = Button.new()
	station_button.text = "ENTER ABANDONED ASSEMBLY STATION  >"
	station_button.pressed.connect(_start.bind(true))
	heading.add_child(station_button)
	var challenges := HBoxContainer.new()
	challenges.add_theme_constant_override("separation", 12)
	page.add_child(challenges)
	_add_label(challenges, "Vector driver", 28, INK).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time_trial_button = TrialButton.new(TimeTrial.Course.CROSSFEED)
	sprint_button = TrialButton.new(TimeTrial.Course.SPRINT)
	intercept_button = TrialButton.new(TimeTrial.Course.INTERCEPT)
	for button in [time_trial_button, sprint_button, intercept_button]:
		button.pressed.connect(time_trial_requested.emit.bind(button.course))
		challenges.add_child(button)
	# 与原操作说明同一行，避免新增纵向空间挤出底部按钮。
	var options := HBoxContainer.new()
	page.add_child(options)
	_instruction_note = _add_label(options, "Select one module per slot, then enter the station or the four-room laboratory.", 16, MUTED)
	_instruction_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed_label = _add_label(options, "Station seed", 15, MUTED)
	seed_input = LineEdit.new()
	seed_input.name = "StationSeed"
	seed_input.placeholder_text = "Random (blank)"
	seed_input.custom_minimum_size.x = 180
	seed_input.clear_button_enabled = true
	seed_input.text_changed.connect(func(_value: String): _refresh_preview())
	options.add_child(seed_input)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 18)
	page.add_child(columns)
	var slots := _make_panel(columns, 1.3)
	var details := _make_panel(columns, 1.0)
	_add_label(slots, "01  /  EQUIPMENT", 17, ACCENT)
	for slot in range(Catalog.SLOT_NAMES.size()):
		_add_slot(slots, slot)
	var telemetry_heading := HBoxContainer.new()
	details.add_child(telemetry_heading)
	var telemetry_title := _add_label(telemetry_heading, "02  /  DRIVER TELEMETRY", 17, ACCENT)
	telemetry_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	unlocks_button = Button.new()
	unlocks_button.text = "Module progression"
	unlocks_button.flat = true
	unlocks_button.add_theme_font_size_override("font_size", 14)
	unlocks_button.pressed.connect(_show_unlocks)
	telemetry_heading.add_child(unlocks_button)
	_add_stats(details)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	page.add_child(footer)
	_run_note = _add_label(footer, "", 15, MUTED)
	_run_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	station_continue_button = Button.new()
	station_continue_button.text = "Continue station run"
	station_continue_button.custom_minimum_size = Vector2(158, 42)
	station_continue_button.pressed.connect(station_continue_requested.emit)
	station_continue_button.hide()
	footer.add_child(station_continue_button)
	station_discard_button = Button.new()
	station_discard_button.text = "Discard saved run"
	station_discard_button.custom_minimum_size = Vector2(150, 42)
	station_discard_button.pressed.connect(_request_discard_suspension)
	station_discard_button.hide()
	footer.add_child(station_discard_button)
	report_button = Button.new()
	report_button.text = "View trial report"
	report_button.custom_minimum_size = Vector2(152, 42)
	report_button.hide()
	report_button.pressed.connect(_show_trial_report)
	footer.add_child(report_button)
	station_report_button = Button.new()
	station_report_button.text = "View station report"
	station_report_button.custom_minimum_size = Vector2(160, 42)
	station_report_button.hide()
	station_report_button.pressed.connect(_show_station_report)
	footer.add_child(station_report_button)
	_report_dialog = AcceptDialog.new()
	_report_dialog.theme = MenuArt.report_theme()
	_report_dialog.get_ok_button().add_theme_color_override("font_color", ACCENT)
	_report_dialog.title = "Motion Laboratory / Trial report"
	_report_dialog.exclusive = true
	add_child(_report_dialog)
	_report_save_button = _report_dialog.add_button("Save JSON locally", true, "save_local_report")
	_reuse_seed_button = _report_dialog.add_button("Use this seed", false, "reuse_station_seed")
	_reuse_seed_button.hide()
	_report_dialog.custom_action.connect(_on_report_action)
	reset_button = Button.new()
	reset_button.text = "Reset modules"
	reset_button.custom_minimum_size = Vector2(142, 42)
	reset_button.pressed.connect(_reset)
	footer.add_child(reset_button)
	start_button = Button.new()
	start_button.text = "ENTER LABORATORY  >"
	start_button.custom_minimum_size = Vector2(234, 42)
	start_button.add_theme_color_override("font_color", ACCENT)
	start_button.pressed.connect(_start)
	footer.add_child(start_button)

# 原生控件随语言更改自动翻译；带数值的文本需按原装配和报告重新格式化。
func _toggle_language() -> void:
	get_node("/root/LanguageSettings").toggle()
	audio_settings_button.text = tr("AUDIO SETTINGS")
	_refresh_preview()
	if not _completed_summary.is_empty():
		set_completion_message(_completed_summary[0], _completed_summary[1], _completed_summary[2])
	if not _time_trial_summary.is_empty():
		set_time_trial_result(_time_trial_summary[0], _time_trial_summary[1], _time_trial_summary[2])
	for button in [time_trial_button, sprint_button, intercept_button]:
		button.refresh()
	_refresh_report_text()
	_refresh_station_progress()

# 主菜单持有一次音量设置面板，关闭后释放临时控件。
func _open_audio_settings() -> void:
	if is_instance_valid(_audio_settings_panel):
		return
	_audio_settings_panel = AudioSettingsPanel.new()
	_audio_settings_panel.storage_path = audio_settings_path
	_audio_settings_panel.closed.connect(_close_audio_settings)
	add_child(_audio_settings_panel)

func _close_audio_settings() -> void:
	if is_instance_valid(_audio_settings_panel):
		_audio_settings_panel.queue_free()
		_audio_settings_panel = null
		audio_settings_button.grab_focus()

func _make_panel(parent: HBoxContainer, ratio: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = ratio
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.border_color = Color("405965")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 20
	style.content_margin_right = 20
	style.content_margin_top = 18
	style.content_margin_bottom = 18
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	panel.add_child(stack)
	return stack

func _add_label(parent: Control, value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _add_slot(parent: VBoxContainer, slot: int) -> void:
	# 槽位图标与实际槽位对应，保持原生下拉框和原有键盘焦点。
	var heading := HBoxContainer.new()
	parent.add_child(heading)
	var icon := TextureRect.new()
	icon.texture = SLOT_ICONS[slot]
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(22, 18)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_child(icon)
	_add_label(heading, Catalog.SLOT_NAMES[slot], 14, MUTED)
	var selector := OptionButton.new()
	selector.custom_minimum_size.y = 34
	selector.add_item("No module")
	for module in Catalog.options_for(slot):
		selector.add_item(module.display_name)
	selector.item_selected.connect(_on_slot_selected)
	parent.add_child(selector)
	slot_selectors.append(selector)
	var description := _add_label(parent, "", 13, MUTED)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size.y = 20
	slot_descriptions.append(description)

func _add_stats(parent: VBoxContainer) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 8)
	parent.add_child(grid)
	var rows := [
		["impulse_strength", "Impulse strength"], ["max_distance", "Control range"],
		["max_mass", "Mass limit"], ["max_energy", "Energy capacity"],
		["redirect_cost_scale", "Redirect cost factor"], ["reaction_refund_ratio", "Impact refund"],
		["reserve_energy", "Room reserve"], ["reserve_rate", "Reserve / second"],
	]
	for row in rows:
		var label := _add_label(grid, row[1], 17, MUTED)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var number := _add_label(grid, "", 18, INK)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_stats_labels[row[0]] = number
	_strategy_note = _add_label(parent, "", 15, ACCENT)
	_strategy_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# 独立记录不挤占底部开始按钮或实验室报告入口。
	_station_progress_label = _add_label(parent, "", 15, MUTED)
	_station_progress_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_unlocks_dialog = ProgressDialog.new()
	add_child(_unlocks_dialog)

func set_station_progress(result: Dictionary) -> void:
	_station_progress = result.duplicate(true)
	_refresh_station_progress()
	_refresh_preview()

# 入口复核失败时恢复按钮，不丢失玩家选择或实验室入口。
func reject_station_start(result: Dictionary) -> void:
	_submitted = false
	set_station_progress(result)

# 暂存只占用装配站入口，实验室和普通装备选择仍可使用。
func set_station_suspension(result: Dictionary) -> void:
	var readable: bool = result.ok and not result.checkpoint.is_empty()
	_station_has_suspension = readable or not result.ok
	_discard_suspension_armed = false
	station_continue_button.visible = readable
	station_discard_button.visible = _station_has_suspension
	station_discard_button.text = "Discard saved run"
	_run_note.text = ""
	if _station_has_suspension:
		_run_note.text = "Station run saved." if readable else "Saved station run could not be read."
	_refresh_preview()

func _request_discard_suspension() -> void:
	if _discard_suspension_armed:
		station_discard_requested.emit()
		return
	_discard_suspension_armed = true
	station_discard_button.text = "Confirm discard"

func show_suspension_error(message: String) -> void:
	_run_note.text = message

func _refresh_station_progress() -> void:
	if _station_progress.is_empty():
		return
	if not _station_progress.get("ok", false):
		_recent_unlocks.clear()
	unlocks_button.text = "Module progression" if _recent_unlocks.is_empty() else "New module unlocked"
	unlocks_button.add_theme_color_override("font_color", MUTED if _recent_unlocks.is_empty() else ACCENT)
	if not _station_progress.get("ok", false):
		_station_progress_label.text = tr("Station record unavailable or not saved.")
		return
	var record: Dictionary = _station_progress.record
	if record.completed_runs == 0:
		_station_progress_label.text = tr("Station record: no completed runs.")
	else:
		_station_progress_label.text = tr("Station record: %d clears | Best %.1f s") % [record.completed_runs, float(record.best_simulation_ms) / 1000.0]
	var next := Unlocks.next_unlock(_station_progress)
	_station_progress_label.text += "\n" + (tr("All station modules unlocked.") if next.is_empty() else tr("Next unlock: %s (%d clears)") % [tr(next.name), next.required])

# 进度面板从同一份通关记录和装备目录读取状态，不创建独立存档。
func _show_unlocks() -> void:
	_unlocks_dialog.open(_station_progress, _station_progress_label.text, _recent_unlocks)

# 主场景重新读取并验证输入，不信任按钮禁用状态。
func selected_station_seed() -> int:
	return Rewards.parse_seed(seed_input.text)

func selected_indices() -> Array[int]:
	var indices: Array[int] = []
	for selector in slot_selectors:
		indices.append(selector.selected)
	return indices

func _apply_indices(indices: Array[int]) -> void:
	for i in range(slot_selectors.size()):
		var index := indices[i] if i < indices.size() else 0
		slot_selectors[i].select(clampi(index, 0, slot_selectors[i].item_count - 1))

func _on_slot_selected(_index: int) -> void:
	_refresh_preview()

func _refresh_preview() -> void:
	var indices := selected_indices()
	var driver := Catalog.build(indices)
	preview_stats = driver.snapshot() if driver != null else {}
	start_button.disabled = _submitted or preview_stats.is_empty()
	var required := Unlocks.required_for_selection(indices)
	var clears := Unlocks.completed_runs(_station_progress)
	var station_allowed := required >= 0 and clears >= required
	var seed_valid := selected_station_seed() != Rewards.INVALID_SEED
	station_button.disabled = start_button.disabled or not station_allowed or not seed_valid or _station_has_suspension
	_seed_label.text = tr("Station seed" if seed_valid else "Invalid seed")
	_seed_label.add_theme_color_override("font_color", MUTED if seed_valid else Color("FFB084"))
	seed_input.tooltip_text = tr("Blank for random, or enter 0–2147483647 (up to 10 digits).")
	station_button.tooltip_text = ("" if station_allowed else tr("Unlock selected modules in the station or test them in the laboratory.")) if seed_valid else seed_input.tooltip_text
	# 复用原有单行操作提示，避免多个锁定模块挤出底部入口。
	if station_allowed:
		_instruction_note.text = "Select one module per slot, then enter the station or the four-room laboratory."
	elif required < 0:
		_instruction_note.text = tr("Selected modules are laboratory only.")
	else:
		_instruction_note.text = tr("Station requires %d clears for this loadout. Laboratory remains open.") % required
	_update_strategy_note()
	for i in range(slot_descriptions.size()):
		var selected := indices[i]
		var options := Catalog.options_for(i)
		slot_descriptions[i].text = "Standard parameters" if selected <= 0 else Catalog.describe(options[selected - 1])
		# 下拉列表提示每个模块的条件，但仍允许在实验室选择全部模块。
		var selector := slot_selectors[i]
		selector.tooltip_text = ""
		for option_index in range(options.size()):
			var threshold := Unlocks.required_clears(options[option_index].module_id)
			var hint := ""
			if threshold < 0 or threshold > clears:
				hint = tr("Laboratory only") if threshold < 0 else tr("Station unlock: %d clears") % threshold
			selector.get_popup().set_item_tooltip(option_index + 1, hint)
			if selected == option_index + 1:
				selector.tooltip_text = hint
	for key in _stats_labels:
		var label: Label = _stats_labels[key]
		if preview_stats.is_empty():
			label.text = "--"
			continue
		match key:
			"max_distance":
				label.text = "%d px" % roundi(float(preview_stats[key]))
			"reaction_refund_ratio":
				label.text = "%d%%" % roundi(float(preview_stats[key]) * 100.0)
			"max_mass":
				label.text = "%.2f" % float(preview_stats[key])
			"redirect_cost_scale":
				label.text = "%.3f" % float(preview_stats[key])
			_:
				label.text = "%.0f" % float(preview_stats[key])

# 提示来自有效装备参数，而不是硬编码某个模块索引。
func _update_strategy_note() -> void:
	if preview_stats.is_empty():
		_strategy_note.text = "Invalid configuration."
		return
	var notes: PackedStringArray = []
	if float(preview_stats.impulse_strength) > Driver.BASE_IMPULSE:
		notes.append(tr("More speed raises redirect cost. Return light enemy shots."))
	else:
		notes.append(tr("Build motion, then redirect only as needed."))
	if float(preview_stats.max_distance) < Driver.BASE_RANGE:
		notes.append(tr("Short range: approach before locking."))
	elif float(preview_stats.max_distance) > Driver.BASE_RANGE:
		notes.append(tr("Use the extended range to lock earlier."))
	_strategy_note.text = " ".join(notes)

func _reset() -> void:
	_apply_indices([0, 0, 0, 0])
	_refresh_preview()

# 两个入口共用当前装配和重复提交保护。
func _start(station: bool = false) -> void:
	if _submitted:
		return
	var indices := selected_indices()
	var driver := Catalog.build(indices)
	if driver == null or (station and (not Unlocks.allows(indices, _station_progress) or selected_station_seed() == Rewards.INVALID_SEED)):
		_refresh_preview()
		return
	_submitted = true
	start_button.disabled = true
	station_button.disabled = true
	if station:
		station_requested.emit(driver, indices)
	else:
		start_requested.emit(driver, indices)


# 仅完成整轮后显示结果；下一次进入仍为新一轮实验。
func set_completion_message(completed: int, elapsed: float, retries: int) -> void:
	_completed_summary = [completed, elapsed, retries]
	_run_note.text = tr("TRIAL COMPLETE  /  %d of 4  |  %.1f s  |  Retries %d") % [completed, elapsed, retries]
	_run_note.add_theme_color_override("font_color", ACCENT)

func set_abandoned_message() -> void:
	_run_note.text = "TRIAL ABANDONED  /  Start a new trial."

func set_time_trial_best(milliseconds: int, sprint_ms: int = 0, intercept_ms: int = 0) -> void:
	time_trial_button.refresh(milliseconds)
	sprint_button.refresh(sprint_ms)
	intercept_button.refresh(intercept_ms)

func set_time_trial_result(milliseconds: int, result: TimeTrial.Result, course: TimeTrial.Course) -> void:
	_time_trial_summary.assign([milliseconds, result, course])
	_run_note.text = tr(TrialButton.RESULTS[course]) % (milliseconds / 1000.0)
	if result == TimeTrial.Result.IMPROVED:
		_run_note.text += "  |  " + tr("New personal best")
	elif result == TimeTrial.Result.SAVE_FAILED:
		_run_note.text += "  |  " + tr("Personal best could not be saved")
	_run_note.add_theme_color_override("font_color", ACCENT)

# 装配站独立结算，不生成实验室四房间报告。
func set_station_complete(progress: Dictionary) -> void:
	_run_note.text = "STATION ONLINE  /  Gantry Warden disabled."
	_run_note.add_theme_color_override("font_color", ACCENT)
	# 每次成功结算只增加一次通关数，因此等于新次数的条件是本轮刚解锁的模块。
	if progress.get("ok", false):
		var clears := Unlocks.completed_runs(progress)
		for module in Catalog.MODULES:
			if Unlocks.required_clears(module.module_id) == clears:
				_recent_unlocks.append(module.display_name)
	set_station_progress(progress)


# 仅展示本次已完成试验的独立数值快照，重新装配不改变报告。
func set_trial_report(rows: Array[Dictionary]) -> void:
	_report_rows.assign(rows.duplicate(true))
	report_button.visible = _report_rows.size() == 4

func get_trial_report() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	copy.assign(_report_rows.duplicate(true))
	return copy

func set_playtest_report(report: Dictionary) -> void:
	_playtest_report = report.duplicate(true)
	_report_save_status = ""
	_save_detail = ""

func get_playtest_report() -> Dictionary:
	return _playtest_report.duplicate(true)

# 仅保留本次完成的独立快照；选择新装备不能改写它。
func set_station_report(report: Dictionary) -> void:
	_station_report = report.duplicate(true)
	station_report_button.visible = _station_report.get("kind") == "station" and _station_report.get("rooms", []).size() == 3
	_report_save_status = ""
	_save_detail = ""

func get_station_report() -> Dictionary:
	return _station_report.duplicate(true)

func _on_report_action(action: StringName) -> void:
	if action == &"reuse_station_seed" and not _station_report.is_empty():
		# 只填入种子，不自动开始、不恢复装备或跨越解锁限制。
		seed_input.text = str(_station_report.seed)
		_refresh_preview()
		_report_dialog.hide()
		return
	if action != &"save_local_report":
		return
	var result := Report.save_station_local(_station_report) if not _station_report.is_empty() else Report.save_local(_playtest_report)
	if result.ok:
		_save_detail = String(result.path).get_file()
		_report_save_button.tooltip_text = String(result.path)
	else:
		_save_detail = String(result.error)
	_save_ok = result.ok
	_refresh_report_text()

func _show_trial_report() -> void:
	_report_save_button.disabled = _playtest_report.is_empty()
	_reuse_seed_button.hide()
	_refresh_report_text()
	_report_dialog.popup_centered(Vector2i(760, 430))

func _show_station_report() -> void:
	_report_dialog.title = "Assembly station / Run report"
	_report_save_button.disabled = _station_report.is_empty()
	_reuse_seed_button.show()
	_refresh_report_text()
	_report_dialog.popup_centered(Vector2i(820, 520))

func _refresh_report_text() -> void:
	var lines: PackedStringArray = [tr("Room departure snapshots / simulation time")]
	var report := _station_report if not _station_report.is_empty() else _playtest_report
	if not report.is_empty():
		lines.append(tr("Wall time %.2f s  |  Paused %.2f s  |  Simulation %.2f s") % [report.wall_seconds, report.paused_wall_seconds, report.simulation_seconds])
		lines.append(tr("Build: %s") % String(report.build.source_commit))
		lines.append(tr("Local JSON only. No report is sent automatically."))
	if not _station_report.is_empty():
		_append_station_report_lines(lines, report)
	var rows: Array = report.get("rooms", _report_rows)
	for row in rows:
		lines.append("\n" + tr("%02d  %s  |  %.2f s  |  Retries %d") % [row.room, tr(row.name), row.seconds, row.retries])
		lines.append(tr("Hull %.1f / 100   Energy %.1f / %.0f   Reserve %.1f   Chain %d") % [row.hull, row.energy, row.capacity, row.reserve, row.chain])
	if not _save_detail.is_empty():
		_report_save_status = tr("Saved locally: %s") % _save_detail if _save_ok else tr("Save failed: %s") % tr(_save_detail)
		lines.append("\n" + _report_save_status)
	_report_dialog.dialog_text = "\n".join(lines)

# 使用报告中的真实路线、奖励顺序和进度结果，按当前语言格式化。
func _append_station_report_lines(lines: PackedStringArray, report: Dictionary) -> void:
	lines.append(tr("Run seed: %d") % report.seed)
	lines.append(tr("Route: %s") % tr(report.rooms[1].name))
	var upgrades: PackedStringArray = []
	for id in report.upgrades:
		upgrades.append(tr(UpgradeMenu.TITLES[Driver.Upgrade[String(id).to_upper()]]))
	lines.append(tr("Upgrades: %s") % " + ".join(upgrades))
	var statuses := {"disabled": "Contract not selected", "fulfilled": "Contract fulfilled", "failed": "Contract failed"}
	lines.append(tr(statuses[report.contract]))
	lines.append(tr("Station progress saved." if report.progress_saved else "Station progress not saved."))
