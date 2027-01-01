extends SceneTree
## 验证独立音效总线、音量保存、模态输入和实际界面操作。
const Settings = preload("res://scripts/ui/audio_settings.gd")
const AudioPanel = preload("res://scripts/ui/audio_settings_panel.gd")
const MenuScene = preload("res://scenes/ui/loadout_menu.tscn")
const PauseLayer = preload("res://scripts/ui/trial_pause.gd")
const Catalog = preload("res://scripts/equipment/equipment_catalog.gd")
const Route = preload("res://scripts/world/laboratory_route.gd")
const TEST_PATH := "user://audio_settings_smoke.cfg"
const FAILED_SAVE_PATH := "user://audio_settings_smoke.cfg/nested.cfg"

var _failed := false

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> bool:
	if not condition:
		_failed = true
		push_error(message)
	return condition

func _run() -> void:
	var locale_before := TranslationServer.get_locale()
	var master_index := AudioServer.get_bus_index("Master")
	var master_volume_before := AudioServer.get_bus_volume_db(master_index)
	var original_sfx_index := AudioServer.get_bus_index(Settings.BUS_NAME)
	var original_sfx_volume := AudioServer.get_bus_volume_db(original_sfx_index) if original_sfx_index >= 0 else 0.0
	var original_sfx_muted := AudioServer.is_bus_mute(original_sfx_index) if original_sfx_index >= 0 else false
	var path := ProjectSettings.globalize_path(TEST_PATH)
	DirAccess.remove_absolute(path)
	if not await _check_persistence(master_volume_before):
		_finish(locale_before, original_sfx_index, original_sfx_volume, original_sfx_muted, master_index, master_volume_before, path)
		quit(1)
		return
	if not await _check_bilingual_panels():
		_finish(locale_before, original_sfx_index, original_sfx_volume, original_sfx_muted, master_index, master_volume_before, path)
		quit(1)
		return
	if not await _check_menu_entry():
		_finish(locale_before, original_sfx_index, original_sfx_volume, original_sfx_muted, master_index, master_volume_before, path)
		quit(1)
		return
	if not await _check_paused_entry():
		_finish(locale_before, original_sfx_index, original_sfx_volume, original_sfx_muted, master_index, master_volume_before, path)
		quit(1)
		return
	_finish(locale_before, original_sfx_index, original_sfx_volume, original_sfx_muted, master_index, master_volume_before, path)
	if not _failed:
		print("P5_AUDIO_SETTINGS_SMOKE_OK")
	quit(1 if _failed else 0)

# 缺失或损坏设置回到默认；音量作用于独立 SFX 总线，保存失败仍可临时调节。
func _check_persistence(master_volume_before: float) -> bool:
	if not _check(is_equal_approx(Settings.load_volume(TEST_PATH), Settings.DEFAULT_VOLUME), "缺失设置必须使用默认音量"):
		return false
	var invalid := ConfigFile.new()
	invalid.set_value("audio", "sfx_volume", "loud")
	if not _check(invalid.save(TEST_PATH) == OK, "测试数据必须能写入"):
		return false
	if not _check(is_equal_approx(Settings.load_volume(TEST_PATH), Settings.DEFAULT_VOLUME), "非法音量必须使用默认值"):
		return false
	var preserved := ConfigFile.new()
	if not _check(preserved.load(TEST_PATH) == OK and preserved.get_value("audio", "sfx_volume") == "loud", "读取非法设置不得自动覆盖文件"):
		return false
	if not _check(Settings.save_volume(0.35, TEST_PATH), "有效音量必须能保存并应用"):
		return false
	if not _check(is_equal_approx(Settings.load_volume(TEST_PATH), 0.35), "重启加载必须还原保存音量"):
		return false
	var saved := ConfigFile.new()
	if not _check(saved.load(TEST_PATH) == OK and saved.get_sections().size() == 1, "设置文件只能有音效设置段"):
		return false
	var audio_keys := saved.get_section_keys("audio")
	if not _check(audio_keys.size() == 1 and audio_keys[0] == "sfx_volume", "设置文件只保存音效音量"):
		return false
	var sfx_index := AudioServer.get_bus_index(Settings.BUS_NAME)
	var master_index := AudioServer.get_bus_index("Master")
	if not _check(sfx_index >= 0 and sfx_index != master_index, "音量设置必须创建独立 SFX 总线"):
		return false
	if not _check(AudioServer.get_bus_send(sfx_index) == "Master", "SFX 总线必须输出到 Master"):
		return false
	if not _check(is_equal_approx(AudioServer.get_bus_volume_db(sfx_index), linear_to_db(0.35)), "保存音量必须即时应用到 SFX 输出"):
		return false
	if not _check(is_equal_approx(AudioServer.get_bus_volume_db(master_index), master_volume_before), "调节音效不得改变 Master 音量"):
		return false
	if not _check(Settings.save_volume(0.0, TEST_PATH) and is_equal_approx(AudioServer.get_bus_volume_db(sfx_index), Settings.MINIMUM_VOLUME_DB), "零音量必须静音并可保存"):
		return false
	if not _check(AudioServer.is_bus_mute(sfx_index), "零音量必须将 SFX 总线精确静音"):
		return false
	if not _check(not Settings.save_volume(0.25, FAILED_SAVE_PATH), "不可写入的路径必须报告保存失败"):
		return false
	if not _check(is_equal_approx(Settings.load_volume(TEST_PATH), 0.0), "保存失败不得改写原设置"):
		return false
	if not _check(is_equal_approx(AudioServer.get_bus_volume_db(sfx_index), linear_to_db(0.25)), "保存失败时滑块值仍应作用于当前运行"):
		return false
	if not _check(not AudioServer.is_bus_mute(sfx_index), "非零音量必须恢复 SFX 总线输出"):
		return false
	return _check(not Settings.save_volume(INF, TEST_PATH), "非有限音量必须拒绝")

