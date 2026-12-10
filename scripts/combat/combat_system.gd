extends Node
## Combat System 的第一段实现。接收物理敌人的碰撞事件并提供简短反馈。

signal collision_resolved(enemy: RigidBody2D, damage: float, remaining_health: float)

@onready var log_label: Label = get_node("../Interface/CombatLog")
var last_event := "COMBAT SYSTEM / WAITING FOR IMPACT"

func _ready() -> void:
	for node in get_tree().get_nodes_in_group("vector_enemies"):
		_connect_enemy(node)
	_update_log()

func _process(_delta: float) -> void:
	_update_log()

func _connect_enemy(node: Node) -> void:
	if node.has_signal("damage_taken"):
		node.damage_taken.connect(_on_enemy_damage.bind(node))
	if node.has_signal("destroyed"):
		node.destroyed.connect(_on_enemy_destroyed.bind(node))

func _on_enemy_damage(amount: float, remaining_health: float, enemy: RigidBody2D) -> void:
	last_event = "IMPACT  %s  -%0.1f HP  /  %0.1f REMAINING" % [enemy.name, amount, remaining_health]
	collision_resolved.emit(enemy, amount, remaining_health)

func _on_enemy_destroyed(enemy: RigidBody2D) -> void:
	last_event = "TARGET DISABLED  %s" % enemy.name

func _update_log() -> void:
	log_label.text = last_event
