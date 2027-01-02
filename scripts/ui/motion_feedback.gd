extends Node2D
## 只读视觉反馈。记录有限数量的运动采样与事件快照，不持有已经销毁的物体引用。
const VECTOR := Color("65DACE")
const IMPACT := Color("D97470")
const RELAY := Color("D6AD77")
const TRANSFER_LABEL := "TRANSFER"
const MAX_EFFECTS := 24
const MAX_TRAILS := 24
const MAX_POINTS := 12
const SAMPLE_INTERVAL := 3
enum EffectKind { PULSE, REDIRECT, IMPACT }

var _effects: Array[Dictionary] = []
var _trails: Dictionary[int, PackedVector2Array] = {}
var _trail_colors: Dictionary[int, Color] = {}
var _sample_frame := 0

func _ready() -> void:
	z_index = 4
	var vector := get_parent().get_node("VectorSystem")
	var combat := get_parent().get_node("CombatSystem")
	vector.impulse_applied.connect(_on_impulse)
	vector.target_locked.connect(_hide_impulse_caption)
	vector.redirect_committed.connect(_on_redirect)
	combat.kinetic_contact.connect(_on_contact)
	combat.enemy_impact.connect(_on_enemy_impact)
	# 机关仅在实际路线房间存在；反馈使用机关真实事件，不改变物理状态。
	var field := get_parent().get_node_or_null("BrakingField")
	if field != null:
		field.braked.connect(_on_braked)
	for receiver in get_parent().get_node("CombatRoom").momentum_switches():
		receiver.activated.connect(_on_switch_activated)

func _on_impulse(body: RigidBody2D, impulse: Vector2) -> void:
	_add_effect(body.global_position, VECTOR, "IMPULSE", impulse.normalized())
	var pulse: Dictionary = _effects.back()
	pulse.impulse_target_id = body.get_instance_id()

# 锁定报价会覆盖同一目标的冲击文字，保留冲击动画。
func _hide_impulse_caption(body: RigidBody2D) -> void:
	var target_id := body.get_instance_id()
	for effect in _effects:
		if effect.get("impulse_target_id") == target_id:
			effect.text = ""

func _on_redirect(body: RigidBody2D, _before: Vector2, current: Vector2, cost: float) -> void:
	_hide_impulse_caption(body)
	# 贴地释放后鼠标仍可能悬停在配重上，耗能反馈显示在悬停说明上方。
	var rise := 28.0 if body.global_position.y > 520 else 0.0
	_add_effect(body.global_position, VECTOR, tr("REDIRECT  -%.1f") % cost, current.normalized(), rise, EffectKind.REDIRECT)

func _on_contact(a: RigidBody2D, b: RigidBody2D, speed: float) -> void:
	if speed >= 80.0 and a.is_in_group("kinetic_objects") and b.is_in_group("kinetic_objects"):
		_add_effect((a.global_position + b.global_position) * 0.5, RELAY, TRANSFER_LABEL, Vector2.ZERO)

func _on_enemy_impact(source: RigidBody2D, enemy: RigidBody2D, damage: float) -> void:
	# 只取碰撞时的方向和归属。命中后即使来源或守卫销毁也能画完。
	var direction := source.global_position.direction_to(enemy.global_position)
	var returned: bool = source.is_in_group("guard_projectiles") and source.player_controlled
	_add_effect(enemy.global_position, VECTOR if returned else IMPACT, tr("-%.0f HP") % damage, direction, 0.0, EffectKind.IMPACT)

func _on_braked(body: RigidBody2D, before: Vector2, after: Vector2) -> void:
	if before.length() <= 0.0:
		return
	var decrease := 100.0 * (1.0 - after.length() / before.length())
	# 减速后立即再冲击时，两条提示会出现在同一物体附近。将减速文字抬高。
	_add_effect(body.global_position, Color("8CA9BA"), tr("BRAKE  -%.0f%%") % decrease, after.normalized(), 22.0)

func _on_switch_activated(body: RigidBody2D, _momentum: float) -> void:
	# 开关自身显示实测动量，这里只在触发刚体处绘制短时圆环。
	_add_effect(body.global_position, VECTOR, "", Vector2.ZERO)

func _add_effect(point: Vector2, tint: Color, text: String, direction: Vector2, label_rise: float = 0.0, kind := EffectKind.PULSE) -> void:
	if _effects.size() >= MAX_EFFECTS:
		_effects.pop_front()
	_effects.append({"point": to_local(point), "color": tint, "text": text, "direction": direction,
		"age": 0.0, "label_rise": label_rise, "kind": kind})

