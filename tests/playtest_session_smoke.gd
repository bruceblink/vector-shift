extends "res://tests/loadout_menu_smoke.gd"
## P4-S3-B1：验证暂停输入隔离、物理时钟、敌人计时及显式本地报告保存。
const PauseLayer = preload("res://scripts/ui/trial_pause.gd")
const Report = preload("res://scripts/core/playtest_report.gd")
const Route = preload("res://scripts/world/laboratory_route.gd")
const Driver = preload("res://scripts/equipment/vector_driver.gd")

func _run() -> void:
	if not await _trial_with_pause():
		return
	if not await _enemy_pause():
		return
	print("Vector Shift P4 pause, simulation clock and local playtest report passed")
	quit(0)

func _trial_with_pause() -> bool:
	var game := MAIN.instantiate()
	game.room_entered.connect(func(index): entered.append(index))
	game.route_completed.connect(func(): completion_count += 1)
	root.add_child(game)
	await _ui_frames(4)
	var selection: Array[int] = [0, 0, 1, 2]
	for i in range(4):
		if not await _choose(game.menu, i, selection[i]):
			return false
	var expected := Catalog.build(selection).snapshot()
	_click(game.menu.start_button.get_global_rect().get_center())
	await _frames(2)
	if not _check(_room_matches(game, 0, expected), "开始正常恢复型试验"):
		return false
	if not await _training_pause(game):
		return false
	if not await _advance(game, 1, expected) or not await _dynamic(game.active_room):
		return false
	if not await _advance(game, 2, expected) or not await _relay(game.active_room):
		return false
	if not await _advance(game, 3, expected) or not await _combined(game.active_room):
		return false
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(4)
	if not _check(completion_count == 1 and game.completed_rooms == 4 and not paused, "暂停后仍可正常完成四房间"):
		return false
	if not await _check_report(game, selection, expected):
		return false
	game.queue_free()
	await _ui_frames()
	return true

