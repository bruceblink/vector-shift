extends SceneTree
## P2 环境伤害烟雾检查。验证伤害区域遵守冷却时间。

func _init() -> void:
	call_deferred("_run_check")

func _run_check() -> void:
	var packed_scene := load("res://scenes/laboratory/motion_laboratory.tscn") as PackedScene
	var laboratory := packed_scene.instantiate()
	root.add_child(laboratory)
	await process_frame
	var player := laboratory.get_node("Player")
	var hazard := laboratory.get_node("HazardZone")
	var initial_health: float = player.health
	hazard.trigger_damage(player)
	if not is_equal_approx(player.health, initial_health - hazard.damage):
		push_error("环境伤害应该降低玩家生命值")
		quit(1)
		return
	var after_first_hit: float = player.health
	hazard.trigger_damage(player)
	if not is_equal_approx(player.health, after_first_hit):
		push_error("环境伤害冷却期间不应重复造成伤害")
		quit(1)
		return
	print("Vector Shift P2 hazard zone smoke check passed")
	laboratory.queue_free()
	quit(0)
