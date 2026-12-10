extends SceneTree
## P0 工程烟雾检查。确认主场景可以加载并创建关键节点。

func _init() -> void:
	var packed_scene := load("res://scenes/laboratory/motion_laboratory.tscn") as PackedScene
	if packed_scene == null:
		push_error("无法加载 Motion Laboratory 主场景")
		quit(1)
		return
	var laboratory := packed_scene.instantiate()
	if laboratory.get_node_or_null("Player") == null:
		push_error("主场景缺少 Player")
		quit(1)
		return
	if laboratory.get_node("Player").get_script() == null:
		push_error("Player 未加载玩家脚本")
		quit(1)
		return
	if laboratory.get_node_or_null("MassA") == null or laboratory.get_node_or_null("MassB") == null:
		push_error("主场景缺少刚体实验物")
		quit(1)
		return
	print("Vector Shift P0 smoke check passed")
	laboratory.free()
	quit(0)