func _training_pause(game: Node) -> bool:
	var lab: Node = game.active_room
	var vector := lab.get_node("VectorSystem")
	var player := lab.get_node("Player") as CharacterBody2D
	var a := lab.get_node("MassA") as RigidBody2D
	var layer: Node = game.pause_layer
	await _move(30)
	await _frames(20)
	Input.action_press("jump")
	await _frames(1)
	Input.action_release("jump")
	await _frames(65)
	_click(a.position)
	await _frames(3)
	_mouse(MOUSE_BUTTON_RIGHT, true, a.position)
	await _frames(2)
	if not _check(vector.locked_target == a, "先通过正常输入锁定"):
		return false
	_key(KEY_ESCAPE)
	await _frames(2)
	if not _check(not paused and not vector.lock_active and vector.feedback == "CANCELLED", "ESC 优先取消锁定"):
		return false
	_mouse(MOUSE_BUTTON_RIGHT, true, a.position)
	await _frames(2)
	if not _check(vector.locked_target == a, "再次正常锁定"):
		return false
	# 未处理的释放事件不能穿越暂停边界。
	_mouse(MOUSE_BUTTON_RIGHT, false, a.position + Vector2(0, -140))
	_key(KEY_P)
	await _ui_frames()
	if not _check(paused and layer.overlay.visible and not vector.lock_active and vector.pending_inputs.is_empty() and vector.control_energy == 100.0, "P 必须取消锁定与排队释放，不扣费"):
		return false
	var position_before := a.position
	var player_before := player.position
	var ticks: int = vector._simulation_frame
	var elapsed: float = game.elapsed_trial_seconds()
	# 暂停面板的恢复按钮本身必须可用；测试背景时避开面板按钮。
	_click(Vector2(100, 500))
	_click(game.abort_button.get_global_rect().get_center())
	_click(game.retry_button.get_global_rect().get_center())
	_mouse(MOUSE_BUTTON_RIGHT, true, a.position)
	_mouse(MOUSE_BUTTON_RIGHT, false, a.position + Vector2.UP * 100.0)
	Input.action_press("move_right")
	await _frames(25)
	if not _check(a.position.is_equal_approx(position_before) and player.position.is_equal_approx(player_before) and vector._simulation_frame == ticks and game.elapsed_trial_seconds() == elapsed and vector.pending_inputs.is_empty() and not game._abort_armed and not game._retry_armed, "暂停冻结所有房间运动与计时，不接受战斗输入"):
		return false
	_click(layer.resume_button.get_global_rect().get_center())
	await _ui_frames(3)
	if not _check(not paused and not layer.overlay.visible and not Input.is_action_pressed("move_right") and vector.control_energy == 100.0 and vector.pending_inputs.is_empty(), "鼠标恢复不泄漏输入或消耗能量"):
		return false
	# 实际付费折轨完成教学，生成反应资格和储备恢复延迟。
	_mouse(MOUSE_BUTTON_RIGHT, true, a.position)
	await _frames(2)
	if not _check(vector.locked_target == a, "恢复后重新锁定"):
		return false
	_mouse(MOUSE_BUTTON_RIGHT, false, a.position + Vector2(80, -150))
	await _frames(3)
	if not _check(lab.get_node("CombatRoom").room_is_cleared and vector.control_energy < 100.0 and vector._reaction_tickets.has(a.get_instance_id()), "真实付费折轨后保留回收资格"):
		return false
	var energy: float = vector.control_energy
	var reserve: float = vector.reserve_remaining
	var ticket: Dictionary = vector._reaction_tickets[a.get_instance_id()].duplicate()
	ticks = vector._simulation_frame
	elapsed = game.elapsed_trial_seconds()
	_click(layer.pause_button.get_global_rect().get_center())
	await _ui_frames()
	if not _check(paused, "暂停按钮正常工作"):
		return false
	await _frames(150)
	if not _check(paused and vector._simulation_frame == ticks and vector._reaction_tickets.get(a.get_instance_id(), {}) == ticket and vector.control_energy == energy and vector.reserve_remaining == reserve and game.elapsed_trial_seconds() == elapsed, "暂停超过两秒不得推进反应资格、储备延迟或试验计时"):
		return false
	# 当前协程位于物理帧。恢复请求应等处理帧，即使物理帧先执行了延迟调用。
	var paused_during_physics: Array[bool] = []
	_key(KEY_ESCAPE)
	(func(): paused_during_physics.append(paused)).call_deferred()
	await _ui_frames(2)
	if not _check(paused_during_physics == [true] and not paused and vector._reaction_tickets.has(a.get_instance_id()), "ESC 应在物理步结束后恢复并保留原资格"):
		return false
	# 继续实际物理步；储备不因暂停期间的墙钟时间提前恢复。
	await _frames(10)
	if not _check(vector.control_energy == energy and vector.reserve_remaining == reserve, "恢复后仍遵守 45 帧延迟"):
		return false
	print("PAUSE input and resource clocks passed")
	return true

func _report_files() -> Array[String]:
	var result: Array[String] = []
	var dir := DirAccess.open(Report.REPORT_DIRECTORY)
	if dir != null:
		for file in dir.get_files():
			if file.ends_with(".json"):
				result.append(file)
	return result

