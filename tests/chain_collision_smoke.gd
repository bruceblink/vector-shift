extends SceneTree
## P2 Rechain 烟雾检查。验证超过速度阈值的碰撞会形成连锁事件。

func _init() -> void:
	call_deferred("_run_check")

func _run_check() -> void:
	var packed_scene := load("res://scenes/laboratory/motion_laboratory.tscn") as PackedScene
	var laboratory := packed_scene.instantiate()
	root.add_child(laboratory)
	await process_frame
	var combat_system := laboratory.get_node("CombatSystem")
	var source := laboratory.get_node("MassA") as RigidBody2D
	var target := laboratory.get_node("EnemyA") as RigidBody2D
	var initial_chain_count: int = combat_system.chain_count
	combat_system.record_collision(source, target, 240.0)
	if combat_system.chain_count != initial_chain_count + 1:
		push_error("高速碰撞应该增加连锁计数")
		quit(1)
		return
	combat_system.record_collision(source, target, 20.0)
	if combat_system.chain_count != initial_chain_count + 1:
		push_error("低速碰撞不应增加连锁计数")
		quit(1)
		return
	print("Vector Shift P2 chain collision smoke check passed")
	laboratory.queue_free()
	quit(0)
