extends "res://tests/assembly_station_smoke.gd"
## 验证真实首领伤害、独立瞄准快照、实际发射方向与六种双强化构筑。
const Route = preload("res://scripts/world/laboratory_route.gd")
const Rewards = preload("res://scripts/equipment/station_rewards.gd")
const AudioRelease = preload("res://scripts/audio/audio_release.gd")

# 仅承载实际场景；继承的输入助手只读取 active_room。
class RoomHarness extends Node:
	var active_room: Node2D

func _run() -> void:
	var rendered := OS.get_cmdline_user_args().has("--rendered")
	if rendered and not _check(DisplayServer.get_name() != "headless", "窗口专项不得使用无头显示"):
		return
	var checked := 0
	for first in Rewards.POOL:
		for second in Rewards.POOL:
			if first >= second:
				continue
			if rendered and checked > 0:
				continue
			if not await _check_pair(first, second):
				return
			checked += 1
	for response in ["jump", "stand", "redirect"]:
		if not await _check_floor_pulse(response):
			return
	if not _check(checked == (1 if rendered else 6) and get_nodes_in_group("guard_projectiles").is_empty(), "构筑覆盖及战斗清理"):
		return
	print("WARDEN ", checked, " builds; independent aim, actual launches, floor pulse alternation, hit, jump and redirect passed")
	quit(0)

func _check_pair(first: Driver.Upgrade, second: Driver.Upgrade) -> bool:
	var game := RoomHarness.new()
	var driver := Catalog.build([1, 2, 0, 1])
	var room := Route.create(2, driver, true)
	var vector: Node = room.get_node("VectorSystem")
	vector.upgrade = first
	vector.followup_upgrade = second
	var warden: RigidBody2D = room.get_node("GantryWarden")
	var player: CharacterBody2D = room.get_node("Player")
	var warnings: Array[Dictionary] = []
	var launches: Array[Dictionary] = []
	warden.attack_warning.connect(func(direction, duration):
		warnings.append({"direction": direction, "duration": duration, "frame": Engine.get_physics_frames(),
			"target": (player.global_position - warden.global_position).normalized(), "label": warden.pulse_label()}))
	warden.attack_launched.connect(func():
		# 新发射的刚体是当前房间末尾新增的弹体；读取速度，不改变其状态。
		var orb := room.get_child(room.get_child_count() - 1) as RigidBody2D
		if orb != null and orb.is_in_group("guard_projectiles"):
			launches.append({"id": orb.get_instance_id(), "velocity": orb.linear_velocity,
				"frame": Engine.get_physics_frames(), "mass": orb.mass}))
	var impacts := _observe_warden_impacts(room, warden)
	game.active_room = room
	root.add_child(game)
	game.add_child(room)
	if not _check(vector.get_driver_stats() == driver.snapshot(first, second), "双强化真正应用于首领房"):
		return false
	if not await _wait_warden_launch(warden, 1):
		return false
	if not _check(warnings.size() == 1 and launches.size() == 1 and warnings[0].label == "SINGLE PULSE" and _launch_matches(warnings[0], launches[0], 1.20), "满血首发：单次锁定及实际发射"):
		return false
	if not await _return_warden_orb(game, warden, impacts):
		return false
	if not _check(is_equal_approx(warden.health, 20.0) and impacts.size() == 1 and warnings.size() == 1, "真实付费折轨击穿第一层"):
		return false
	if not await _check_second_phase(warden, player, warnings, launches):
		return false
	if not await _return_warden_orb(game, warden, impacts):
		return false
	await _frames(3)
	var objective: Node = room.get_node("CombatRoom")
	if not _check(not is_instance_valid(warden) and impacts.size() == 2 and objective.room_is_cleared and not player.is_disabled and get_nodes_in_group("guard_projectiles").is_empty(), "第二次实际回击清场；余弹正确回收"):
		return false
	return await _dispose_warden_room(game)

# 实窗房间的声部停止后，混音线程仍可能持有音源。退出前必须确认释放。
func _dispose_warden_room(game: RoomHarness) -> bool:
	var references: Array[WeakRef] = []
	if DisplayServer.get_name() != "headless":
		references = AudioRelease.capture(game.active_room.get_node("RoomSfx"))
		if not _check(not references.is_empty(), "首领房销毁前必须捕获音频对象"):
			return false
	game.queue_free()
	await _ui_frames(3)
	return _check(await AudioRelease.wait_for_release(self, references), "首领房销毁后音频对象未在限定时间内释放")

