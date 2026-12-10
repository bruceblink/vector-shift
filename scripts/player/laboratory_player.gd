extends CharacterBody2D
## 原型玩家。提供基础移动、跳跃和闪避入口，并绘制几何化维护机器人。

const SPEED := 280.0
const JUMP_VELOCITY := -470.0
const EVADE_SPEED := 620.0
const BODY_COLOR := Color("DEE5DF")
const VECTOR_COLOR := Color("65DACE")

var evade_time := 0.0

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta
	var direction := Input.get_axis("move_left", "move_right")
	if direction != 0.0 and evade_time <= 0.0:
		velocity.x = move_toward(velocity.x, direction * SPEED, 1600.0 * delta)
	elif evade_time <= 0.0:
		velocity.x = move_toward(velocity.x, 0.0, 1800.0 * delta)
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY
	if Input.is_action_just_pressed("evade") and evade_time <= 0.0:
		var evade_direction: float = sign(direction)
		if evade_direction == 0.0:
			evade_direction = sign(velocity.x)
		if evade_direction == 0.0:
			evade_direction = 1.0
		velocity.x = evade_direction * EVADE_SPEED
		evade_time = 0.18
	if evade_time > 0.0:
		evade_time -= delta
	move_and_slide()
	queue_redraw()

func _draw() -> void:
	draw_circle(Vector2.ZERO, 23.0, Color(BODY_COLOR, 0.14))
	draw_circle(Vector2.ZERO, 18.0, BODY_COLOR)
	draw_rect(Rect2(-14, -6, 28, 18), Color("576773"), true)
	draw_line(Vector2(-8, -1), Vector2(8, -1), VECTOR_COLOR, 3.0)
	draw_line(Vector2(0, -18), Vector2(0, -28), VECTOR_COLOR, 3.0)
	draw_circle(Vector2(0, -31), 4.0, VECTOR_COLOR)
	draw_line(Vector2(-23, 13), Vector2(-31, 23), BODY_COLOR, 4.0)
	draw_line(Vector2(23, 13), Vector2(31, 23), BODY_COLOR, 4.0)
