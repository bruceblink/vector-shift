extends Area2D
## 减速场：每次有效进入施加一次反向冲量，仅减少实验刚体的线速度。
signal braked(body: RigidBody2D, before: Vector2, after: Vector2)

const EMITTER_TEXTURE := preload("res://assets/assembly_station/braking-emitter.png")

@export_range(0.0, 0.9) var brake_ratio := 0.45
var _pending: Dictionary[int, bool] = {}
var _inside: Dictionary[int, bool] = {}

func _ready() -> void:
	body_entered.connect(_on_entered)
	body_exited.connect(_on_exited)
	# 在矢量请求之后、Combat System 的速度采样之前执行。
	process_physics_priority = 50
	queue_redraw()

func _on_entered(node: Node) -> void:
	var body := node as RigidBody2D
	if body == null or body.get_parent() != get_parent() or not body.is_in_group("kinetic_objects"):
		return
	var id := body.get_instance_id()
	if _inside.has(id):
		return
	_inside[id] = true
	_pending[id] = true

func _on_exited(node: Node) -> void:
	_inside.erase(node.get_instance_id())
	_pending.erase(node.get_instance_id())

func _physics_process(_delta: float) -> void:
	for id in _pending.keys():
		var body := instance_from_id(id) as RigidBody2D if is_instance_id_valid(id) else null
		if body == null or body.is_queued_for_deletion() or body.freeze or not _inside.has(id):
			continue
		var before: Vector2 = PhysicsServer2D.body_get_state(body.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY)
		if not before.is_finite() or before.is_zero_approx():
			continue
		var fraction := clampf(brake_ratio, 0.0, 0.9) if is_finite(brake_ratio) else 0.0
		body.apply_central_impulse(-before * body.mass * fraction)
		var after: Vector2 = PhysicsServer2D.body_get_state(body.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY)
		braked.emit(body, before, after)
	_pending.clear()
	for id in _inside.keys():
		if not is_instance_id_valid(id):
			_inside.erase(id)

func _draw() -> void:
	var tint := Color("8CA9BA")
	draw_rect(Rect2(-45, -75, 90, 150), Color(tint, 0.10))
	draw_rect(Rect2(-45, -75, 90, 150), tint, false, 1.0)
	# 边缘发射器保留区域内部的透明度，减速范围由原 Area2D 确定。
	for y in [-75, 65]:
		draw_texture_rect(EMITTER_TEXTURE, Rect2(-45, y, 90, 10), false)
		draw_line(Vector2(-34, y + 5), Vector2(34, y + 5), tint, 1.5)
	for y in [-48, 0, 48]:
		for x in range(-36, 37, 18):
			draw_line(Vector2(x + 5, y - 15), Vector2(x - 4, y), tint, 2.0)
			draw_line(Vector2(x - 4, y), Vector2(x + 5, y + 15), tint, 2.0)
	# 教学房的地面紧贴减速场底部，把减速比例和名称一起显示在场区上方。
	var label := tr("BRAKE FIELD / -%.0f%% SPEED") % (brake_ratio * 100.0)
	draw_string(ThemeDB.fallback_font, Vector2(-47, -84), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tint)
