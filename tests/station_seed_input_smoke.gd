extends "res://tests/assembly_station_smoke.gd"
## 玩家种子入口：格式边界、真实输入、入口复核、复现和实验室隔离。
const SeedRewards = preload("res://scripts/equipment/station_rewards.gd")
const SeedStation = preload("res://scripts/world/assembly_station.gd")

func _run() -> void:
	if not _check(SeedRewards.parse_seed("") == -1 and SeedRewards.parse_seed("0") == 0 and SeedRewards.parse_seed("0007") == 7 and SeedRewards.parse_seed("2147483647") == 2147483647, "合法种子边界"):
		return
	for invalid in ["-1", "+1", " 1", "1 ", "1.0", "1e3", "１２", "2147483648", "00000000000", "99999999999999999999999999"]:
		if not _check(SeedRewards.parse_seed(invalid) == SeedRewards.INVALID_SEED, "拒绝非法种子: " + invalid):
			return
	var game := MAIN.instantiate()
	game.station_progress_path = "user://station-seed-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	root.add_child(game)
	await _ui_frames(4)
	var selection: Array[int] = [0, 0, 0, 0]
	var base := Catalog.build(selection).snapshot()
	if not _check(game.menu.seed_input.text.is_empty() and not game.menu.station_button.disabled, "默认留空随机"):
		return
	await _type_seed(game.menu, "2147483648")
	if not _check(game.menu.station_button.disabled and not game.menu.start_button.disabled, "错误种子仅阻止装配站"):
		return
	game.menu.station_requested.emit(Catalog.build(selection), selection)
	await _ui_frames(4)
	if not _check(game.active_room == null and game.menu != null and game.menu.station_button.disabled, "入口必须拒绝伪造信号"):
		return
	var old_locale := TranslationServer.get_locale()
	for locale in ["en", "zh_CN"]:
		TranslationServer.set_locale(locale)
		game.menu.set_station_progress(ProgressStore.load_record(game.station_progress_path))
		await _ui_frames(4)
		var bounds := Rect2(Vector2.ZERO, root.get_visible_rect().size)
		if not _check(bounds.encloses(game.menu.seed_input.get_global_rect()) and bounds.encloses(game.menu._seed_label.get_global_rect()) and bounds.encloses(game.menu.start_button.get_global_rect()) and bounds.encloses(game.menu.station_button.get_global_rect()), "双语种子与入口不得越界"):
			return
		if not _check(game.menu._seed_label.text == ("种子无效" if locale == "zh_CN" else "Invalid seed"), "非法种子须明确提示"):
			return
	TranslationServer.set_locale(old_locale)
	await _type_seed(game.menu, "2147483647")
	if not _check(not game.menu.station_button.disabled and game.menu.selected_station_seed() == SeedRewards.MAX_SEED, "最大种子应允许进入"):
		return
	# 相同显式种子两轮真实收料区供电，重试后仍保持同一奖励与遭遇。
	var expected := SeedRewards.draw(SeedRewards.MAX_SEED)
	for attempt in range(2):
		if attempt > 0:
			await _type_seed(game.menu, "2147483647")
		if not await _open_upgrade_menu(game, base):
			return
		if not _check(game._reward_seed == SeedRewards.MAX_SEED and game.upgrade_menu.run_seed == SeedRewards.MAX_SEED and game._reward_offer == expected and game._freight_encounter == SeedStation.encounter_for_seed(SeedRewards.MAX_SEED), "玩家种子应驱动真实奖励及遭遇"):
			return
		if not await _abandon_upgrade_menu(game, selection):
			return
		if not _check(game.menu.seed_input.text.is_empty() and game._reward_seed == -1, "新一轮清空显式种子"):
			return
	await _type_seed(game.menu, "0")
	_click(game.menu.station_button.get_global_rect().get_center())
	await _frames(4)
	if not _check(game._reward_seed == 0 and game.active_room != null, "零种子必须区别于随机"):
		return
	for i in range(2):
		_click(game.retry_button.get_global_rect().get_center())
		await _ui_frames(4)
	if not _check(game.retry_count == 1 and game._reward_seed == 0, "实际重试不得更换种子"):
		return
	for i in range(2):
		_click(game.abort_button.get_global_rect().get_center())
		await _ui_frames(4)
	await _type_seed(game.menu, "123")
	_click(game.menu.start_button.get_global_rect().get_center())
	await _frames(4)
	if not _check(game._reward_seed == -1 and _room_matches(game, 0, base) and not FileAccess.file_exists(game.station_progress_path), "种子不能污染实验室或写入存档"):
		return
	game.queue_free()
	await _ui_frames(4)
	print("Station seed input: valid/invalid bounds, two repeated real reward menus, retry, EN/ZH layout, lab isolation passed")
	quit(0)

# 通过原生 LineEdit 键盘事件输入，包含替换已有文本，不直接设置游戏种子。
func _type_seed(menu: Control, value: String) -> void:
	menu.seed_input.grab_focus()
	menu.seed_input.select_all()
	for character in value:
		var event := InputEventKey.new()
		event.keycode = character.unicode_at(0)
		event.unicode = character.unicode_at(0)
		event.pressed = true
		root.push_input(event, true)
		event = event.duplicate() as InputEventKey
		event.pressed = false
		root.push_input(event, true)
	await _ui_frames(4)
