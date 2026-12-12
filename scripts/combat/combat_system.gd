extends Node
## Combat System 在物理步末采样速度，使用下一步真实接触事件计算伤害和连锁。

signal collision_resolved(enemy: RigidBody2D, damage: float, remaining_health: float)
signal enemy_impact(source: RigidBody2D, enemy: RigidBody2D, actual_damage: float)
signal kinetic_contact(source: RigidBody2D, other: RigidBody2D, speed: float)

@onready var log_label: Label = get_node("../Interface/CombatLog")
@onready var player: CharacterBody2D = get_node("../Player")

var last_event := "COMBAT SYSTEM / WAITING FOR IMPACT"
var chain_count := 0
var velocity_samples: Dictionary[int, Vector2] = {}
var resolved_pairs: Dictionary[String, bool] = {}

func _ready() -> void:
	# 在玩家移动和 Vector System 请求完成后采样；冲量后的速度从物理服务读取。
	process_physics_priority = 100
	for node in get_parent().get_children():
		_register_body(node)
	get_parent().child_entered_tree.connect(_register_body)
	_sample_motion()
	_update_log()

# 动态发射的弹体也必须在碰撞前接入同一物理采样与去重路径。
func _register_body(node: Node) -> void:
	var body := node as RigidBody2D
	if body == null:
		return
	var handler := _on_body_entered.bind(body)
	if not body.body_entered.is_connected(handler):
		body.body_entered.connect(handler)
	if body.is_in_group("vector_enemies"):
		_connect_enemy(body)

func _physics_process(_delta: float) -> void:
	resolved_pairs.clear()
	_sample_motion()

func _process(_delta: float) -> void:
	_update_log()

func _sample_motion() -> void:
	# 每步替换样本，不保留已删除刚体的引用。
	velocity_samples.clear()
	velocity_samples[player.get_instance_id()] = player.get_real_velocity()
	for node in get_parent().get_children():
		var body := node as RigidBody2D
		if body != null and not body.is_queued_for_deletion():
			var velocity: Vector2 = PhysicsServer2D.body_get_state(body.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY)
			velocity_samples[body.get_instance_id()] = velocity

func _connect_enemy(body: RigidBody2D) -> void:
	var damage_handler := _on_enemy_damage.bind(body)
	var destroyed_handler := _on_enemy_destroyed.bind(body)
	if not body.damage_taken.is_connected(damage_handler):
		body.damage_taken.connect(damage_handler)
	if not body.destroyed.is_connected(destroyed_handler):
		body.destroyed.connect(destroyed_handler)

func _on_body_entered(other: Node, source: RigidBody2D) -> void:
	# 不处理静态世界；敌人与玩家、刚体之间的接触采用同一步采样。
	if not is_instance_valid(other) or not is_instance_valid(source):
		return
	if other != player and not other is RigidBody2D:
		return
	var source_id := source.get_instance_id()
	var other_id := other.get_instance_id()
	if not velocity_samples.has(source_id) or not velocity_samples.has(other_id):
		return
	# 两个刚体可能各发出一次 body_entered，同一对实例只结算一次。
	var pair := "%d:%d" % [mini(source_id, other_id), maxi(source_id, other_id)]
	if resolved_pairs.has(pair):
		return
	resolved_pairs[pair] = true
	var speed: float = velocity_samples[source_id].distance_to(velocity_samples[other_id])
	if other == player:
		if source.is_in_group("vector_enemies"):
			var damage := maxf(0.0, (speed - source.impact_threshold) * 0.08)
			player.apply_damage(damage)
		# 敌方弹体保留自身一次性命中规则，不重复伤害玩家。
		return
	var other_body := other as RigidBody2D
	record_collision(source, other_body, speed)
	kinetic_contact.emit(source, other_body, speed)
	if source.is_in_group("vector_enemies") and not source.is_queued_for_deletion():
		_resolve_enemy_impact(source, other_body, speed)
	if other_body.is_in_group("vector_enemies") and not other_body.is_queued_for_deletion():
		_resolve_enemy_impact(other_body, source, speed)

# 仅真实接触结算产生归因事件，直接调用敌人伤害函数不会产生反应奖励。
func _resolve_enemy_impact(enemy: RigidBody2D, source: RigidBody2D, speed: float) -> void:
	var previous_health: float = enemy.health
	enemy.resolve_impact(speed)
	var actual_damage: float = previous_health - enemy.health
	if actual_damage > 0.0:
		enemy_impact.emit(source, enemy, actual_damage)

func record_collision(source: RigidBody2D, other: RigidBody2D, relative_speed: float) -> void:
	if relative_speed < 80.0:
		return
	chain_count += 1
	last_event = tr("CHAIN %02d  %s / %s  /  %0.0f SPEED") % [chain_count, source.name, other.name, relative_speed]

func _on_enemy_damage(amount: float, remaining_health: float, enemy: RigidBody2D) -> void:
	last_event = tr("IMPACT  %s  -%0.1f HP  /  %0.1f REMAINING") % [tr(enemy.enemy_label), amount, remaining_health]
	collision_resolved.emit(enemy, amount, remaining_health)

func _on_enemy_destroyed(enemy: RigidBody2D) -> void:
	last_event = tr("TARGET DISABLED  %s") % tr(enemy.enemy_label)

func _update_log() -> void:
	log_label.text = last_event
