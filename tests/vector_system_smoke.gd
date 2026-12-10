extends SceneTree
## P1 Vector System 烟雾检查。验证质量、距离和折轨速度约束。

func _init() -> void:
	call_deferred("_run_check")

func _run_check() -> void:
	var packed_scene := load("res://scenes/laboratory/motion_laboratory.tscn") as PackedScene
	var laboratory := packed_scene.instantiate()
	root.add_child(laboratory)
	await process_frame
	var vector_system := laboratory.get_node("VectorSystem")
	var mass_a := laboratory.get_node("MassA") as RigidBody2D
	var mass_b := laboratory.get_node("MassB") as RigidBody2D
	if not vector_system._can_control(mass_a):
		push_error("MassA 应该满足质量和距离限制")
		quit(1)
		return
	mass_b.global_position = Vector2(1600, 500)
	if vector_system._can_control(mass_b):
		push_error("超出距离的 MassB 不应满足操控限制")
		quit(1)
		return
	mass_a.linear_velocity = Vector2(120, 0)
	vector_system.locked_target = mass_a
	vector_system.locked_speed = 120.0
	vector_system._complete_redirect()
	if vector_system.control_energy >= vector_system.MAX_ENERGY:
		push_error("折轨应该消耗控制能量")
		quit(1)
		return
	if not is_equal_approx(mass_a.linear_velocity.length(), 120.0):
		push_error("基础折轨应该保持原有速率")
		quit(1)
		return
	print("Vector Shift P1 vector system smoke check passed")
	laboratory.queue_free()
	quit(0)
