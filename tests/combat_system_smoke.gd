extends SceneTree
## P2 Combat System 烟雾检查。验证碰撞速度转换为敌人生命值损失。

func _init() -> void:
	call_deferred("_run_check")

func _run_check() -> void:
	var packed_scene := load("res://scenes/laboratory/motion_laboratory.tscn") as PackedScene
	var laboratory := packed_scene.instantiate()
	root.add_child(laboratory)
	await process_frame
	var enemy := laboratory.get_node("EnemyA")
	var initial_health: float = enemy.health
	enemy.resolve_impact(300.0)
	if enemy.health >= initial_health:
		push_error("高速碰撞应该降低敌人生命值")
		quit(1)
		return
	var health_after_impact: float = enemy.health
	enemy.resolve_impact(10.0)
	if not is_equal_approx(enemy.health, health_after_impact):
		push_error("低速碰撞不得造成额外伤害")
		quit(1)
		return
	print("Vector Shift P2 combat smoke check passed")
	laboratory.queue_free()
	quit(0)
