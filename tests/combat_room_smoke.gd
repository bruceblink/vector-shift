extends SceneTree
## P2 战斗房间烟雾检查。验证敌人清空后房间状态会完成。

func _init() -> void:
	call_deferred("_run_check")

func _run_check() -> void:
	var packed_scene := load("res://scenes/laboratory/motion_laboratory.tscn") as PackedScene
	var laboratory := packed_scene.instantiate()
	root.add_child(laboratory)
	await process_frame
	var room := laboratory.get_node("CombatRoom")
	if room.active_enemy_count != 2:
		push_error("基础战斗房间应该初始追踪两个敌人")
		quit(1)
		return
	laboratory.get_node("EnemyA").queue_free()
	laboratory.get_node("EnemyB").queue_free()
	await process_frame
	room.refresh_room_state()
	if not room.room_is_cleared:
		push_error("敌人全部失效后房间应该进入清场状态")
		quit(1)
		return
	print("Vector Shift P2 combat room smoke check passed")
	laboratory.queue_free()
	quit(0)
