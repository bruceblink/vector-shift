extends RigidBody2D
## 基础物理敌人。保留真实刚体运动，接收 Combat System 已结算的相对速度。

signal damage_taken(amount: float, remaining_health: float)
signal destroyed
signal attack_warning(direction: Vector2, duration: float)
signal attack_launched
signal attack_interrupted

enum Behavior { PASSIVE, GROUND_CHARGER, AIR_SHOOTER }
enum AttackState { IDLE, WINDUP, RECOVERY }
const SHOT = preload("res://scenes/physics/guard_projectile.tscn")
const GROUND_RANGE := 220.0
const AIR_RANGE := 520.0
const GROUND_WINDUP := 0.60
const AIR_WINDUP := 0.75
const GROUND_SPEED := 480.0
const SHOT_SPEED := 360.0
const RECOVERY_SECONDS := 2.5
const MAX_ROOM_SHOTS := 3
const CHARGER_ARMOR := Color("667980")
const CHARGER_PLATE := Color("A9B7BB")
const CHARGER_CORE := Color("65DACE")

@export var max_health := 40.0
@export var impact_threshold := 100.0
@export var impact_scale := 0.12
@export var enemy_label := "DRONE"
@export var behavior := Behavior.PASSIVE

var health := 40.0
var attack_state := AttackState.IDLE
var attack_direction := Vector2.ZERO
var attack_remaining := 0.0
var attacks_launched := 0
var _settled_seconds := 0.0

@onready var _player: CharacterBody2D = get_node_or_null("../Player")

func _physics_process(delta: float) -> void:
	# 敌人的主动运动只使用真实冲量，不覆盖碰撞产生的速度。
	if behavior == Behavior.PASSIVE or health <= 0.0 or is_queued_for_deletion() or freeze:
		return
	if not is_instance_valid(_player) or _player.is_disabled:
		if attack_state == AttackState.WINDUP:
			_interrupt_attack()
		return
	if attack_state == AttackState.RECOVERY:
		attack_remaining = maxf(0.0, attack_remaining - delta)
		if attack_remaining <= 0.0:
			attack_state = AttackState.IDLE
		return
	if attack_state == AttackState.WINDUP:
		if linear_velocity.length() > 60.0:
			_interrupt_attack()
			return
		attack_remaining = maxf(0.0, attack_remaining - delta)
		if attack_remaining <= 0.00001:
			_release_attack()
		return
	# 地面守卫需要稳定落地，不能把初始下落误认为外力打断。
	if linear_velocity.length() <= 45.0:
		_settled_seconds += delta
	else:
		_settled_seconds = 0.0
	if _settled_seconds >= 0.12:
		_try_begin_attack()

func _try_begin_attack() -> void:
	var offset := _player.global_position - global_position
	if linear_velocity.length() > 45.0:
		return
	if behavior == Behavior.GROUND_CHARGER:
		if absf(offset.x) < 34.0 or absf(offset.x) > GROUND_RANGE or absf(offset.y) > 65.0 or absf(linear_velocity.y) > 35.0:
			return
		var floor_ray := PhysicsRayQueryParameters2D.create(global_position, global_position + Vector2(0, 24.0), 1, [get_rid()])
		if get_world_2d().direct_space_state.intersect_ray(floor_ray).is_empty():
			return
		attack_direction = Vector2(signf(offset.x), 0.0)
		attack_remaining = GROUND_WINDUP
	elif behavior == Behavior.AIR_SHOOTER:
		if offset.length() < 40.0 or offset.length() > AIR_RANGE or _room_shot_count() >= MAX_ROOM_SHOTS:
			return
		# 世界结构阻挡射线时不开始蓄力；预警开始后方向固定，不自动跟踪。
		var ray := PhysicsRayQueryParameters2D.create(global_position, _player.global_position, 1, [get_rid()])
		if not get_world_2d().direct_space_state.intersect_ray(ray).is_empty():
			return
		attack_direction = offset.normalized()
		attack_remaining = AIR_WINDUP
	else:
		return
	attack_state = AttackState.WINDUP
	_settled_seconds = 0.0
	attack_warning.emit(attack_direction, attack_remaining)