# 面板在中英文下均完整显示，并从设置总线读取当前音量。
func _check_bilingual_panels() -> bool:
	for language in ["en", "zh_CN"]:
		TranslationServer.set_locale(language)
		var panel := AudioPanel.new()
		panel.storage_path = TEST_PATH
		root.add_child(panel)
		await process_frame
		await process_frame
		var expected_title := "AUDIO SETTINGS" if language == "en" else "音效设置"
		var expected_label := "Sound effects" if language == "en" else "音效"
		var expected_off := "Off" if language == "en" else "关闭"
		var expected_close := "CLOSE" if language == "en" else "关闭"
		if not _check(panel.title_label.text == expected_title, language + " 标题翻译错误"):
			panel.queue_free()
			return false
		if not _check(panel.sound_effects_label.text == expected_label, language + " 音效标签翻译错误"):
			panel.queue_free()
			return false
		var bounds := root.get_visible_rect()
		if not _check(bounds.encloses(panel.dialog_panel.get_global_rect()) and panel.dialog_panel.get_global_rect().encloses(panel.volume_slider.get_global_rect()), language + " 面板控件必须完整位于窗口内"):
			panel.queue_free()
			return false
		panel.volume_slider.value = 0.0
		await process_frame
		if not _check(panel.volume_value.text == expected_off, language + " 静音状态翻译错误"):
			panel.queue_free()
			return false
		if not _check(panel.close_button.text == expected_close and bounds.encloses(panel.close_button.get_global_rect()), language + " 关闭按钮未显示或超出窗口"):
			panel.queue_free()
			return false
		panel.queue_free()
		await process_frame
	return true

