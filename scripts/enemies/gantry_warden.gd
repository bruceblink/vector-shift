extends "res://scripts/enemies/kinetic_enemy.gd"
## 固定在装配站桁架上的双层核心。回击沿用守卫弹体的阵营切换与真实碰撞结算。
const ORB_SPEED := 260.0
const ORB_RADIUS := 16.0
const AIM_SECONDS := 1.20
const FOLLOW_UP_SECONDS := 0.55
const STEEL := Color("506671")
const DARK := Color("101922")
const DANGER := Color("D97470")
const WARNING := Color("F2BF78")

var _follow_up := false
var _aim_length := 0.0

func _ready() -> void:
	super()
	_player.player_disabled.connect(_on_player_disabled)
	get_parent().get_node("CombatSystem").enemy_impact.connect(_on_core_hit)

# 核心固定在轨道上，只有发射计时随物理步推进。整组预警共用同一瞄准方向。
func _physics_process(delta: float) -> void:
	if _player.is_disabled or is_queued_for_deletion():
		return
	attack_remaining = maxf(0.0, attack_remaining - delta)
	if attack_remaining > 0.00001:
		return
	if attack_state == AttackState.WINDUP:
		_launch_orb()
		return
	if _room_shot_count() >= MAX_ROOM_SHOTS:
		return
	var offset := _player.global_position - global_position
	_aim_length = offset.length()
	attack_direction = offset.normalized()
	_follow_up = false
	attack_state = AttackState.WINDUP
	attack_remaining = AIM_SECONDS
	attack_warning.emit(attack_direction, attack_remaining)

# 单独设置能量球的拾取半径，避免修改实验室守卫共享的碰撞形状。
func _launch_orb() -> void:
	var orb := SHOT.instantiate() as RigidBody2D
	var shape := CircleShape2D.new()
	shape.radius = ORB_RADIUS
	orb.get_node("CollisionShape2D").shape = shape
	orb.position = position + attack_direction * 66.0
	orb.linear_velocity = attack_direction * ORB_SPEED
	orb.draw.connect(_draw_orb_ring.bind(orb))
	get_parent().add_child(orb, true)
	attacks_launched += 1
	attack_launched.emit()
	if health <= max_health * 0.5 and not _follow_up and _room_shot_count() < MAX_ROOM_SHOTS:
		_follow_up = true
		attack_remaining = FOLLOW_UP_SECONDS
		attack_warning.emit(attack_direction, attack_remaining)
	else:
		attack_state = AttackState.RECOVERY
		attack_remaining = RECOVERY_SECONDS

# 每次碰撞最多击穿一层。高速冲击也要经历第二阶段，低速接触仍按基础阈值结算。
func resolve_impact(relative_speed: float) -> void:
	var layer_speed := impact_threshold + max_health * 0.5 / impact_scale
	super.resolve_impact(minf(relative_speed, layer_speed))

# Combat System 已发出伤害归因事件后再回收，保证反应模块能收到有效来源。
func _on_core_hit(source: RigidBody2D, enemy: RigidBody2D, _damage: float) -> void:
	if enemy != self:
		return
	source.queue_free()
	if health <= 0.0:
		for child in get_parent().get_children():
			if child.is_in_group("guard_projectiles"):
				child.queue_free()

func _draw_orb_ring(orb: RigidBody2D) -> void:
	var tint := Color("65DACE") if orb.player_controlled else WARNING
	orb.draw_circle(Vector2.ZERO, ORB_RADIUS, Color(tint, 0.22))
	orb.draw_arc(Vector2.ZERO, ORB_RADIUS, 0.0, TAU, 32, tint, 2.0, true)

# 核心外圈与碰撞半径一致。两侧机械臂只表示装甲层数，不参与碰撞。
func _draw() -> void:
	var second_phase := health <= max_health * 0.5
	var tint := WARNING if attack_state == AttackState.WINDUP else DANGER
	draw_rect(Rect2(-64, -87, 128, 18), DARK)
	for side in [-1, 1]:
		var axis := Vector2(side, 0)
		draw_line(axis * 42 + Vector2.UP * 72, axis * 42, STEEL, 11.0)
		var joint := axis * (79 if second_phase else 59)
		draw_line(axis * 36, joint, DARK, 24.0)
		draw_rect(Rect2(joint - Vector2(10, 29), Vector2(20, 58)), STEEL)
		for y in [-16, 0, 16]:
			draw_line(joint + Vector2(-6, y), joint + Vector2(6, y), tint, 4.0)
	draw_circle(Vector2.ZERO, 46.0, DARK)
	draw_arc(Vector2.ZERO, 43.0, 0, TAU, 64, STEEL, 5.0, true)
	for i in range(8):
		var angle := i * TAU / 8
		draw_arc(Vector2.ZERO, 34.0, angle, angle + 0.55, 8, tint, 5.0, true)
	draw_circle(Vector2.ZERO, 23.0, Color(tint, 0.22))
	draw_circle(attack_direction * 9.0, 12.0, tint)
	draw_circle(attack_direction * 9.0, 5.0, DARK)
	var mode := "DOUBLE PULSE" if second_phase else "SINGLE PULSE"
	var title := tr(enemy_label) + "  /  " + tr(mode)
	draw_string(ThemeDB.fallback_font, Vector2(-160, -139), title, HORIZONTAL_ALIGNMENT_CENTER, 320, 14, tint)
	draw_rect(Rect2(-124, -130, 248, 12), DARK)
	draw_rect(Rect2(-121, -127, 242 * health / max_health, 6), DANGER)
	draw_line(Vector2(0, -130), Vector2(0, -118), DARK, 4)
	if attack_state == AttackState.WINDUP:
		var duration := FOLLOW_UP_SECONDS if _follow_up else AIM_SECONDS
		var progress := 1.0 - attack_remaining / duration
		draw_arc(Vector2.ZERO, 52, -PI / 2, -PI / 2 + TAU * progress, 48, WARNING, 3.0, true)
		draw_dashed_line(attack_direction * 54, attack_direction * _aim_length, WARNING, 2, 10)