func _release_attack() -> void:
	attack_state = AttackState.RECOVERY
	attack_remaining = RECOVERY_SECONDS
	if behavior == Behavior.GROUND_CHARGER:
		apply_central_impulse(attack_direction * mass * GROUND_SPEED)
	elif behavior == Behavior.AIR_SHOOTER:
		if _room_shot_count() >= MAX_ROOM_SHOTS:
			return
		var shot := SHOT.instantiate() as RigidBody2D
		shot.position = get_parent().to_local(global_position + attack_direction * 34.0)
		shot.linear_velocity = attack_direction * SHOT_SPEED
		get_parent().add_child(shot, true)
	else:
		return
	attacks_launched += 1
	attack_launched.emit()

func _room_shot_count() -> int:
	var count := 0
	for child in get_parent().get_children():
		if child.is_in_group("guard_projectiles") and not child.is_queued_for_deletion():
			count += 1
	return count

func _interrupt_attack() -> void:
	attack_state = AttackState.RECOVERY
	attack_remaining = RECOVERY_SECONDS
	attack_interrupted.emit()

func _ready() -> void:
	health = max_health
	process_physics_priority = 20
	contact_monitor = true
	max_contacts_reported = 8
	if behavior != Behavior.PASSIVE and is_instance_valid(_player):
		_player.player_disabled.connect(_on_player_disabled)
	queue_redraw()

func _on_player_disabled() -> void:
	if attack_state == AttackState.WINDUP:
		_interrupt_attack()

func resolve_impact(relative_speed: float) -> void:
	# 失效对象不能重复发出 destroyed 事件。
	if health <= 0.0 or is_queued_for_deletion():
		return
	var amount: float = maxf(0.0, (relative_speed - impact_threshold) * impact_scale)
	if amount <= 0.0:
		return
	health = maxf(0.0, health - amount)
	if attack_state == AttackState.WINDUP:
		_interrupt_attack()
	damage_taken.emit(amount, health)
	queue_redraw()
	if health <= 0.0:
		destroyed.emit()
		queue_free()

