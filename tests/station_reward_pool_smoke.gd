extends "res://tests/station_branch_smoke.gd"
## 随机奖励专项：固定向量、无放回抽样、未提供奖励拒绝、实际十二条有序首领路径。
const Rewards = preload("res://scripts/equipment/station_rewards.gd")
const RewardUI = preload("res://scripts/ui/station_upgrade_menu.gd")

func _run() -> void:
	var rendered := OS.get_cmdline_user_args().has("--rendered")
	if rendered and not _check(DisplayServer.get_name() != "headless", "实际窗口专项不得使用无头显示"):
		return
	if not _check_draws() or not _check_build_names():
		return
	var game := MAIN.instantiate()
	var path := "user://station-random-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	game.station_progress_path = path
	game.route_completed.connect(func(): completion_count += 1)
	root.add_child(game)
	await _ui_frames(4)
	var selection: Array[int] = [1, 2, 0, 1]
	for slot in range(selection.size()):
		if not await _choose(game.menu, slot, selection[slot]):
			return
	var base: Dictionary = game.menu.preview_stats.duplicate()
	if rendered and not await _check_all_build_layouts(Catalog.build(selection)):
		return
	# 正常入口必须生成有效种子；确认真实抽取与放弃边界。
	if not rendered:
		if not await _open_upgrade_menu(game, base):
			return
		if not _check(game._reward_seed >= 0 and game._reward_seed <= Rewards.MAX_SEED and game.station_seed_override == -1, "正常入口应生成有效随机种子"):
			return
		if not await _abandon_upgrade_menu(game, selection):
			return
		if not _check(game._reward_seed == -1 and game._reward_offer.is_empty() and not FileAccess.file_exists(path), "放弃时清除奖励状态且不保存"):
			return
	var total := 0
	for first in Rewards.POOL:
		for second in Rewards.POOL:
			if first == second or (rendered and (first != Driver.Upgrade.EFFICIENCY or second != Driver.Upgrade.RANGE)):
				continue
			game.station_seed_override = _seed_for_pair(first, second)
			if not _check(game.station_seed_override >= 0, "每对奖励应有可复现种子"):
				return
			if not await _begin_relay(game, base, first):
				return
			var seed_value: int = game._reward_seed
			if not _check(seed_value == game.station_seed_override and game._reward_offer.is_empty(), "重试须保持种子且不遗留已领取菜单"):
				return
			if not await _finish_dispatch(game, base, first, second):
				return
			total += 1
			if not _check(game._reward_seed == -1 and game._reward_offer.is_empty() and game._upgrade == Driver.Upgrade.NONE and game._followup_upgrade == Driver.Upgrade.NONE, "通关后清除所有随机奖励状态"):
				return
	var saved := ProgressStore.load_record(path)
	var expected := 1 if rendered else 12
	if not _check(total == expected and completion_count == expected and saved.ok and saved.record.completed_runs == expected and saved.record.routes.relay.completed_runs == expected, "随机奖励组合全部计入实际中继路线统计"):
		return
	_click(game.menu.start_button.get_global_rect().get_center())
	await _frames(4)
	if not _check(game._reward_seed == -1 and game._reward_offer.is_empty() and _room_matches(game, 0, base), "实验室不生成奖励或继承强化"):
		return
	game.queue_free()
	await _ui_frames(4)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("RANDOM REWARDS 256 seeds, 1024 follow-up draws; ", total, " complete physical boss routes passed")
	quit(0)

# 独立名称向量：六种无序组合，双方向一致，非法、重复和未选择均无构筑。
func _check_build_names() -> bool:
	var names := ["Long-range assault", "Sustained assault", "Kinetic economy", "Wide-field endurance", "Efficient interception", "Redirect endurance"]
	var seen: Array[String] = []
	for first in Rewards.POOL:
		for second in Rewards.POOL:
			if first < second:
				var actual := Rewards.build_name(first, second)
				if not _check(actual == Rewards.build_name(second, first) and actual == names[seen.size()], "构筑名称与领取顺序无关"):
					return false
				seen.append(actual)
			elif first == second and not _check(Rewards.build_name(first, second).is_empty(), "重复强化无构筑"):
				return false
	return _check(seen.size() == 6 and Rewards.build_name(Driver.Upgrade.NONE, Driver.Upgrade.RANGE).is_empty() and Rewards.build_name(999, Driver.Upgrade.IMPULSE).is_empty(), "六种有效构筑及非法输入")