# 通过真实鼠标和键盘输入操作主菜单入口、滑块及 Escape 关闭。
func _check_menu_entry() -> bool:
	TranslationServer.set_locale("en")
	if not Settings.save_volume(0.35, TEST_PATH):
		return _check(false, "菜单输入测试必须先写入 35% 音量")
	var menu := MenuScene.instantiate()
	menu.audio_settings_path = TEST_PATH
	root.add_child(menu)
	await process_frame
	if not _check(menu.audio_settings_button.text == "AUDIO SETTINGS", "装配菜单必须显示音效设置入口"):
		menu.queue_free()
		return false
	await _click(menu.audio_settings_button)
	await process_frame
	var panel: Control = menu._audio_settings_panel
	if not _check(is_instance_valid(panel), "装配菜单的真实点击必须打开音量设置"):
		menu.queue_free()
		return false
	if not _check(is_equal_approx(panel.volume_slider.value, 35.0) and panel.volume_value.text == "35%" and is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(Settings.BUS_NAME)), linear_to_db(0.35)), "首次打开必须从指定路径读取 35% 并应用到 SFX 总线"):
		menu.queue_free()
		return false
	if not _check(root.get_visible_rect().encloses(panel.dialog_panel.get_global_rect()), "音量设置面板必须位于窗口内"):
		menu.queue_free()
		return false
	await _click(menu.language_button)
	if not _check(TranslationServer.get_locale() == "en", "模态面板必须拦截底层菜单鼠标输入"):
		menu.queue_free()
		return false
	var starting_value: float = panel.volume_slider.value
	await _press_key(KEY_RIGHT)
	if not _check(panel.volume_slider.value > starting_value and is_equal_approx(Settings.load_volume(TEST_PATH), panel.volume_slider.value / 100.0), "方向键必须调节滑块并保存设置"):
		menu.queue_free()
		return false
	if not _check(panel.save_status.text == "Saved on this device." and panel.volume_value.text == "%d%%" % roundi(panel.volume_slider.value), "滑块必须显示当前音量及保存状态"):
		menu.queue_free()
		return false
	var persisted_before_failure := Settings.load_volume(TEST_PATH)
	panel.storage_path = FAILED_SAVE_PATH
	await _press_key(KEY_RIGHT)
	if not _check(panel.save_status.text == "Could not save audio settings." and is_equal_approx(Settings.load_volume(TEST_PATH), persisted_before_failure) and is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(Settings.BUS_NAME)), linear_to_db(panel.volume_slider.value / 100.0)), "保存失败时应保留旧文件和当前运行音量"):
		menu.queue_free()
		return false
	var unsaved_value: float = panel.volume_slider.value
	await _click(panel.close_button)
	await process_frame
	if not _check(not is_instance_valid(menu._audio_settings_panel), "关闭按钮必须释放音量面板"):
		menu.queue_free()
		return false
	menu.audio_settings_path = FAILED_SAVE_PATH
	await _click(menu.audio_settings_button)
	await process_frame
	panel = menu._audio_settings_panel
	if not _check(is_instance_valid(panel) and is_equal_approx(panel.volume_slider.value, unsaved_value) and is_equal_approx(Settings.load_volume(TEST_PATH), persisted_before_failure) and is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(Settings.BUS_NAME)), linear_to_db(unsaved_value / 100.0)), "保存失败后关闭并重开必须保留旧文件、当前会话音量及总线状态"):
		menu.queue_free()
		return false
	menu.audio_settings_path = TEST_PATH
	if not Settings.save_volume(0.35, TEST_PATH):
		menu.queue_free()
		return false
	await _click(panel.close_button)
	await process_frame
	await _click(menu.audio_settings_button)
	await process_frame
	panel = menu._audio_settings_panel
	if not _check(is_instance_valid(panel) and is_equal_approx(panel.volume_slider.value, 35.0) and is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(Settings.BUS_NAME)), linear_to_db(0.35)), "成功保存后重开必须读取最新持久化音量"):
		menu.queue_free()
		return false
	for _step in range(roundi(panel.volume_slider.value)):
		await _press_key(KEY_LEFT)
	if not _check(is_zero_approx(panel.volume_slider.value) and panel.volume_value.text == "Off" and is_zero_approx(Settings.load_volume(TEST_PATH)) and is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(Settings.BUS_NAME)), Settings.MINIMUM_VOLUME_DB) and AudioServer.is_bus_mute(AudioServer.get_bus_index(Settings.BUS_NAME)), "方向键设置为 0% 必须精确静音并保存"):
		menu.queue_free()
		return false
	await _click(panel.close_button)
	await process_frame
	await _click(menu.audio_settings_button)
	await process_frame
	panel = menu._audio_settings_panel
	if not _check(is_instance_valid(panel) and is_zero_approx(panel.volume_slider.value) and panel.volume_value.text == "Off" and is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(Settings.BUS_NAME)), Settings.MINIMUM_VOLUME_DB) and AudioServer.is_bus_mute(AudioServer.get_bus_index(Settings.BUS_NAME)), "关闭重开后 0% 必须保持静音"):
		menu.queue_free()
		return false
	await _click(panel.close_button)
	await process_frame
	await _click(menu.language_button)
	if not _check(TranslationServer.get_locale() == "zh_CN" and menu.audio_settings_button.text == "音效设置", "菜单切换语言后设置入口必须翻译"):
		menu.queue_free()
		return false
	await _click(menu.audio_settings_button)
	await process_frame
	if not _check(is_instance_valid(menu._audio_settings_panel), "中文菜单必须正常打开设置"):
		menu.queue_free()
		return false
	await _press_key(KEY_ESCAPE)
	await process_frame
	var closed_by_escape := not is_instance_valid(menu._audio_settings_panel)
	menu.queue_free()
	await process_frame
	return _check(closed_by_escape, "装配菜单中的 Escape 必须关闭音量设置")

