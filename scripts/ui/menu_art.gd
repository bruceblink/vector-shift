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

# 对话框沿用同一套按钮状态。主题由调用者应用在对话框内。
static func dialog_theme() -> Theme:
	var theme := Theme.new()
	theme.set_color("font_color", "Label", Color("DEE5DF"))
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
	var pressed := button.duplicate() as StyleBoxFlat
	pressed.bg_color = Color("24373F")
	pressed.border_color = Color("527A82")
	theme.set_stylebox("pressed", "Button", pressed)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color("65DACE")
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(4)
	theme.set_stylebox("focus", "Button", focus)
	var primary := button.duplicate() as StyleBoxFlat
	primary.bg_color = Color("214048")
	primary.border_color = Color("527A82")
	theme.set_type_variation("PrimaryButton", "Button")
	theme.set_stylebox("normal", "PrimaryButton", primary)
	theme.set_color("font_color", "PrimaryButton", Color("B8EDE4"))
	return theme

static func dialog_panel(margin: float, radius: int = 8) -> StyleBoxFlat:
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("1B2933")
	panel.border_color = Color("405965")
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(radius)
	panel.set_content_margin_all(margin)
	return panel

# 两个模态控件互相接收导航，避免键盘焦点落到遮罩下方。
static func link_dialog_controls(first: Control, second: Control) -> void:
	for control: Control in [first, second]:
		var counterpart := second if control == first else first
		var path := control.get_path_to(counterpart)
		control.focus_next = path
		control.focus_previous = path
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			control.set_focus_neighbor(side, path)

static func report_theme() -> Theme:
	var theme := dialog_theme()
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("101B24")
	frame.border_color = Color("527A82")
	frame.set_border_width_all(1)
	frame.expand_margin_top = 30
	frame.set_corner_radius_all(6)
	theme.set_stylebox("embedded_border", "Window", frame)
	theme.set_color("title_color", "Window", Color("65DACE"))
	theme.set_stylebox("panel", "AcceptDialog", dialog_panel(16, 0))
	theme.set_constant("buttons_separation", "AcceptDialog", 12)
	return theme
