extends SceneTree
## P4 试玩窗口检查。确认应用入口设置 1080P 初始尺寸和最小窗口尺寸。
const MAIN = preload("res://scenes/core/prototype.tscn")
const REQUIRED_SIZE := Vector2i(1920, 1080)

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var game := MAIN.instantiate()
	root.add_child(game)
	await process_frame
	var configured_width := int(ProjectSettings.get_setting("display/window/size/window_width_override", 0))
	var configured_height := int(ProjectSettings.get_setting("display/window/size/window_height_override", 0))
	if configured_width != REQUIRED_SIZE.x or configured_height != REQUIRED_SIZE.y:
		push_error("窗口初始尺寸配置错误：%sx%s" % [configured_width, configured_height])
		quit(1)
		return
	var display := DisplayServer.get_name()
	if display == "headless":
		print("Vector Shift 1080P config passed; headless display cannot expose minimum size")
	else:
		var minimum := DisplayServer.window_get_min_size()
		if minimum != REQUIRED_SIZE:
			push_error("窗口最小尺寸错误：%s" % minimum)
			quit(1)
			return
		print("Vector Shift 1080P window minimum passed: %s" % minimum)
	game.queue_free()
	quit(0)
