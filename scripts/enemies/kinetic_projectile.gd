extends RigidBody2D
## 敌方弹体。使用真实刚体速度移动，命中玩家后造成一次伤害。

@export var damage := 18.0
@export var retire_outside_room := false
# 路线房间使用固定 1280×720 视口，允许少量边缘余量。
const ROOM_CLEANUP_BOUNDS := Rect2(-256, -256, 1792, 1232)

func _ready() -> void:
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	queue_redraw()

func _physics_process(_delta: float) -> void:
	# 离开路线房间的弹体不再参与模拟；不影响仍在可玩区域内的折轨。
	if retire_outside_room and not ROOM_CLEANUP_BOUNDS.has_point(position):
		queue_free()

func _on_body_entered(body: Node) -> void:
	if is_queued_for_deletion():
		return
	if body.has_method("apply_damage"):
		body.apply_damage(damage)
		queue_free()

func _draw() -> void:
	var danger := Color("D97470")
	draw_circle(Vector2.ZERO, 12.0, Color(danger, 0.18))
	draw_circle(Vector2.ZERO, 7.0, danger)
	draw_line(Vector2(-22, 0), Vector2(-8, 0), danger, 3.0)
	draw_line(Vector2(8, 0), Vector2(22, 0), Color("DEE5DF"), 2.0)
