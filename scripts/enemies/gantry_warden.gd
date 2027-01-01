extends "res://scripts/enemies/kinetic_enemy.gd"
## 固定在装配站桁架上的双层核心。回击沿用守卫弹体的阵营切换与真实碰撞结算。
const ORB_SPEED := 260.0
const ORB_RADIUS := 16.0
const AIM_SECONDS := 1.20
const FOLLOW_UP_SECONDS := 0.85
const FLOOR_PULSE_SECONDS := 1.10
const FLOOR_PULSE_SPEED := 320.0
const CHASSIS_TEXTURE := preload("res://assets/assembly_station/warden-chassis.png")
const POD_TEXTURE := preload("res://assets/assembly_station/warden-pod.png")
const FLOOR_EMITTER_TEXTURE := preload("res://assets/assembly_station/warden-floor-emitter.png")
const FLOOR_PULSE_TEXTURE := preload("res://assets/assembly_station/warden-floor-pulse.png")
const CHASSIS_ORIGIN := Vector2(128, 114)
const FLOOR_EMITTER_SIZE := Vector2(64, 36)
const STEEL := Color("506671")
const DARK := Color("101922")
const DANGER := Color("D97470")
const WARNING := Color("F2BF78")
const FOLLOW_UP_WARNING := Color("F7A56B")

var _follow_up := false
var _aim_length := 0.0
var _floor_pulse := false
var _floor_pulse_next := false
@onready var _floor_muzzle: Marker2D = $FloorMuzzle

func _ready() -> void:
	super()
	_player.player_disabled.connect(_on_player_disabled)
	get_parent().get_node("CombatSystem").enemy_impact.connect(_on_core_hit)

# 核心固定在轨道上，只有物理时间推进攻击；每次预警各自锁定方向。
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
	_follow_up = false
	_floor_pulse = _floor_pulse_next
	_begin_warning(FLOOR_PULSE_SECONDS if _floor_pulse else AIM_SECONDS)

# 每次发射前独立采样玩家位置；进入预警后不再自动跟踪。
func _begin_warning(duration: float) -> void:
	var offset := _player.global_position - global_position
	_aim_length = offset.length()
	attack_direction = offset.normalized()
	if _floor_pulse:
		# 预警锁定一侧。玩家在正下方时从左侧发射，方向始终有效。
		attack_direction = Vector2.RIGHT if _player.global_position.x > _floor_muzzle.global_position.x else Vector2.LEFT
	attack_state = AttackState.WINDUP
	attack_remaining = duration
	attack_warning.emit(attack_direction, duration)

# 单独设置能量球的拾取半径，避免修改实验室守卫共享的碰撞形状。
func _launch_orb() -> void:
	var orb := SHOT.instantiate() as RigidBody2D
	var shape := CircleShape2D.new()
	shape.radius = ORB_RADIUS
	orb.get_node("CollisionShape2D").shape = shape
	var muzzle := _floor_muzzle.global_position if _floor_pulse else global_position + attack_direction * 66.0
	orb.position = get_parent().to_local(muzzle)
	orb.linear_velocity = attack_direction * (FLOOR_PULSE_SPEED if _floor_pulse else ORB_SPEED)
	orb.draw.connect(_draw_orb_ring.bind(orb, _floor_pulse))
	get_parent().add_child(orb, true)
	attacks_launched += 1
	attack_launched.emit()
	if health <= max_health * 0.5 and not _floor_pulse and not _follow_up and _room_shot_count() < MAX_ROOM_SHOTS:
		_follow_up = true
		# 追发重新瞄准，单独预警；首发弹体保持原有物理速度。
		_begin_warning(FOLLOW_UP_SECONDS)
		return
	# 只有实际发射才推进交替顺序，受击打断的预警可以在恢复后重试。
	_floor_pulse_next = _follow_up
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

# 弹体保留发射时的轮廓类型，操控后只有颜色跟随当前归属。
func _draw_orb_ring(orb: RigidBody2D, floor_pulse: bool) -> void:
	var tint := Color("65DACE") if orb.player_controlled else WARNING
	if floor_pulse:
		var extent := Vector2.ONE * ORB_RADIUS
		orb.draw_texture_rect(FLOOR_PULSE_TEXTURE, Rect2(-extent, extent * 2), false, tint)
	else:
		orb.draw_circle(Vector2.ZERO, ORB_RADIUS, Color(tint, 0.22))
		orb.draw_arc(Vector2.ZERO, ORB_RADIUS, 0.0, TAU, 32, tint, 2.0, true)

func pulse_label() -> String:
	if attack_state == AttackState.WINDUP and _floor_pulse:
		return "FLOOR PULSE AIM"
	if attack_state == AttackState.WINDUP and _follow_up:
		return "FOLLOW-UP AIM"
	return "DOUBLE PULSE" if health <= max_health * 0.5 else "SINGLE PULSE"

