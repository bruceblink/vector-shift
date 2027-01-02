extends CharacterBody2D
## 维护机器人。处理移动、跳跃、闪避和损伤，按当前状态绘制机体。

signal health_changed(current: float, maximum: float)
signal player_disabled
signal jumped

const SPEED := 280.0
const JUMP_VELOCITY := -470.0
const EVADE_SPEED := 620.0
const MAX_HEALTH := 100.0
const CHASSIS_TEXTURE := preload("res://assets/player/player-chassis.png")
const FOOT_TEXTURE := preload("res://assets/player/player-foot.png")
const CHASSIS_RECT := Rect2(-36, -40, 72, 56)
const VECTOR_COLOR := Color("65DACE")
const SHELL := Color("A9B7BB")
const FRAME := Color("344650")
const CORE := Color("101922")
const PLATE := Color("73858B")

var evade_time := 0.0
var health := MAX_HEALTH
var is_disabled := false
var spawn_position := Vector2.ZERO
var _facing := 1.0
var _walk_phase := 0.0
var _hit_flash := 0.0

func _ready() -> void:
	spawn_position = global_position
	health_changed.emit(health, MAX_HEALTH)

func _physics_process(delta: float) -> void:
	if is_disabled:
		if Input.is_action_just_pressed("jump"):
			respawn()
		return
	if not is_on_floor():
		velocity += get_gravity() * delta
	var direction := Input.get_axis("move_left", "move_right")
	# 同一物理步内按下并松开时，轴值已归零。只补这一帧，双向按住仍相互抵消。
	if direction == 0.0 and not Input.is_action_pressed("move_left") and not Input.is_action_pressed("move_right"):
		direction = float(Input.is_action_just_pressed("move_right")) - float(Input.is_action_just_pressed("move_left"))
	if direction != 0.0 and evade_time <= 0.0:
		velocity.x = move_toward(velocity.x, direction * SPEED, 1600.0 * delta)
	elif evade_time <= 0.0:
		velocity.x = move_toward(velocity.x, 0.0, 1800.0 * delta)
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY
		jumped.emit()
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

# 运动与损伤反馈只驱动绘制，不改变碰撞形状或速度。
func _process(delta: float) -> void:
	if absf(velocity.x) > 5.0:
		_facing = signf(velocity.x)
	if is_on_floor() and not is_disabled:
		_walk_phase += absf(velocity.x) * delta / 24.0
	_hit_flash = maxf(0.0, _hit_flash - delta)
	queue_redraw()

func apply_damage(amount: float) -> void:
	if amount <= 0.0 or is_disabled:
		return
	health = maxf(0.0, health - amount)
	_hit_flash = 0.18
	health_changed.emit(health, MAX_HEALTH)
	if health <= 0.0:
		is_disabled = true
		velocity = Vector2.ZERO
		player_disabled.emit()
	queue_redraw()

func respawn() -> void:
	evade_time = 0.0
	_facing = 1.0
	_walk_phase = 0.0
	_hit_flash = 0.0
	global_position = spawn_position
	velocity = Vector2.ZERO
	health = MAX_HEALTH
	is_disabled = false
	health_changed.emit(health, MAX_HEALTH)
	queue_redraw()

func _draw() -> void:
	var tint := VECTOR_COLOR if _hit_flash <= 0.0 else Color("F0B5A8")
	_draw_hull_meter(tint)
	if is_disabled:
		_draw_disabled()
		return
	var on_floor := is_on_floor()
	var evading := evade_time > 0.0
	var pace := clampf(absf(velocity.x) / SPEED, 0.0, 1.0) if on_floor and not evading else 0.0
	var lift := 0.0 if on_floor else clampf(-velocity.y / absf(JUMP_VELOCITY), -1.0, 1.0)
	var shell := Color.WHITE.lerp(Color("FFAC96"), minf(_hit_flash * 3.0, 0.45))
	draw_circle(Vector2(0, -5), 23.0, Color(tint, 0.06))
	# 双脚以碰撞体为基准。机身和信号灯可前倾或下沉，耐久条保持水平。
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(_facing, 1.0))
	_draw_legs(pace, 5.0 + maxf(lift, 0.0) * 3.0 if not on_floor else 0.0, 4.0 if evading else 0.0, shell)
	var pitch := 0.25 if evading else pace * 0.13 - lift * 0.15
	var bob := 4.0 if evading else absf(sin(_walk_phase)) * pace * 2.2
	draw_set_transform(Vector2(3.0 * _facing, bob) if evading else Vector2(0.0, bob), pitch * _facing, Vector2(_facing, 1.0))
	draw_texture_rect(CHASSIS_TEXTURE, CHASSIS_RECT, false, shell)
	draw_line(Vector2(-2, -22), Vector2(14, -23), tint, 2.0, true)
	draw_circle(Vector2(3, 0), 3.2, tint, true, -1.0, true)
	draw_line(Vector2(-25, -6), Vector2(-21, -6), tint, 2.0, true)
	draw_line(Vector2(25, 8), Vector2(30, 8), tint, 1.8, true)
	draw_set_transform(Vector2.ZERO)
	_draw_evade_trails(tint)

# 双腿交替抬脚，腾空时收腿。足部纹理的落点与实际碰撞体底部对齐。
func _draw_legs(pace: float, tuck: float, spread: float, shell: Color) -> void:
	var swing := sin(_walk_phase) * pace
	var lift := cos(_walk_phase) * pace
	for side: float in [-1.0, 1.0]:
		var hip := Vector2(side * 8.0, 10.0)
		var foot := Vector2(side * (12.0 + spread) + swing * side * 8.0, 21.0 - maxf(lift * side, 0.0) * 5.0 - tuck)
		var knee := hip.lerp(foot, 0.6) + Vector2(2.0, -2.0)
		draw_line(hip, knee, FRAME, 8.0, true)
		draw_line(knee, foot, FRAME, 7.0, true)
		draw_line(knee, foot, SHELL if side > 0.0 else PLATE, 2.5, true)
		draw_circle(knee, 3.0, PLATE)
		var foot_tint := shell if side > 0.0 else shell * Color("a2afb3")
		draw_texture_rect(FOOT_TEXTURE, Rect2(foot - Vector2(8, 6), Vector2(18, 10)), false, foot_tint)

# 闪避轨迹只表示既有闪避状态，不改变速度或碰撞。
func _draw_evade_trails(tint: Color) -> void:
	if evade_time > 0.0:
		for i in range(3):
			var x := -_facing * (23.0 + i * 12.0)
			draw_line(Vector2(x, -12 + i * 8), Vector2(x - _facing * 13, -12 + i * 8), Color(tint, 0.70 - i * 0.15), 2.0, true)

func _draw_hull_meter(tint: Color) -> void:
	draw_rect(Rect2(-25, -45, 50, 5), CORE)
	draw_rect(Rect2(-24, -44, 48.0 * clampf(health / MAX_HEALTH, 0.0, 1.0), 3), tint)

func _draw_disabled() -> void:
	draw_circle(Vector2.ZERO, 19.0, Color("344650"))
	draw_arc(Vector2.ZERO, 24.0, 0.0, TAU, 32, Color("D97470"), 2.0, true)
	draw_line(Vector2(-9, -8), Vector2(9, 8), Color("D97470"), 3.0)
	draw_line(Vector2(-9, 8), Vector2(9, -8), Color("D97470"), 3.0)
	draw_string(ThemeDB.fallback_font, Vector2(-52, 42), tr("DISABLED / SPACE"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("D97470"))
