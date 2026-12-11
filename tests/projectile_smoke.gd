extends SceneTree
## P2 敌方弹体烟雾检查。验证弹体是可操控刚体并能命中玩家。

func _init() -> void:
	call_deferred("_run_check")

func _run_check() -> void:
	var packed_scene := load("res://scenes/laboratory/motion_laboratory.tscn") as PackedScene
	var laboratory := packed_scene.instantiate()
	root.add_child(laboratory)
	await process_frame
	var projectile := laboratory.get_node("EnemyProjectile") as RigidBody2D
	var player := laboratory.get_node("Player")
	if projectile.mass > 3.0 or projectile.collision_layer != 4:
		push_error("敌方弹体应该满足 Vector System 的质量和目标层限制")
		quit(1)
		return
	var initial_health: float = player.health
	projectile._on_body_entered(player)
	if not is_equal_approx(player.health, initial_health - projectile.damage):
		push_error("敌方弹体命中应该造成玩家伤害")
		quit(1)
		return
	print("Vector Shift P2 projectile smoke check passed")
	laboratory.queue_free()
	quit(0)
