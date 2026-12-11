extends RigidBody2D
## 敌方弹体。使用真实刚体速度移动，命中玩家后造成一次伤害。

@export var damage := 18.0

func _ready() -> void:
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	queue_redraw()

func _on_body_entered(body: Node) -> void:
	if body.has_method("apply_damage"):
		body.apply_damage(damage)
		queue_free()

func _draw() -> void:
	var danger := Color("D97470")
	draw_circle(Vector2.ZERO, 12.0, Color(danger, 0.18))
	draw_circle(Vector2.ZERO, 7.0, danger)
	draw_line(Vector2(-22, 0), Vector2(-8, 0), danger, 3.0)
	draw_line(Vector2(8, 0), Vector2(22, 0), Color("DEE5DF"), 2.0)