# 刚体旋转后刷新绘制，确保标签和生命条保持水平。
func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var danger := Color("D97470")
	var chassis := Color("344650")
	var core := Color("101922")
	var health_ratio := clampf(health / maxf(max_health, 0.001), 0.0, 1.0)
	draw_circle(Vector2.ZERO, 26.0, Color(danger, 0.08))
	# 地面机与悬空守卫具有不同轮廓，但复用原物理碰撞形状。
	if is_zero_approx(gravity_scale):
		var shell := PackedVector2Array([Vector2(-18,0),Vector2(-10,-14),Vector2(10,-14),Vector2(18,0),Vector2(10,14),Vector2(-10,14)])
		draw_colored_polygon(shell, chassis)
		draw_line(Vector2(-17, -4), Vector2(-23, 5), danger, 3.0, true)
		draw_line(Vector2(17, -4), Vector2(23, 5), danger, 3.0, true)
	elif behavior == Behavior.GROUND_CHARGER:
		_draw_ground_charger(danger, chassis, core)
	else:
		draw_circle(Vector2.ZERO, 18.0, chassis)
		for axis in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			draw_line(axis.normalized() * 12.0, axis.normalized() * 17.0, danger, 5.0, true)
	draw_arc(Vector2.ZERO, 16.0, -2.9, -0.2, 20, danger, 2.0, true)
	draw_rect(Rect2(-11, -6, 22, 12), core)
	draw_line(Vector2(-7, 0), Vector2(7, 0), danger, 3.0, true)
	draw_circle(Vector2.ZERO, 3.0, Color("F4B5A1"))
	draw_set_transform(Vector2.ZERO, -global_rotation)
	_draw_attack_warning()
	draw_rect(Rect2(-23, -35, 46, 5), core)
	draw_rect(Rect2(-22, -34, 44.0 * health_ratio, 3), danger)
	var width := ThemeDB.fallback_font.get_string_size(tr(enemy_label), HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	draw_string(ThemeDB.fallback_font, Vector2(-width * 0.5, 39), tr(enemy_label), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, danger)
	draw_set_transform(Vector2.ZERO)

# 冲撞装甲按攻击方向显示，所有形状只用于识别，不改变刚体碰撞。
func _draw_ground_charger(danger: Color, chassis: Color, core: Color) -> void:
	var facing := _ground_facing()
	var shell := PackedVector2Array([
		Vector2(-18, -11), Vector2(-13, -18), Vector2(11, -18),
		Vector2(18, -12), Vector2(21, 0), Vector2(18, 12),
		Vector2(11, 18), Vector2(-13, 18), Vector2(-18, 11),
	])
	draw_colored_polygon(shell, CHARGER_ARMOR)
	var outline := shell.duplicate()
	outline.append(shell[0])
	draw_polyline(outline, chassis, 2.0, true)
	for side in [-1.0, 1.0]:
		var tread := PackedVector2Array([
			Vector2(-13, side * 14), Vector2(-9, side * 21),
			Vector2(10, side * 21), Vector2(14, side * 14),
		])
		draw_colored_polygon(tread, chassis)
		draw_line(Vector2(-9, side * 18), Vector2(8, side * 18), CHARGER_PLATE, 2.0)
		draw_circle(Vector2(-10, side * 15), 2.5, core)
		draw_circle(Vector2(9, side * 15), 2.5, core)
	var ram := PackedVector2Array([
		Vector2(facing * 8, -12), Vector2(facing * 20, -9),
		Vector2(facing * 25, -4), Vector2(facing * 25, 4),
		Vector2(facing * 20, 9), Vector2(facing * 8, 12),
	])
	draw_colored_polygon(ram, CHARGER_PLATE)
	draw_line(Vector2(facing * 11, -5), Vector2(facing * 21, -3), danger, 2.0)
	draw_line(Vector2(facing * 11, 5), Vector2(facing * 21, 3), danger, 2.0)
	draw_rect(Rect2(-7, -6, 14, 12), core)
	draw_line(Vector2(-5, 0), Vector2(facing * 5, 0), CHARGER_CORE, 3.0, true)

func _ground_facing() -> float:
	if attack_state == AttackState.WINDUP:
		return -1.0 if attack_direction.x < 0.0 else 1.0
	if absf(linear_velocity.x) > 30.0:
		return signf(linear_velocity.x)
	if is_instance_valid(_player) and absf(_player.global_position.x - global_position.x) > 1.0:
		return signf(_player.global_position.x - global_position.x)
	return 1.0


# 预警使用固定攻击方向和进度条，不预测实际碰撞轨迹。
func _draw_attack_warning() -> void:
	if attack_state != AttackState.WINDUP:
		return
	var tint := Color("F2BF78")
	var duration := GROUND_WINDUP if behavior == Behavior.GROUND_CHARGER else AIR_WINDUP
	var progress := clampf(1.0 - attack_remaining / duration, 0.0, 1.0)
	var length := GROUND_RANGE if behavior == Behavior.GROUND_CHARGER else AIR_RANGE
	draw_arc(Vector2.ZERO, 28.0, -PI / 2.0, -PI / 2.0 + TAU * progress, 36, tint, 3.0, true)
	draw_dashed_line(attack_direction * 28.0, attack_direction * length, Color(tint, 0.65), 1.5, 10.0)
	var tip := attack_direction * 58.0
	draw_colored_polygon(PackedVector2Array([tip, tip - attack_direction * 11.0 + attack_direction.orthogonal() * 5.0, tip - attack_direction * 11.0 - attack_direction.orthogonal() * 5.0]), tint)
	draw_string(ThemeDB.fallback_font, Vector2(-35, -46), tr("CHARGE" if behavior == Behavior.GROUND_CHARGER else "SHOT AIM"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tint)
