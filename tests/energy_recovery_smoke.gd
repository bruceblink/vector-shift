extends SceneTree
## 通过实际输入与刚体接触验证反应回收、有限储备和生命周期边界。

const Driver = preload("res://scripts/equipment/vector_driver.gd")
const Module = preload("res://scripts/equipment/vector_module.gd")
const REACTION = preload("res://resources/equipment/modules/kinetic_reclaimer.tres")
const POWER = preload("res://resources/equipment/modules/reserve_cell.tres")

var reaction_total := 0.0
var reserve_total := 0.0
var reaction_events := 0
var damage_events := 0

func _init() -> void:
	call_deferred("_run")

func _frames(count: int) -> void:
	for i in range(count):
		await physics_frame

func _mouse(button: MouseButton, pressed: bool, point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = point
	event.global_position = point
	root.push_input(event, true)

func _click(point: Vector2) -> void:
	_mouse(MOUSE_BUTTON_LEFT, true, point)
	_mouse(MOUSE_BUTTON_LEFT, false, point)

func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		quit(1)
	return condition

func _fixture(config: Driver) -> Node:
	var lab := (load("res://scenes/laboratory/motion_laboratory.tscn") as PackedScene).instantiate()
	lab.get_node("VectorSystem").driver_config = config
	var player := lab.get_node("Player") as CharacterBody2D
	var a := lab.get_node("MassA") as RigidBody2D
	var enemy := lab.get_node("EnemyA") as RigidBody2D
	player.position = Vector2(200, 540)
	a.position = Vector2(350, 540)
	enemy.position = Vector2(420, 350)
	enemy.max_health = 200.0
	for body in [a, enemy]:
		body.gravity_scale = 0.0
		body.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
		body.linear_damp = 0.0
		body.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	for name in ["MassB", "EnemyB", "EnemyProjectile"]:
		var body := lab.get_node(name) as RigidBody2D
		body.freeze = true
		body.position = Vector2(1800 + 80 * body.get_index(), 100)
	reaction_total = 0.0
	reserve_total = 0.0
	reaction_events = 0
	damage_events = 0
	root.add_child(lab)
	lab.get_node("VectorSystem").energy_recovered.connect(_on_recovery)
	lab.get_node("CombatSystem").enemy_impact.connect(func(_source, _enemy, _amount): damage_events += 1)
	return lab

func _on_recovery(amount: float, reason: StringName) -> void:
	if reason == &"reaction":
		reaction_events += 1
		reaction_total += amount
	elif reason == &"reserve":
		reserve_total += amount

func _config(reaction: bool, reserve: bool) -> Driver:
	var driver := Driver.new()
	if reaction:
		driver.modules.append(REACTION)
	if reserve:
		driver.modules.append(POWER)
	return driver

func _dispose(lab: Node) -> void:
	lab.queue_free()
	await _frames(2)

# 只用正常输入产生付费折轨。夹具之外不直接改写能量。
func _paid_redirect(lab: Node, point: Vector2) -> float:
	var vector := lab.get_node("VectorSystem")
	var a := lab.get_node("MassA") as RigidBody2D
	var initial: float = vector.control_energy
	await _frames(2)
	_click(a.position)
	await _frames(3)
	_mouse(MOUSE_BUTTON_RIGHT, true, a.position)
	await _frames(2)
	if not _check(vector.locked_target == a, "必须锁定运动物体"):
		return -1.0
	_mouse(MOUSE_BUTTON_RIGHT, false, point)
	await _frames(2)
	if not _check(vector.feedback == "REDIRECT APPLIED", "必须执行成功的付费折轨"):
		return -1.0
	return initial - vector.control_energy

# 后续接触测试重置夹具位置与速度，但伤害仍由真实 Godot 接触结算。
func _reset_body(body: RigidBody2D, point: Vector2, velocity: Vector2) -> void:
	PhysicsServer2D.body_set_state(body.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(0.0, point))
	PhysicsServer2D.body_set_state(body.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, velocity)

func _prepare_second_contact(lab: Node, velocity: Vector2) -> void:
	await process_frame
	var a := lab.get_node("MassA") as RigidBody2D
	var enemy := lab.get_node("EnemyA") as RigidBody2D
	_reset_body(a, Vector2(350, 575), velocity)
	_reset_body(enemy, Vector2(510, 575), Vector2.ZERO)
	await _frames(3)

func _wait_for_damage(previous: int) -> bool:
	for i in range(90):
		await physics_frame
		if damage_events > previous:
			return true
	return false

func _run() -> void:
	if not await _check_reaction():
		return
	if not await _check_invalidated("free"):
		return
	if not await _check_invalidated("disabled"):
		return
	if not await _check_invalidated("expired"):
		return
	if not await _check_unpaid():
		return
	if not await _check_other_source():
		return
	if not await _check_no_damage():
		return
	if not await _check_reserve():
		return
	if not await _check_capacity():
		return
	if not await _check_full_combo():
		return
	print("Vector Shift P3 reaction and finite energy recovery checks passed")
	quit(0)

func _check_reaction() -> bool:
	var lab := _fixture(_config(true, false))
	var vector := lab.get_node("VectorSystem")
	var enemy := lab.get_node("EnemyA") as RigidBody2D
	var cost := await _paid_redirect(lab, enemy.position)
	if not _check(cost > 50.0, "折轨必须实际支付能量"):
		return false
	# 非接触伤害没有来源归因，不得先行发放奖励。
	enemy.resolve_impact(200.0)
	if not _check(reaction_events == 0 and damage_events == 0, "直接调用敌人伤害函数不得产生反应奖励"):
		return false
	if not _check(await _wait_for_damage(0), "付费折轨必须造成真实敌人伤害"):
		return false
	if not _check(reaction_events == 1 and absf(reaction_total - cost * 0.25) < 0.01 and absf(vector.control_energy - (100.0 - cost * 0.75)) < 0.01, "首次真实命中必须只回收实际折轨成本的 25%"):
		return false
	var remaining: float = vector.control_energy
	await _prepare_second_contact(lab, Vector2(420, 0))
	if not _check(await _wait_for_damage(1), "重复接触夹具必须产生第二次实际伤害"):
		return false
	if not _check(reaction_events == 1 and is_equal_approx(vector.control_energy, remaining), "同一次付费折轨不得通过重复接触再次回收"):
		return false
	print("REACTION paid=", cost, " recovered=", reaction_total, " net=", cost - reaction_total, " hits=", damage_events)
	await _dispose(lab)
	return true

func _check_invalidated(mode: String) -> bool:
	var lab := _fixture(_config(true, false))
	var vector := lab.get_node("VectorSystem")
	var player := lab.get_node("Player") as CharacterBody2D
	var cost := await _paid_redirect(lab, Vector2(240, 100))
	if not _check(cost > 0.0, mode + "：必须先建立实际付费资格"):
		return false
	var remaining: float = vector.control_energy
	if mode == "disabled":
		player.apply_damage(100.0)
		player.respawn()
	elif mode == "expired":
		await _frames(125)
	var velocity := Vector2.ZERO if mode == "free" else Vector2(420, 0)
	await _prepare_second_contact(lab, velocity)
	if mode == "free":
		_click(lab.get_node("MassA").position)
	if not _check(await _wait_for_damage(0), mode + "：失效资格测试必须发生真实伤害"):
		return false
	if not _check(reaction_events == 0 and is_equal_approx(vector.control_energy, remaining), mode + "：失效的资格不能产生能量"):
		return false
	print("INVALIDATED ", mode, " recovered=", reaction_total)
	await _dispose(lab)
	return true

func _check_unpaid() -> bool:
	var lab := _fixture(_config(true, false))
	var vector := lab.get_node("VectorSystem")
	# 夹具提供初始运动速度；通过正常输入执行同方向零成本折轨，再发生真实碰撞。
	await _prepare_second_contact(lab, Vector2(420, 0))
	var a := lab.get_node("MassA") as RigidBody2D
	_mouse(MOUSE_BUTTON_RIGHT, true, a.position)
	await _frames(2)
	_mouse(MOUSE_BUTTON_RIGHT, false, a.position + Vector2(200, 0))
	await _frames(2)
	if not _check(vector.feedback == "REDIRECT APPLIED" and is_equal_approx(vector.control_energy, 100.0), "同向折轨必须不产生正成本"):
		return false
	if not _check(await _wait_for_damage(0), "零成本折轨必须产生真实接触以验证无奖励"):
		return false
	if not _check(reaction_events == 0 and reaction_total == 0.0, "零成本折轨不得产生回收资格"):
		return false
	print("UNPAID recovered=", reaction_total)
	await _dispose(lab)
	return true

func _check_reserve() -> bool:
	var lab := _fixture(_config(false, true))
	var vector := lab.get_node("VectorSystem")
	var player := lab.get_node("Player") as CharacterBody2D
	var cost := await _paid_redirect(lab, Vector2(240, 100))
	if not _check(cost > 30.0, "储备测试必须消耗超过储备上限的能量"):
		return false
	var remaining: float = vector.control_energy
	await _frames(20)
	if not _check(reserve_total == 0.0 and vector.reserve_remaining == 30.0, "付费后的 45 帧延迟内不得恢复"):
		return false
	# 在延迟到期前重新锁定夹具，锁定期间不转移储备。
	await _prepare_second_contact(lab, Vector2(50, 0))
	var a := lab.get_node("MassA") as RigidBody2D
	_mouse(MOUSE_BUTTON_RIGHT, true, a.position)
	await _frames(2)
	if not _check(vector.locked_target == a, "储备暂停测试必须处于锁定状态"):
		return false
	await _frames(50)
	if not _check(vector.locked_target == a and reserve_total == 0.0, "锁定期间即使延迟到期也不得恢复"):
		return false
	player.apply_damage(100.0)
	await _frames(100)
	if not _check(reserve_total == 0.0 and is_equal_approx(vector.control_energy, remaining), "失效期间不能转移储备"):
		return false
	player.respawn()
	await _frames(60)
	if not _check(reserve_total > 9.0 and reserve_total < 11.0, "储备应按每秒 10 点转移"):
		return false
	await _frames(150)
	if not _check(absf(reserve_total - 30.0) < 0.001 and vector.reserve_remaining < 0.001 and absf(vector.control_energy - (remaining + 30.0)) < 0.001, "储备总恢复必须限制为房间 30 点"):
		return false
	player.apply_damage(100.0)
	player.respawn()
	await _frames(70)
	if not _check(absf(reserve_total - 30.0) < 0.001 and vector.reserve_remaining < 0.001, "玩家重启不能刷新储备"):
		return false
	print("RESERVE paid=", cost, " recovered=", reserve_total, " remaining=", vector.control_energy)
	await _dispose(lab)
	return true

func _check_capacity() -> bool:
	var lab := _fixture(_config(false, true))
	var vector := lab.get_node("VectorSystem")
	await _prepare_second_contact(lab, Vector2(50, 0))
	var a := lab.get_node("MassA") as RigidBody2D
	_mouse(MOUSE_BUTTON_RIGHT, true, a.position)
	await _frames(2)
	_mouse(MOUSE_BUTTON_RIGHT, false, a.position + Vector2(0, -160))
	await _frames(2)
	var cost: float = 100.0 - vector.control_energy
	if not _check(cost > 0.0 and cost < 30.0, "容量测试必须建立小于储备的正成本"):
		return false
	await _frames(160)
	if not _check(is_equal_approx(vector.control_energy, 100.0) and absf(reserve_total - cost) < 0.001 and absf(vector.reserve_remaining - (30.0 - cost)) < 0.001, "达到容量后必须保留未使用的储备"):
		return false
	print("CAPACITY paid=", cost, " recovered=", reserve_total, " reserve=", vector.reserve_remaining)
	await _dispose(lab)
	return true

func _check_full_combo() -> bool:
	var config := load("res://resources/equipment/recovery_combo.tres") as Driver
	var lab := _fixture(config)
	var vector := lab.get_node("VectorSystem")
	var cost := await _paid_redirect(lab, lab.get_node("EnemyA").position)
	if not _check(cost > 0.0 and await _wait_for_damage(0), "四槽组合必须真实命中"):
		return false
	await _frames(230)
	if not _check(reaction_events == 1 and absf(reaction_total - cost * 0.25) < 0.01 and absf(reserve_total - 30.0) < 0.001 and absf(vector.control_energy - (100.0 - cost + reaction_total + reserve_total)) < 0.01 and vector.control_energy <= 100.0, "四槽组合总能量必须满足实际支付和有限恢复守恒"):
		return false
	print("FULL COMBO paid=", cost, " reaction=", reaction_total, " reserve=", reserve_total, " energy=", vector.control_energy)
	await _dispose(lab)
	return true

# 其他物体即使造成真实伤害，也不能领取已付费目标的回收资格。
func _check_other_source() -> bool:
	var lab := _fixture(_config(true, false))
	var vector := lab.get_node("VectorSystem")
	var cost := await _paid_redirect(lab, Vector2(240, 100))
	if not _check(cost > 0.0, "来源测试必须先支付折轨成本"):
		return false
	var remaining: float = vector.control_energy
	var a := lab.get_node("MassA") as RigidBody2D
	var b := lab.get_node("MassB") as RigidBody2D
	var enemy := lab.get_node("EnemyA") as RigidBody2D
	await process_frame
	_reset_body(a, Vector2(1500, 100), Vector2.ZERO)
	b.freeze = false
	b.gravity_scale = 0.0
	b.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	b.linear_damp = 0.0
	_reset_body(b, Vector2(350, 575), Vector2(420, 0))
	_reset_body(enemy, Vector2(510, 575), Vector2.ZERO)
	await _frames(3)
	if not _check(await _wait_for_damage(0), "其他来源必须实际造成敌人伤害"):
		return false
	if not _check(reaction_events == 0 and is_equal_approx(vector.control_energy, remaining), "其他物体不能领取该目标的回收资格"):
		return false
	print("OTHER SOURCE recovered=", reaction_total)
	await _dispose(lab)
	return true

# 有真实接触但没有实际生命损失时不得回收。
func _check_no_damage() -> bool:
	var lab := _fixture(_config(true, false))
	var vector := lab.get_node("VectorSystem")
	var cost := await _paid_redirect(lab, Vector2(240, 100))
	if not _check(cost > 0.0, "低速测试必须先支付折轨成本"):
		return false
	var remaining: float = vector.control_energy
	var enemy := lab.get_node("EnemyA") as RigidBody2D
	await process_frame
	var a := lab.get_node("MassA") as RigidBody2D
	_reset_body(a, Vector2(440, 540), Vector2(50, 0))
	_reset_body(enemy, Vector2(510, 540), Vector2.ZERO)
	await _frames(65)
	if not _check(enemy.linear_velocity.length() > 10.0 and damage_events == 0 and is_equal_approx(enemy.health, enemy.max_health) and reaction_events == 0 and is_equal_approx(vector.control_energy, remaining), "低速真实接触不得触发回收"):
		return false
	print("NO DAMAGE recovered=", reaction_total)
	await _dispose(lab)
	return true