# 读取战斗使用的最终快照，检查每个候选同时展示当前安装值和组合名称。
func _check_build_preview(source: Control, first: Driver.Upgrade) -> bool:
	if first == Driver.Upgrade.NONE:
		return _check(source.build_previews.is_empty() and source.installed_previews.is_empty(), "首项强化不显示双强化构筑")
	var keys := ["", "impulse_strength", "max_distance", "max_energy", "redirect_cost_scale"]
	var titles := ["", "Impulse strength", "Control range", "Energy capacity", "Redirect efficiency"]
	if not _check(source.build_previews.keys() == source.offered_upgrades and source.installed_previews.keys() == source.offered_upgrades, "每项第二奖励均有最终构筑预览"):
		return false
	for choice in source.offered_upgrades:
		var stats: Dictionary = source.driver.snapshot(first, choice)
		var value := String.num(stats[keys[first]], 5 if first == Driver.Upgrade.EFFICIENCY else 2)
		if first == Driver.Upgrade.RANGE:
			value += " px"
		var expected: String = tr("Combat build: %s") % tr(Rewards.build_name(first, choice))
		if not _check(source.build_previews[choice].text == expected and source.installed_previews[choice].text == tr("%s: %s") % [tr(titles[first]), value], "组合与已安装数值严格来自最终快照"):
			return false
	return true

# 渲染全部六种构筑的两种领取顺序，覆盖契约的三候选卡片布局。
func _check_all_build_layouts(driver: Driver) -> bool:
	var previous := TranslationServer.get_locale()
	for locale in ["en", "zh_CN"]:
		TranslationServer.set_locale(locale)
		for first in Rewards.POOL:
			var ui := RewardUI.new()
			ui.driver = driver
			ui.first_upgrade = first
			ui.offered_upgrades.assign(Rewards.POOL)
			ui.offered_upgrades.erase(first)
			ui.contract_selected = true
			ui.contract_earned = true
			ui.run_seed = 0
			root.add_child(ui)
			await _ui_frames(4)
			var valid := _check_build_preview(ui, first) and _reward_controls_fit(ui)
			if locale == "zh_CN":
				for label in ui.build_previews.values():
					valid = valid and label.text.begins_with("构筑：") and not label.text.contains("assault") and not label.text.contains("endurance")
			ui.queue_free()
			await _ui_frames(3)
			if not _check(valid, "全部构筑双语三候选布局"):
				TranslationServer.set_locale(previous)
				return false
	TranslationServer.set_locale(previous)
	print("BUILD PREVIEWS 6 unordered pairs, 12 ordered pairs, bilingual three-choice cards passed")
	return true

func _seed_for_pair(first: Driver.Upgrade, second: Driver.Upgrade) -> int:
	for value in range(4096):
		if Rewards.draw(value).has(first) and Rewards.draw(value, first).has(second):
			return value
	return -1

# 固定引擎向量以及全部遗漏类别；相同种子不受其他抽样或返回数组修改影响。
func _check_draws() -> bool:
	if not _check(Rewards.draw(0) == [2, 3, 1] and Rewards.draw(1) == [3, 4, 1] and Rewards.draw(1, Driver.Upgrade.EFFICIENCY) == [3, 2], "固定种子向量变化"):
		return false
	if not _check(Rewards.draw(-1).is_empty() and Rewards.draw(Rewards.MAX_SEED + 1).is_empty(), "非法种子必须拒绝"):
		return false
	var first_masks := {}
	var second_masks := {}
	for value in range(256):
		var offer := Rewards.draw(value)
		if not _check(_valid_offer(offer, 3, Driver.Upgrade.NONE) and offer == Rewards.draw(value), "第一阶段必须可复现且无重复"):
			return false
		var mask := _mask(offer)
		first_masks[mask] = true
		offer.clear()
		if not _check(_mask(Rewards.draw(value)) == mask, "返回数组不得污染以后抽样"):
			return false
		for first in Rewards.POOL:
			var followup := Rewards.draw(value, first)
			if not _check(_valid_offer(followup, 2, first) and followup == Rewards.draw(value, first), "第二阶段必须无重复并排除已领取项"):
				return false
			second_masks[_mask(followup)] = true
	return _check(first_masks.size() == 4 and second_masks.size() == 6 and _valid_offer(Rewards.draw(Rewards.MAX_SEED), 3, Driver.Upgrade.NONE), "样本覆盖所有第一及第二阶段集合")