# 通过真实暂停按钮、设置入口、快捷键和恢复按钮操作暂停场景。
func _check_paused_entry() -> bool:
	var room := Route.create(0, Catalog.build([0, 0, 0, 0]))
	root.add_child(room)
	await process_frame
	var pause := PauseLayer.new()
	pause.audio_settings_path = TEST_PATH
	room.add_child(pause)
	await process_frame
	await _click(pause.pause_button)
	if not _check(paused and pause._owns_pause and pause.resume_button.has_focus(), "暂停按钮应暂停游戏并聚焦继续按钮"):
		paused = false
		room.queue_free()
		return false
	await _press_key(KEY_TAB)
	if not _check(pause.audio_settings_button.has_focus(), "Tab 应从继续按钮进入音效设置入口"):
		paused = false
		room.queue_free()
		return false
	await _press_key(KEY_ENTER)
	await process_frame
	var panel: Control = pause._audio_settings_panel
	if not _check(is_instance_valid(panel) and panel.process_mode == Node.PROCESS_MODE_ALWAYS and panel.volume_slider.has_focus() and not pause.overlay.visible, "音效设置打开后应聚焦滑块并收起暂停面板"):
		paused = false
		room.queue_free()
		return false
	await _press_key(KEY_TAB)
	if not _check(panel.close_button.has_focus(), "Tab 应从音量滑块移动到关闭按钮"):
		paused = false
		room.queue_free()
		return false
	await _press_key(KEY_TAB)
	if not _check(panel.volume_slider.has_focus(), "音量设置内的 Tab 不应离开面板"):
		paused = false
		room.queue_free()
		return false
	var starting_value: float = panel.volume_slider.value
	await _press_key(KEY_RIGHT)
	if not _check(panel.volume_slider.value > starting_value and paused, "暂停期间方向键必须操作滑块且保持暂停"):
		paused = false
		room.queue_free()
		return false
	await _press_key(KEY_P)
	if not _check(paused and is_instance_valid(pause._audio_settings_panel), "设置打开时 P 不得恢复游戏"):
		paused = false
		room.queue_free()
		return false
	await _press_key(KEY_ESCAPE)
	await process_frame
	if not _check(paused and not is_instance_valid(pause._audio_settings_panel) and pause.overlay.visible and pause.audio_settings_button.has_focus(), "关闭设置后应保留暂停，并将焦点还给设置入口"):
		paused = false
		room.queue_free()
		return false
	await _press_key(KEY_TAB)
	if not _check(pause.resume_button.has_focus(), "Tab 应在暂停面板内回到继续按钮"):
		paused = false
		room.queue_free()
		return false
	await _press_key(KEY_ENTER)
	await process_frame
	await process_frame
	var resumed := not paused
	room.queue_free()
	await process_frame
	return _check(resumed, "键盘激活继续按钮应结束暂停")

func _click(control: Control) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = control.get_global_rect().get_center()
	event.global_position = event.position
	event.pressed = true
	root.push_input(event, true)
	await process_frame
	event.pressed = false
	root.push_input(event, true)
	await process_frame

func _press_key(keycode: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	root.push_input(event, true)
	await process_frame
	event.pressed = false
	root.push_input(event, true)
	await process_frame

func _finish(locale: String, original_sfx_index: int, original_sfx_volume: float, original_sfx_muted: bool, master_index: int, master_volume: float, path: String) -> void:
	paused = false
	TranslationServer.set_locale(locale)
	AudioServer.set_bus_volume_db(master_index, master_volume)
	if original_sfx_index >= 0:
		AudioServer.set_bus_volume_db(original_sfx_index, original_sfx_volume)
		AudioServer.set_bus_mute(original_sfx_index, original_sfx_muted)
	DirAccess.remove_absolute(path)