func _draw() -> void:
	var second_phase := health <= max_health * 0.5
	var aim_tint := FOLLOW_UP_WARNING if _follow_up or _floor_pulse else WARNING
	var tint := aim_tint if attack_state == AttackState.WINDUP else DANGER
	_draw_housing(second_phase, tint)
	for i in range(8):
		var angle := i * TAU / 8
		draw_arc(Vector2.ZERO, 34.0, angle, angle + 0.55, 8, tint, 5.0, true)
	draw_circle(Vector2.ZERO, 23.0, Color(tint, 0.22))
	draw_circle(attack_direction * 9.0, 12.0, tint)
	draw_circle(attack_direction * 9.0, 5.0, DARK)
	var title := tr(enemy_label) + "  /  " + tr(pulse_label())
	draw_string(ThemeDB.fallback_font, Vector2(-160, -139), title, HORIZONTAL_ALIGNMENT_CENTER, 320, 14, tint)
	draw_rect(Rect2(-124, -130, 248, 12), DARK)
	draw_rect(Rect2(-121, -127, 242 * health / max_health, 6), DANGER)
	draw_line(Vector2(0, -130), Vector2(0, -118), DARK, 4)
	if attack_state == AttackState.WINDUP:
		_draw_pulse_warning(aim_tint)
	var muzzle := _floor_muzzle.position
	draw_texture_rect(FLOOR_EMITTER_TEXTURE, Rect2(muzzle - FLOOR_EMITTER_SIZE / 2, FLOOR_EMITTER_SIZE), false)
	if _floor_pulse and attack_state == AttackState.WINDUP:
		draw_line(muzzle + Vector2(-11, 0), muzzle + Vector2(11, 0), aim_tint, 3, true)

# 半血后液压舱外移并露出活塞。贴图以核心为原点，只随战斗状态更新显示。
func _draw_housing(second_phase: bool, tint: Color) -> void:
	var pod_offset := 79.0 if second_phase else 59.0
	for side in [-1.0, 1.0]:
		var axis := Vector2(side, 0)
		var joint := axis * pod_offset
		var strut := axis * 42 + Vector2.UP * 70
		var strut_end := joint + Vector2.UP * 26
		draw_line(strut, strut_end, DARK, 15.0, true)
		draw_line(strut, strut_end, STEEL, 9.0, true)
		draw_line(axis * 39, joint, DARK, 22.0, true)
		draw_line(axis * 42, joint, STEEL, 12.0, true)
		draw_line(axis * 43 + Vector2.UP * 3, joint + Vector2.UP * 3, Color("83969d"), 3.0, true)
		draw_texture(POD_TEXTURE, joint - POD_TEXTURE.get_size() / 2.0)
		for y in [-16, 0, 16]:
			draw_line(joint + Vector2(-5, y), joint + Vector2(5, y), tint, 4.0)
	draw_texture(CHASSIS_TEXTURE, -CHASSIS_ORIGIN)

# 地面条带起点与炮口相同，高度与实际弹体一致。
func _draw_pulse_warning(tint: Color) -> void:
	var duration := FLOOR_PULSE_SECONDS if _floor_pulse else (FOLLOW_UP_SECONDS if _follow_up else AIM_SECONDS)
	var progress := clampf(1.0 - attack_remaining / duration, 0.0, 1.0)
	draw_arc(Vector2.ZERO, 52, -PI / 2, -PI / 2 + TAU * progress, 48, tint, 3.0, true)
	if not _floor_pulse:
		draw_dashed_line(attack_direction * 54, attack_direction * _aim_length, tint, 2, 10)
		return
	var muzzle := _floor_muzzle.position
	var end_x := to_local(Vector2(1280.0 if attack_direction.x > 0.0 else 0.0, _floor_muzzle.global_position.y)).x
	var track_end := Vector2(end_x, muzzle.y)
	draw_line(Vector2(0, 50), muzzle, Color(tint, 0.5), 3.0, true)
	draw_line(muzzle, track_end, Color(tint, 0.18), ORB_RADIUS * 2.0)
	# 箭头随炮口的锁定方向排列，即使不辨认颜色也能读出弹道。
	for distance in range(62, floori(muzzle.distance_to(track_end)), 84):
		var tip := muzzle + attack_direction * distance
		var tail := tip - attack_direction * 9
		draw_polyline(PackedVector2Array([tail + Vector2.UP * 6, tip, tail + Vector2.DOWN * 6]), tint, 2.0, true)
	draw_line(muzzle, muzzle.lerp(track_end, progress), tint, 2.0)