# 首个预警期间移动玩家，证明追发重新采样；追发预警后再移动，证明没有实时跟踪。
func _check_second_phase(warden: RigidBody2D, player: CharacterBody2D, warnings: Array[Dictionary], launches: Array[Dictionary]) -> bool:
	for i in range(220):
		if warnings.size() >= 2:
			break
		await physics_frame
	if not _check(warnings.size() == 2 and launches.size() == 1 and warnings[1].label == "DOUBLE PULSE", "半血双发应先进入独立首发预警"):
		return false
	var first_direction: Vector2 = warnings[1].direction
	var start := player.global_position
	Input.action_press("move_right")
	await _frames(40)
	Input.action_release("move_right")
	await _frames(8)
	if not _check(player.global_position.distance_to(start) > 120.0 and warden.attack_direction.is_equal_approx(first_direction) and launches.size() == 1, "首发瞄准后移动不能改变方向或提前发射"):
		return false
	if not await _wait_warden_launch(warden, 2):
		return false
	if not _check(warnings.size() == 3 and launches.size() == 2 and _launch_matches(warnings[1], launches[1], 1.20), "双发首颗保持原方向与完整预警"):
		return false
	var follow_direction: Vector2 = warnings[2].direction
	if not _check(follow_direction.distance_to(first_direction) > 0.06 and follow_direction.is_equal_approx(warnings[2].target) and warnings[2].label == "FOLLOW-UP AIM" and warden.pulse_label() == "FOLLOW-UP AIM", "追发锁定移动后的玩家位置并显示独立预警"):
		return false
	var chinese := TranslationServer.get_locale().begins_with("zh")
	var expected_label := "追发瞄准" if chinese else "FOLLOW-UP AIM"
	if not _check(warden.tr(warden.pulse_label()) == expected_label, "追发预警本地化"):
		return false
	Input.action_press("move_left")
	await _frames(27)
	Input.action_release("move_left")
	await _frames(5)
	var current_direction := (player.global_position - warden.global_position).normalized()
	if not _check(current_direction.distance_to(follow_direction) > 0.04 and warden.attack_direction.is_equal_approx(follow_direction) and launches.size() == 2, "追发预警期间移动不能改变锁定或提前发射"):
		return false
	if not await _wait_warden_launch(warden, 3):
		return false
	return _check(launches.size() == 3 and warnings.size() == 3 and _launch_matches(warnings[2], launches[2], 0.85) and launches[1].id != launches[2].id and warden.attack_state == warden.AttackState.RECOVERY, "追发实际刚体按新方向发射且没有第三发")

func _launch_matches(warning: Dictionary, shot: Dictionary, seconds: float) -> bool:
	var elapsed: int = shot.frame - warning.frame
	var expected_frames := roundi(seconds * Engine.physics_ticks_per_second)
	var direction: Vector2 = warning.direction
	var target: Vector2 = warning.target
	var velocity: Vector2 = shot.velocity
	return direction.is_equal_approx(target) and is_equal_approx(float(warning.duration), seconds) and absi(elapsed - expected_frames) <= 1 and velocity.is_equal_approx(direction * 260.0) and is_equal_approx(float(shot.mass), 0.4)

