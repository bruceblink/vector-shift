extends StaticBody2D
## 实体反弹板。碰撞由 Godot 物理材质处理，此组件只核验指定刚体的真实反向速度。
signal rebound_confirmed(body: RigidBody2D, incoming: Vector2, outgoing: Vector2)

const HALF_SIZE := Vector2(10, 58)
const MIN_SPEED := 80.0
const RAIL_TEXTURE := preload("res://assets/assembly_station/rebound-rail.png")
var _pending_id := 0
var _incoming := Vector2.ZERO
var _observations_left := 0
var _confirmed_id := 0

func _ready() -> void:
	# 在下一次玩家输入和速度采样前检查接触后的物理速度。
	process_physics_priority = -20
	var puck := get_parent().get_node_or_null("ElasticPuck") as RigidBody2D
	if puck != null:
		puck.body_entered.connect(_on_puck_contact.bind(puck))
	queue_redraw()

func _on_puck_contact(other: Node, puck: RigidBody2D) -> void:
	if other != self or puck.get_parent() != get_parent():
		return
	var samples: Dictionary = get_parent().get_node("CombatSystem").velocity_samples
	var before: Vector2 = samples.get(puck.get_instance_id(), Vector2.ZERO)
	if before.x >= MIN_SPEED and before.is_finite():
		_pending_id = puck.get_instance_id()
		_incoming = before
		_observations_left = 1

func _physics_process(_delta: float) -> void:
	if _observations_left <= 0:
		return
	_observations_left -= 1
	var puck := instance_from_id(_pending_id) as RigidBody2D if is_instance_id_valid(_pending_id) else null
	if puck == null or puck.get_parent() != get_parent() or puck.is_queued_for_deletion():
		_observations_left = 0
		return
	var after: Vector2 = PhysicsServer2D.body_get_state(puck.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY)
	if after.is_finite() and after.x <= -MIN_SPEED:
		_confirmed_id = _pending_id
		_observations_left = 0
		rebound_confirmed.emit(puck, _incoming, after)
		queue_redraw()

func has_rebounded(body: RigidBody2D) -> bool:
	return is_instance_valid(body) and body.get_parent() == get_parent() and _confirmed_id == body.get_instance_id()

func _draw() -> void:
	var tint := Color("65DACE") if _confirmed_id != 0 else Color("D6AD77")
	# 外壳与实体碰撞矩形对齐，确认反弹后边缘灯才变色。
	draw_texture_rect(RAIL_TEXTURE, Rect2(-HALF_SIZE, HALF_SIZE * 2), false)
	draw_rect(Rect2(-HALF_SIZE, HALF_SIZE * 2), tint, false, 2.0)
	draw_string(ThemeDB.fallback_font, Vector2(-60, -68), tr("REBOUND RAIL"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tint)
