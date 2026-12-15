extends "res://tests/assembly_station_smoke.gd"
## 验证真实首领伤害、独立瞄准快照、实际发射方向与六种双强化构筑。
const Route = preload("res://scripts/world/laboratory_route.gd")
const Rewards = preload("res://scripts/equipment/station_rewards.gd")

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
	if not _check(checked == (1 if rendered else 6) and get_nodes_in_group("guard_projectiles").is_empty(), "构筑覆盖及战斗清理"):
		return
	print("WARDEN RE-AIM ", checked, " builds; locked warnings, moved target, actual launch velocities and two physical returns passed")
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
	game.queue_free()
	await _ui_frames(3)
	return true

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
