extends RefCounted
## 装备与强化界面共享工业风格背景和功能图标。背景不接收输入。

const BACKGROUND := preload("res://assets/ui/menu-background.png")
const IMPULSE := preload("res://assets/ui/menu-impulse.png")
const RANGE := preload("res://assets/ui/menu-range.png")
const CAPACITY := preload("res://assets/ui/menu-capacity.png")
const EFFICIENCY := preload("res://assets/ui/menu-efficiency.png")
const REACTION := preload("res://assets/ui/menu-reaction.png")

static func add_background(parent: Control) -> void:
	var background := TextureRect.new()
	background.texture = BACKGROUND
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_SCALE
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
