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
const CHARGER_TEXTURE := preload("res://assets/guards/guard-charger.png")
const SHOOTER_TEXTURE := preload("res://assets/guards/guard-shooter.png")
const SENTINEL_TEXTURE := preload("res://assets/guards/guard-sentinel.png")
const GUARD_DANGER := Color("D97470")
const GUARD_WARNING := Color("F2BF78")
const GUARD_PANEL := Color("101922")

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
		shot.show_tracer = true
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
	var health_ratio := clampf(health / maxf(max_health, 0.001), 0.0, 1.0)
	var tint := GUARD_WARNING if attack_state == AttackState.WINDUP else GUARD_DANGER
	draw_circle(Vector2.ZERO, 26.0, Color(tint, 0.08))
	# 外壳按守卫行为选择。悬空的被动守卫仍戴圆形护壳，便于区分射击守卫。
	match behavior:
		Behavior.GROUND_CHARGER:
			_draw_ground_charger(tint)
		Behavior.AIR_SHOOTER:
			_draw_air_shooter(tint)
		_:
			draw_texture_rect(SENTINEL_TEXTURE, Rect2(-20, -20, 40, 40), false)
			draw_line(Vector2(0, -4), Vector2(0, 4), tint, 3.0, true)
	draw_set_transform(Vector2.ZERO, -global_rotation)
	_draw_attack_warning()
	draw_rect(Rect2(-23, -35, 46, 5), GUARD_PANEL)
	draw_rect(Rect2(-22, -34, 44.0 * health_ratio, 3), GUARD_DANGER)
	var width := ThemeDB.fallback_font.get_string_size(tr(enemy_label), HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	draw_string_outline(ThemeDB.fallback_font, Vector2(-width * 0.5, 39), tr(enemy_label), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, GUARD_PANEL)
	draw_string(ThemeDB.fallback_font, Vector2(-width * 0.5, 39), tr(enemy_label), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("EF9187"))
	draw_set_transform(Vector2.ZERO)

# 抵消刚体旋转，仅让外壳的撞角按房间中的冲撞方向翻转。
func _draw_ground_charger(tint: Color) -> void:
	var facing := _ground_facing()
	var retraction := 4.0 * (1.0 - attack_remaining / GROUND_WINDUP) if attack_state == AttackState.WINDUP else 0.0
	var offset := Vector2(-retraction * facing, 0.0).rotated(-global_rotation)
	draw_set_transform(offset, -global_rotation, Vector2(facing, 1.0))
	draw_texture_rect(CHARGER_TEXTURE, Rect2(-30, -23, 60, 44), false)
	draw_line(Vector2(0, -2), Vector2(7, -2), tint, 2.4, true)
	draw_set_transform(Vector2.ZERO)

# 翼片随实际蓄力进度向外展开。炮口对准蓄力开始时的固定方向，发射或被打断时收起。
func _draw_air_shooter(tint: Color) -> void:
	if attack_state == AttackState.WINDUP:
		var charge := smoothstep(0.0, AIR_WINDUP, AIR_WINDUP - attack_remaining)
		for side in [-1.0, 1.0]:
			var pivot := Vector2(17 * side, 3)
			var tip := Vector2((25 + charge * 15) * side, -5 - charge * 16)
			var heel := tip + Vector2(-8 * side, 15)
			draw_colored_polygon(PackedVector2Array([pivot, tip, heel, pivot + Vector2(0, 8)]), Color("2B424C"))
			draw_line(pivot, tip, Color("9AAFAF"), 3.0, true)
			draw_line(heel, tip, Color(tint, 0.4 + charge * 0.6), 2.5, true)
		draw_circle(Vector2.ZERO, 22 + 18 * charge, Color(tint, 0.1 * charge))
	draw_texture_rect(SHOOTER_TEXTURE, Rect2(-32, -22, 64, 44), false)
	if attack_state == AttackState.WINDUP:
		var aim := attack_direction.rotated(-global_rotation)
		var muzzle := aim * (14.0 + 9.0 * (1.0 - attack_remaining / AIR_WINDUP))
		draw_line(aim * 4, muzzle, GUARD_PANEL, 9.0, true)
		draw_line(aim * 4, muzzle, tint, 3.0, true)
		draw_circle(muzzle, 8.0, Color(tint, 0.23))
		draw_circle(muzzle, 3.5, Color("FFF1C4"))
	draw_circle(Vector2.ZERO, 3.5, tint)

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
	var tint := GUARD_WARNING
	var ground_attack := behavior == Behavior.GROUND_CHARGER
	var duration := GROUND_WINDUP if ground_attack else AIR_WINDUP
	var progress := clampf(1.0 - attack_remaining / duration, 0.0, 1.0)
	draw_arc(Vector2.ZERO, 28.0, 0.0, TAU, 36, Color(GUARD_PANEL, 0.82), 5.0, true)
	draw_arc(Vector2.ZERO, 28.0, -PI / 2.0, -PI / 2.0 + TAU * progress, 36, tint, 2.8, true)
	var side := attack_direction.orthogonal()
	if ground_attack:
		# 宽箭头说明冲撞方向，避免和射击的细瞄准线混淆。
		for distance: float in [43.0, 68.0, 93.0]:
			var tip := attack_direction * distance
			var heel := tip - attack_direction * 10.0
			var points := PackedVector2Array([heel + side * 7.0, tip, heel - side * 7.0])
			draw_polyline(points, GUARD_PANEL, 5.0, true)
			draw_polyline(points, tint, 2.2, true)
	else:
		# 暗描边让射线在机库夕照和冷色墙面上都可辨认。
		draw_dashed_line(attack_direction * 33.0, attack_direction * AIR_RANGE, Color(GUARD_PANEL, 0.8), 3.5, 9.0)
		draw_dashed_line(attack_direction * 33.0, attack_direction * AIR_RANGE, Color(tint, 0.92), 1.6, 9.0)
		var tip := attack_direction * 59.0
		var heel := tip - attack_direction * 12.0
		draw_colored_polygon(PackedVector2Array([tip, heel + side * 4.0, heel - side * 4.0]), tint)
	var font := ThemeDB.fallback_font
	var text := tr("CHARGE" if ground_attack else "SHOT AIM")
	var label := Vector2(-font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x * 0.5, -46.0)
	draw_string_outline(font, label, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 4, GUARD_PANEL)
	draw_string(font, label, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tint)