func _physics_process(_delta: float) -> void:
	_sample_frame += 1
	if _sample_frame % SAMPLE_INTERVAL != 0:
		return
	var seen: Dictionary[int, bool] = {}
	for child in get_parent().get_children():
		var body := child as RigidBody2D
		if body == null or body.is_queued_for_deletion() or body.linear_velocity.length() < 45.0:
			continue
		if seen.size() >= MAX_TRAILS:
			break
		var id := body.get_instance_id()
		seen[id] = true
		var points: PackedVector2Array = _trails.get(id, PackedVector2Array())
		if points.size() >= MAX_POINTS:
			points.remove_at(0)
		var position_sample := to_local(body.global_position)
		# 避免跨重置或瞬移绘制一条伪造轨迹。
		if not points.is_empty() and points[-1].distance_to(position_sample) > 160.0:
			points.clear()
		var incoming: bool = body.is_in_group("guard_projectiles") and not body.player_controlled
		var tint := IMPACT if incoming or body.is_in_group("vector_enemies") else VECTOR
		# 折回后从新方向开始采样，避免把入射轨迹改成玩家颜色。
		if _trail_colors.get(id, tint) != tint:
			points.clear()
		points.append(position_sample)
		_trails[id] = points
		_trail_colors[id] = tint
	for id in _trails.keys():
		if not seen.has(id):
			_trails.erase(id)
			_trail_colors.erase(id)

func _process(delta: float) -> void:
	for i in range(_effects.size() - 1, -1, -1):
		_effects[i].age += delta
		if float(_effects[i].age) >= 0.65:
			_effects.remove_at(i)
	queue_redraw()

func _draw() -> void:
	for id in _trails:
		var points := _trails[id]
		var tint := _trail_colors[id]
		for i in range(1, points.size()):
			var alpha := float(i) / float(points.size()) * 0.5
			draw_line(points[i - 1], points[i], Color(tint, alpha), 1.0 + alpha * 4.0, true)
	for effect in _effects:
		_draw_effect(effect)

func _draw_effect(effect: Dictionary) -> void:
	var age: float = effect.age
	var alpha := clampf(1.0 - age / 0.65, 0.0, 1.0)
	var point: Vector2 = effect.point
	var tint: Color = effect.color
	var direction: Vector2 = effect.direction
	match effect.kind:
		EffectKind.REDIRECT:
			# 只在实际提交后绘制双箭头，方向来自提交信号中的新速度。
			for distance: float in [23.0, 38.0]:
				var tip := point + direction * (distance + age * 95.0)
				var base := tip - direction * 10.0
				var side := direction.orthogonal() * 7.0
				var arrow := PackedVector2Array([base + side, tip, base - side])
				draw_polyline(arrow, Color("101922", alpha * 0.9), 5.0, true)
				draw_polyline(arrow, Color(tint, alpha), 2.5, true)
		EffectKind.IMPACT:
			_draw_impact(point, direction, tint, alpha)
		_:
			draw_arc(point, 20.0 + age * 65.0, 0.0, TAU, 32, Color(tint, alpha * 0.75), 2.0, true)
			if not direction.is_zero_approx():
				for offset in [-0.4, 0.0, 0.4]:
					var axis := direction.rotated(offset)
					draw_line(point + axis * (18.0 + age * 80.0), point + axis * (29.0 + age * 80.0), Color(tint, alpha), 2.0, true)
	if effect.text.is_empty():
		return
	var font := ThemeDB.fallback_font
	var label := tr(effect.text)
	var label_position := point + Vector2(-22, -40 - age * 25.0 - float(effect.label_rise))
	if effect.text == TRANSFER_LABEL:
		# 在碰撞点正上方显示传递，降低文字上浮幅度，避开更高的开关状态和冲击提示。
		label_position = point - Vector2(font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x * 0.5, 30.0 + age * 12.0)
	draw_string_outline(font, label_position, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color("101922", alpha))
	draw_string(font, label_position, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(tint, alpha))

# 冲击环先快后慢。火花沿入射方向散开，亮芯随时间衰减。
func _draw_impact(point: Vector2, direction: Vector2, tint: Color, alpha: float) -> void:
	var travel := 1.0 - alpha * alpha
	var flare := Color("FFF2CF", alpha * alpha)
	draw_circle(point, 28 * alpha, Color(tint, 0.18 * alpha))
	draw_circle(point, 11 * alpha * alpha, flare)
	draw_arc(point, 11 + 34 * travel, 0, TAU, 44, Color(tint, alpha * alpha), 2.5 * alpha, true)
	for i in range(9):
		var angle := direction.angle() + (i - 4) * 0.43
		var axis := Vector2.from_angle(angle)
		var start := point + axis * (12 + travel * (36 + 10 * (i % 3)))
		var end := start + axis * (16 - (i % 4) * 2) * alpha
		draw_line(start, end, Color(tint, alpha * 0.32), 5, true)
		draw_line(start, end, flare, 1.8, true)