func _valid_offer(offer: Array[Driver.Upgrade], size: int, excluded: Driver.Upgrade) -> bool:
	var seen := {}
	for choice in offer:
		if not Driver.is_upgrade_choice(choice) or choice == excluded or seen.has(choice):
			return false
		seen[choice] = true
	return seen.size() == size

func _mask(offer: Array[Driver.Upgrade]) -> int:
	var mask := 0
	for choice in offer:
		mask |= 1 << choice
	return mask

func _open_upgrade_menu(game: Node, base: Dictionary) -> bool:
	if not await super._open_upgrade_menu(game, base):
		return false
	return await _check_live_offer(game, Driver.Upgrade.NONE)

func _open_second_reward(game: Node, first: Driver.Upgrade) -> bool:
	if not await super._open_second_reward(game, first):
		return false
	return await _check_live_offer(game, first)

# 即使外部修改菜单副本，也不能改变主场景的授权集合。
func _check_live_offer(game: Node, first: Driver.Upgrade) -> bool:
	var source: Node = game.upgrade_menu
	var expected := Rewards.draw(game._reward_seed, first)
	if not _check(source.run_seed == game._reward_seed and source.offered_upgrades == expected and game._reward_offer == expected and source.buttons.keys() == expected, "界面与权威抽样集合必须一致"):
		return false
	if not _check_build_preview(source, first):
		return false
	var elapsed: float = game.elapsed_trial_seconds()
	for choice in Rewards.POOL:
		if not expected.has(choice):
			source.offered_upgrades.append(choice)
			source.upgrade_selected.emit(choice)
			source.offered_upgrades.pop_back()
	await _ui_frames(4)
	if not _check(game.upgrade_menu == source and game._reward_offer == expected and not game._transition_pending and is_equal_approx(game.elapsed_trial_seconds(), elapsed), "未抽中强化不可领取或推进"):
		return false
	if OS.get_cmdline_user_args().has("--rendered"):
		return await _check_reward_layout(source)
	return true

# 代表性实际窗口检查当前随机卡片和中文界面；复制界面不改变主场景抽样。
func _check_reward_layout(source: Control) -> bool:
	if not _check(_reward_controls_fit(source), "英文奖励菜单和种子信息不得越界"):
		return false
	var previous := TranslationServer.get_locale()
	TranslationServer.set_locale("zh_CN")
	var localized := RewardUI.new()
	localized.driver = source.driver
	localized.first_upgrade = source.first_upgrade
	localized.offered_upgrades.assign(source.offered_upgrades)
	localized.run_seed = source.run_seed
	localized.freight_encounter = source.freight_encounter
	root.add_child(localized)
	await _ui_frames(4)
	var seed_visible := false
	for child in localized.get_children():
		if child is Label and child.text.contains("本轮种子："):
			seed_visible = true
	var fit := _reward_controls_fit(localized)
	localized.queue_free()
	await _ui_frames(4)
	TranslationServer.set_locale(previous)
	await _ui_frames(4)
	return _check(seed_visible and fit, "中文奖励菜单、数值和种子信息应完整显示")

func _reward_controls_fit(source: Control) -> bool:
	var bounds := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	for child in source.get_children():
		if child is Control and not bounds.encloses(child.get_global_rect()):
			return false
	for card in source.buttons.values():
		for child in card.get_children():
			if child is Label and (not card.get_global_rect().encloses(child.get_global_rect()) or child.get_minimum_size().x > child.size.x):
				return false
	return true
