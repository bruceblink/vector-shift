extends SceneTree
## P2 玩家生命值烟雾检查。验证损伤、失效和 Space 重启入口的数据状态。

func _init() -> void:
	call_deferred("_run_check")

func _run_check() -> void:
	var packed_scene := load("res://scenes/laboratory/motion_laboratory.tscn") as PackedScene
	var laboratory := packed_scene.instantiate()
	root.add_child(laboratory)
	await process_frame
	var player := laboratory.get_node("Player")
	var original_position: Vector2 = player.spawn_position
	player.apply_damage(35.0)
	if not is_equal_approx(player.health, 65.0):
		push_error("玩家生命值应该按损伤量减少")
		quit(1)
		return
	player.apply_damage(100.0)
	if not player.is_disabled:
		push_error("生命值归零后玩家应该进入失效状态")
		quit(1)
		return
	player.respawn()
	if player.is_disabled or not is_equal_approx(player.health, 100.0) or player.global_position != original_position:
		push_error("玩家重启应该恢复生命值和出生位置")
		quit(1)
		return
	print("Vector Shift P2 player health smoke check passed")
	laboratory.queue_free()
	quit(0)