func _check_report(game: Node, selection: Array[int], expected: Dictionary) -> bool:
	var menu: Control = game.menu
	var report: Dictionary = menu.get_playtest_report()
	if not _check(report.schema == 1 and report.build.source_commit == "unpackaged" and report.selection == selection and report.module_ids == ["kinetic_reclaimer", "reserve_cell"] and report.driver == expected and report.rooms == menu.get_trial_report(), "报告记录原装配和实际房间快照"):
		return false
	if not _check(is_equal_approx(report.simulation_seconds, game.elapsed_trial_seconds()) and report.wall_seconds >= report.paused_wall_seconds and report.paused_wall_seconds > 0.0 and report.retries == 0, "模拟与墙钟时间区分，包含真实暂停时间"):
		return false
	var before := _report_files()
	# 改动返回值及下一轮装配不能改变已完成报告。
	report.rooms[0].energy = -1
	if not await _choose(menu, 0, 1):
		return false
	report = menu.get_playtest_report()
	if not _check(report.selection == selection and report.rooms[0].energy >= 0 and _report_files() == before, "不自动写报告，返回快照和原装配保持独立"):
		return false
	_click(menu.report_button.get_global_rect().get_center())
	await _ui_frames(4)
	if TranslationServer.get_locale().begins_with("zh"):
		if not _check(menu._report_dialog.dialog_text.contains("综合试验") and menu._report_dialog.dialog_text.contains("实际用时"), "中文报告须翻译房间名称和计时说明"):
			return false
	if not _check(menu._report_dialog.visible and not menu._report_save_button.disabled, "原生报告窗口提供保存按钮"):
		return false
	# 嵌入式对话框由根 Viewport 按窗口坐标分发输入。
	var dialog: Window = menu._report_dialog
	var point: Vector2 = menu._report_save_button.get_global_rect().get_center()
	if dialog.is_embedded():
		_click(Vector2(dialog.position) + point)
	else:
		for press in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = press
			event.position = point
			event.global_position = point
			dialog.push_input(event, true)
	await _ui_frames(4)
	var created: Array[String] = []
	for file in _report_files():
		if file not in before:
			created.append(file)
	if not _check(created.size() == 1 and String(menu._report_save_status).begins_with(tr("Saved locally: %s") % ""), "点击保存只创建一个本地 JSON"):
		return false
	var path := Report.REPORT_DIRECTORY.path_join(created[0])
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	# JSON 的数值解析不保证与 GDScript 的强类型 Array[int] 相同。
	var saved_selection: Array[int] = []
	if saved is Dictionary and saved.get("selection") is Array:
		for item in saved.selection:
			saved_selection.append(int(item))
	var valid: bool = saved is Dictionary and saved_selection == selection and saved.module_ids == report.module_ids and saved.rooms.size() == 4 and is_equal_approx(saved.simulation_seconds, report.simulation_seconds)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if not _check(valid, "保存的 JSON 含真实原装配、四房间及时间"):
		return false
	if not _check(not Report.save_local({}).ok and not Report.save_local(report, "user://../bad").ok, "拒绝不完整报告和非法目录"):
		return false
	# 单独验证重名处理不会覆盖已有报告；清理本测试自己创建的文件。
	var first := Report.save_local(report)
	var second := Report.save_local(report)
	if not _check(first.ok and second.ok and first.path != second.path, "重复显式保存不得覆盖"):
		return false
	DirAccess.remove_absolute(first.path)
	DirAccess.remove_absolute(second.path)
	menu._report_dialog.hide()
	print("REPORT local explicit save and time boundaries passed")
	return true

func _enemy_pause() -> bool:
	var lab := Route.create(3, Driver.new())
	var player := lab.get_node("Player") as CharacterBody2D
	var enemy := lab.get_node("EnemyB") as RigidBody2D
	player.position = Vector2(650, 575)
	enemy.position = Vector2(950, 450)
	for name in ["MassA", "MassB", "EnemyA", "EnemyProjectile"]:
		var body := lab.get_node(name) as RigidBody2D
		body.freeze = true
		body.position = Vector2(1800 + body.get_index() * 80, 200)
	var layer := PauseLayer.new()
	lab.add_child(layer)
	root.add_child(lab)
	for i in range(60):
		await physics_frame
		if enemy.attack_state == enemy.AttackState.WINDUP:
			break
	if not _check(enemy.attack_state == enemy.AttackState.WINDUP, "悬空守卫实际开始预警"):
		return false
	_key(KEY_P)
	await _ui_frames()
	var remaining: float = enemy.attack_remaining
	await _frames(70)
	if not _check(paused and enemy.attack_remaining == remaining and enemy.attacks_launched == 0 and get_nodes_in_group("guard_projectiles").is_empty(), "暂停不推进敌人预警或生成弹体"):
		return false
	_key(KEY_P)
	await _ui_frames()
	for i in range(60):
		await physics_frame
		if enemy.attacks_launched > 0:
			break
	var shots := get_nodes_in_group("guard_projectiles")
	if not _check(not paused and enemy.attacks_launched == 1 and shots.size() == 1, "恢复后按剩余预警时间真实发射"):
		return false
	var shot: RigidBody2D = shots[0]
	_key(KEY_P)
	await _ui_frames()
	var life: float = shot._lifetime
	var position_before := shot.position
	await _frames(245)
	if not _check(paused and is_instance_valid(shot) and shot._lifetime == life and shot.position.is_equal_approx(position_before), "暂停不推进动态弹体寿命或运动"):
		return false
	# 清除暂停中的房间时不得遗留全局暂停。
	lab.queue_free()
	await _ui_frames(4)
	if not _check(not paused and get_nodes_in_group("guard_projectiles").is_empty(), "房间销毁释放自己的暂停状态和弹体"):
		return false
	print("PAUSE enemy windup and projectile lifetime passed")
	return true