# 用折轨进入半血，再确认双发后切入贴地脉冲。三次独立运行覆盖躲避、受击和回击。
func _check_floor_pulse(response: String) -> bool:
	var game := RoomHarness.new()
	var room := Route.create(2, Catalog.build([1, 2, 0, 1]), true)
	game.active_room = room
	var warden: RigidBody2D = room.get_node("GantryWarden")
	var player: CharacterBody2D = room.get_node("Player")
	var muzzle: Marker2D = warden.get_node("FloorMuzzle")
	var impacts := _observe_warden_impacts(room, warden)
	root.add_child(game)
	game.add_child(room)
	if not await _wait_warden_launch(warden, 1) or not await _return_warden_orb(game, warden, impacts):
		return false
	if not await _wait_warden_launch(warden, 3):
		return false
	for frame in range(220):
		if warden.pulse_label() == "FLOOR PULSE AIM":
			break
		await physics_frame
	var expected_label := "贴地脉冲预警" if TranslationServer.get_locale().begins_with("zh") else "FLOOR PULSE AIM"
	if not _check(warden.pulse_label() == "FLOOR PULSE AIM" and warden.tr(warden.pulse_label()) == expected_label and is_equal_approx(warden.attack_remaining, 1.10) and warden.attack_direction == Vector2.LEFT and warden.attacks_launched == 3, "双发之后，贴地预警锁定玩家所在侧"):
		return false
	if not await _wait_warden_launch(warden, 4):
		return false
	var pulse := room.get_child(room.get_child_count() - 1) as RigidBody2D
	if not _check(pulse != null and pulse.is_in_group("guard_projectiles") and is_equal_approx(pulse.global_position.y, muzzle.global_position.y) and pulse.linear_velocity.is_equal_approx(Vector2(-320, 0)), "预警后从同一高度发射真实水平刚体"):
		return false
	if response == "redirect":
		if not await _redirect_floor_pulse(room, warden, pulse, impacts):
			return false
		await _frames(3)
		if not _check(not is_instance_valid(warden) and room.get_node("CombatRoom").room_is_cleared and not player.is_disabled, "付费折轨回击贴地脉冲并清场"):
			return false
	elif not await _cross_floor_pulse(player, warden, pulse, response == "jump"):
		return false
	return await _dispose_warden_room(game)

func _cross_floor_pulse(player: CharacterBody2D, warden: RigidBody2D, pulse: RigidBody2D, jump: bool) -> bool:
	# 等原双发离开玩家附近，再从贴地球经过前的同一位置测量伤害。
	for frame in range(150):
		if not is_instance_valid(pulse) or pulse.global_position.x - player.global_position.x <= 108.0:
			break
		await physics_frame
	if not _check(is_instance_valid(pulse) and player.is_on_floor(), "贴地脉冲抵达仍处于可跳跃距离"):
		return false
	var initial_hull: float = player.health
	if jump:
		Input.action_press("jump")
		await _frames(2)
		Input.action_release("jump")
	await _frames(35)
	var expected_hull := initial_hull if jump else initial_hull - 18.0
	if not _check(is_equal_approx(player.health, expected_hull), "地面等待应受击，跳过同一轨道应无伤"):
		return false
	for frame in range(160):
		if warden.attack_state == warden.AttackState.WINDUP:
			break
		await physics_frame
	return _check(warden.attack_state == warden.AttackState.WINDUP and warden.pulse_label() == "DOUBLE PULSE" and warden.attacks_launched == 4, "脉冲之后回到双发首发预警")

# 贴地球在锁定期间继续横移。释放前读取同一帧的斜向折轨报价。
func _redirect_floor_pulse(room: Node, warden: RigidBody2D, pulse: RigidBody2D, impacts: Array[Dictionary]) -> bool:
	if not _check(await _find_warden_orb(room.get_node("Player")) == pulse, "贴地球进入可操控距离"):
		return false
	var vector: Node = room.get_node("VectorSystem")
	var target := warden.global_position
	_mouse(MOUSE_BUTTON_RIGHT, true, pulse.global_position)
	await _frames(2)
	if not _check(vector.lock_active and vector.locked_target == pulse, "贴地球可锁定"):
		return false
	var quote: Dictionary = vector.quote_redirect(pulse, target)
	var energy: float = vector.control_energy
	var pulse_id := pulse.get_instance_id()
	_mouse(MOUSE_BUTTON_RIGHT, false, target)
	await _frames(2)
	if not _check(quote.reason == "READY" and vector.feedback == "REDIRECT APPLIED" and pulse.player_controlled and is_equal_approx(energy - vector.control_energy, float(quote.cost)), "贴地球实际付费向上折轨"):
		return false
	for frame in range(120):
		if impacts.size() > 1:
			break
		await physics_frame
	return _check(impacts.size() == 2 and impacts[1].source_id == pulse_id and is_equal_approx(impacts[1].damage, 20.0), "核心应记录贴地球回击的真实伤害")
