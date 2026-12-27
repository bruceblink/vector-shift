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

# 两种报告共用窗口主题。保留原生按钮、焦点和窗口尺寸计算，避免影响下层装备菜单。
static func report_theme() -> Theme:
	var theme := Theme.new()
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("101B24")
	frame.border_color = Color("527A82")
	frame.set_border_width_all(1)
	frame.expand_margin_top = 30
	frame.set_corner_radius_all(6)
	theme.set_stylebox("embedded_border", "Window", frame)
	theme.set_color("title_color", "Window", Color("65DACE"))
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("1B2933")
	panel.border_color = Color("405965")
	panel.set_border_width_all(1)
	panel.set_content_margin_all(16)
	theme.set_stylebox("panel", "AcceptDialog", panel)
	theme.set_color("font_color", "Label", Color("DEE5DF"))
	theme.set_constant("buttons_separation", "AcceptDialog", 12)
	var button := StyleBoxFlat.new()
	button.bg_color = Color("101B24")
	button.border_color = Color("48616E")
	button.set_border_width_all(1)
	button.set_corner_radius_all(4)
	button.set_content_margin_all(6)
	button.content_margin_left = 14
	button.content_margin_right = 14
	theme.set_stylebox("normal", "Button", button)
	var hover := button.duplicate() as StyleBoxFlat
	hover.bg_color = Color("28444C")
	hover.border_color = Color("65DACE")
	theme.set_stylebox("hover", "Button", hover)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color("65DACE")
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(4)
	theme.set_stylebox("focus", "Button", focus)
	return theme
