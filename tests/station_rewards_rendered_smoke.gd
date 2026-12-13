extends "res://tests/assembly_station_smoke.gd"
## 实际渲染专项：一条完整双奖励路线，核对中英文第二奖励布局；全六条路径由无头回归负责。
const UpgradeUI = preload("res://scripts/ui/station_upgrade_menu.gd")

func _run() -> void:
	if not _check(DisplayServer.get_name() != "headless", "必须使用实际显示后端"):
		return
	var game := MAIN.instantiate()
	game.station_seed_override = LEGACY_REWARD_SEED
	var path := "user://station-rendered-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	game.station_progress_path = path
	game.route_completed.connect(func(): completion_count += 1)
	root.add_child(game)
	await _ui_frames(4)
	var selection: Array[int] = [1, 2, 0, 1]
	for slot in range(selection.size()):
		if not await _choose(game.menu, slot, selection[slot]):
			return
	var base: Dictionary = game.menu.preview_stats.duplicate()
	if not await _open_upgrade_menu(game, base):
		return
	if not await _check_dispatch(game, Driver.Upgrade.IMPULSE, base):
		return
	var expected: Dictionary = game.active_room.get_node("VectorSystem").get_driver_stats()
	if not await _open_second_reward(game, Driver.Upgrade.IMPULSE):
		return
	if not await _check_localized_menu(game.upgrade_menu):
		return
	if not await _choose_second_reward(game, Driver.Upgrade.IMPULSE, Driver.Upgrade.CAPACITY, expected):
		return
	if not await _check_warden_room(game, 2, expected):
		return
	if not await _defeat_warden(game):
		return
	if not _check(game.completed_rooms == 3 and game.return_button != null, "实际渲染首领房必须完成"):
		return
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(4)
	var saved := ProgressStore.load_record(path)
	if not _check(saved.ok and saved.record.completed_runs == 1 and completion_count == 1 and game.menu != null and game.menu.preview_stats == base and game._upgrade == Driver.Upgrade.NONE and game._followup_upgrade == Driver.Upgrade.NONE, "完成后必须保存一次记录并清除两项奖励"):
		return
	game.queue_free()
	await _ui_frames(4)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Rendered station double reward, localized cards, boss completion and persistence passed")
	quit(0)

# 检查两张奖励卡片、数值标签及放弃按钮的范围；翻译切换使用独立界面实例。
func _check_localized_menu(source: Control) -> bool:
	if not _check(_cards_fit(source), "英文奖励卡片不得越界"):
		return false
	var previous := TranslationServer.get_locale()
	TranslationServer.set_locale("zh_CN")
	var localized := UpgradeUI.new()
	localized.driver = source.driver
	localized.first_upgrade = source.first_upgrade
	localized.offered_upgrades.assign(source.offered_upgrades)
	localized.run_seed = source.run_seed
	localized.freight_encounter = source.freight_encounter
	root.add_child(localized)
	await _ui_frames(4)
	var title_found := false
	for child in localized.get_children():
		if child is Label and child.text == "选择第二项驱动器强化":
			title_found = true
		elif child is Label and tr(child.text) == "选择第二项驱动器强化":
			title_found = true
	var fit := _cards_fit(localized)
	localized.queue_free()
	await _ui_frames(4)
	TranslationServer.set_locale(previous)
	await _ui_frames(4)
	return _check(title_found and fit, "中文第二奖励界面应完整显示")

func _cards_fit(source: Control) -> bool:
	var bounds := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	if not bounds.encloses(source.abandon_button.get_global_rect()) or source.buttons.size() != 2:
		return false
	for child in source.get_children():
		if child is Label and not bounds.encloses(child.get_global_rect()):
			return false
	for card in source.buttons.values():
		if not bounds.encloses(card.get_global_rect()):
			return false
		for child in card.get_children():
			if child is Label and (not card.get_global_rect().encloses(child.get_global_rect()) or child.get_minimum_size().x > child.size.x):
				return false
	return true
