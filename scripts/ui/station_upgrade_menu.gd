extends Control
## 工段结算后预览本轮抽出的强化；第二次排除已领取项。
const Driver = preload("res://scripts/equipment/vector_driver.gd")
const Station = preload("res://scripts/world/assembly_station.gd")
const Rewards = preload("res://scripts/equipment/station_rewards.gd")
const MenuArt = preload("res://scripts/ui/menu_art.gd")
const UPGRADE_ICONS := {
	Driver.Upgrade.IMPULSE: MenuArt.IMPULSE,
	Driver.Upgrade.RANGE: MenuArt.RANGE,
	Driver.Upgrade.CAPACITY: MenuArt.CAPACITY,
	Driver.Upgrade.EFFICIENCY: MenuArt.EFFICIENCY,
}
const TITLES := {
	Driver.Upgrade.IMPULSE: "Impulse strength",
	Driver.Upgrade.RANGE: "Control range",
	Driver.Upgrade.CAPACITY: "Energy capacity",
	Driver.Upgrade.EFFICIENCY: "Redirect efficiency",
}
const STAT_KEYS := {
	Driver.Upgrade.IMPULSE: "impulse_strength",
	Driver.Upgrade.RANGE: "max_distance",
	Driver.Upgrade.CAPACITY: "max_energy",
	Driver.Upgrade.EFFICIENCY: "redirect_cost_scale",
}
const ACCENT := Color("65DACE")
const INK := Color("DEE5DF")
const MUTED := Color("A8B6BF")

signal upgrade_selected(choice: Driver.Upgrade)
signal abandon_requested
signal suspend_requested

var driver: Driver
var first_upgrade := Driver.Upgrade.NONE
var offered_upgrades: Array[Driver.Upgrade] = []
var run_seed := -1
var freight_encounter := Station.FreightEncounter.STANDARD
var previews: Dictionary[Driver.Upgrade, Label] = {}
var build_previews: Dictionary[Driver.Upgrade, Label] = {}
var installed_previews: Dictionary[Driver.Upgrade, Label] = {}
var buttons: Dictionary[Driver.Upgrade, Button] = {}
var abandon_button: Button
var suspend_button: Button
var _suspension_error: Label
var route_selector: TabBar
var route_thumbnail: TextureRect
var route_instruction: Label
var risk_toggle: CheckButton
var contract_selected := false
var contract_earned := false
var _abandon_armed := false

# 在固定的 1280 × 720 逻辑视口内布局，整块选项都能点击。
func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	MenuArt.add_background(self)
	var second := first_upgrade != Driver.Upgrade.NONE
	_label(self, tr("Run seed: %d") % run_seed, 38 if second else 30, 14, MUTED)
	_label(self, "ABANDONED ASSEMBLY STATION", 74 if second else 55, 16, ACCENT)
	_label(self, "Choose a second driver upgrade" if second else "Choose a driver upgrade", 112 if second else 82, 36, INK)
	_label(self, "Choose a different upgrade before entering Gantry." if second else "Choose a route below, then one upgrade. Rewards last until this run ends.", 176 if second else 132, 18, MUTED)
	if second:
		_label(self, tr("Installed: %s") % tr(TITLES[first_upgrade]), 208, 17, ACCENT)
	else:
		_add_route_selector()
	var base := driver.snapshot(first_upgrade)
	for choice in offered_upgrades:
		match choice:
			Driver.Upgrade.IMPULSE:
				_add_choice(choice, "impulse_strength", base, "Launch freight and orbs faster")
			Driver.Upgrade.RANGE:
				_add_choice(choice, "max_distance", base, "Catch incoming orbs earlier")
			Driver.Upgrade.CAPACITY:
				_add_choice(choice, "max_energy", base, "Store more energy for redirects")
			Driver.Upgrade.EFFICIENCY:
				_add_choice(choice, "redirect_cost_scale", base, "Spend less energy on redirects")
	if not second:
		_add_contract_selector()
	elif contract_selected:
		_label(self, "Contract fulfilled: choose from all remaining upgrades." if contract_earned else "Contract failed: normal two-choice reward.", 550, 18, ACCENT if contract_earned else MUTED)
	if not buttons.is_empty():
		var first_control: Control = buttons.values()[0] if second else route_selector
		first_control.grab_focus()
	abandon_button = Button.new()
	abandon_button.text = "ABANDON TRIAL"
	abandon_button.position = Vector2(648, 608)
	abandon_button.size = Vector2(224, 44)
	abandon_button.focus_mode = Control.FOCUS_NONE
	abandon_button.pressed.connect(_request_abandon)
	add_child(abandon_button)
	suspend_button = Button.new()
	suspend_button.text = "Save run and return"
	suspend_button.position = Vector2(408, 608)
	suspend_button.size = Vector2(224, 44)
	suspend_button.pressed.connect(suspend_requested.emit)
	add_child(suspend_button)
	_suspension_error = _label(self, "", 664, 15, Color("FFB084"))

func show_suspension_error() -> void:
	_suspension_error.text = "Could not save the run. You can keep playing."

# 路线在同一视口显示，使用原生页签响应鼠标和左右方向键。
func _add_route_selector() -> void:
	route_thumbnail = TextureRect.new()
	route_thumbnail.position = Vector2(76, 174)
	route_thumbnail.size = Vector2(212, 86)
	route_thumbnail.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	route_thumbnail.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	route_thumbnail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(route_thumbnail)
	route_selector = TabBar.new()
	route_selector.position = Vector2(306, 174)
	route_selector.clip_tabs = false
	route_selector.scrolling_enabled = false
	route_selector.add_theme_constant_override("tab_separation", 6)
	route_selector.add_theme_font_size_override("font_size", 16)
	route_selector.add_theme_color_override("font_selected_color", ACCENT)
	route_selector.add_theme_color_override("font_unselected_color", INK)
	var normal := _style(Color("202E39"), Color("405965"))
	normal.set_content_margin_all(8)
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	var selected := normal.duplicate() as StyleBoxFlat
	selected.bg_color = Color("263D46")
	selected.border_color = ACCENT
	route_selector.add_theme_stylebox_override("tab_unselected", normal)
	route_selector.add_theme_stylebox_override("tab_selected", selected)
	var route_names := {
		Station.DispatchRoute.FREIGHT: Station.freight_route_label(freight_encounter),
		Station.DispatchRoute.RELAY: "Relay service bay",
		Station.DispatchRoute.REBOUND: "Elastic return bay",
		Station.DispatchRoute.CALIBRATION: "Brake calibration bay",
		Station.DispatchRoute.CROSSFEED: "Crossfeed bay",
	}
	for branch in route_names:
		route_selector.add_tab(route_names[branch])
		route_selector.set_tab_metadata(route_selector.tab_count - 1, branch)
	route_selector.size = Vector2(898, 42)
	add_child(route_selector)
	route_instruction = _label(self, "", 226, 16, INK)
	route_instruction.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	route_instruction.position = Vector2(306, 226)
	route_instruction.size.x = 898
	route_instruction.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	route_selector.tab_changed.connect(_update_route_preview)
	_update_route_preview(route_selector.current_tab)

# 预览只显示所选路线，主场景在领取强化时才应用选择。
func _update_route_preview(index: int) -> void:
	var branch: int = route_selector.get_tab_metadata(index)
	route_thumbnail.texture = Station.dispatch_wall_texture(branch)
	route_instruction.text = Station.dispatch_instruction(branch, freight_encounter)

# 默认不启用契约，明确展示代价和奖励；只在首项奖励前允许选择。
func _add_contract_selector() -> void:
	risk_toggle = CheckButton.new()
	risk_toggle.position = Vector2(76, 540)
	risk_toggle.size = Vector2(300, 42)
	risk_toggle.text = "Overload contract"
	risk_toggle.button_pressed = false
	add_child(risk_toggle)
	var terms := _label(self, "Contract: second bay starts at 50% energy. No damage or retry before confirming clear earns a third choice.", 554, 15, MUTED)
	terms.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	terms.position = Vector2(400, 554)
	terms.size.x = 804
	terms.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	terms.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func selected_risk_contract() -> bool:
	return is_instance_valid(risk_toggle) and risk_toggle.button_pressed

func selected_dispatch_route() -> int:
	return route_selector.get_tab_metadata(route_selector.current_tab) if is_instance_valid(route_selector) else -1

# 数值来自战斗使用的同一份快照计算，保留增幅模块叠加后的非整数结果。
func _add_choice(choice: Driver.Upgrade, stat: String, base: Dictionary, hint: String) -> void:
	var button := Button.new()
	var second := first_upgrade != Driver.Upgrade.NONE
	button.position = Vector2((76 if offered_upgrades.size() == 3 else 268) + buttons.size() * 384, 248 if second else 274)
	button.size = Vector2(360, 282 if second else 256)
	button.add_theme_stylebox_override("normal", _style(Color("202E39"), Color("405965")))
	button.add_theme_stylebox_override("hover", _style(Color("263D46"), ACCENT))
	button.add_theme_stylebox_override("pressed", _style(Color("101922"), ACCENT))
	button.pressed.connect(upgrade_selected.emit.bind(choice))
	button.draw.connect(_draw_symbol.bind(button, choice))
	add_child(button)
	buttons[choice] = button
	_label(button, TITLES[choice], 106, 23, INK)
	var upgraded := driver.snapshot(choice) if first_upgrade == Driver.Upgrade.NONE else driver.snapshot(first_upgrade, choice)
	var decimals := 5 if choice == Driver.Upgrade.EFFICIENCY else 2
	var values := "%s  →  %s" % [String.num(base[stat], decimals), String.num(upgraded[stat], decimals)]
	if choice == Driver.Upgrade.RANGE:
		values += " px"
	previews[choice] = _label(button, values, 151, 28, ACCENT)
	_label(button, hint, 222, 17, MUTED)
	# 第二奖励显示最终构筑及已安装强化的实际最终值，不改变奖励或战斗参数。
	if first_upgrade != Driver.Upgrade.NONE:
		var build_name := Rewards.build_name(first_upgrade, choice)
		build_previews[choice] = _label(button, tr("Combat build: %s") % tr(build_name), 190, 17, ACCENT)
		var installed_stat: String = STAT_KEYS[first_upgrade]
		var installed_value := String.num(upgraded[installed_stat], 5 if first_upgrade == Driver.Upgrade.EFFICIENCY else 2)
		if first_upgrade == Driver.Upgrade.RANGE:
			installed_value += " px"
		installed_previews[choice] = _label(button, tr("%s: %s") % [tr(TITLES[first_upgrade]), installed_value], 252, 15, MUTED)

# 子标签让鼠标事件直接到达按钮，方向键与确认键交给原生焦点处理。
func _label(parent: Control, value: String, y: float, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	label.position.y = y
	return label

func _style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	return style

# 图标只读取奖励枚举，强化数值和点击事件仍由奖励按钮处理。
func _draw_symbol(button: Button, choice: Driver.Upgrade) -> void:
	var center := button.size * Vector2(0.5, 0.22)
	button.draw_texture_rect(UPGRADE_ICONS[choice], Rect2(center - Vector2(44, 40), Vector2(88, 80)), false)

# 与房间内的放弃操作一致，第二次点击才清除整轮进度。
func _request_abandon() -> void:
	if _abandon_armed:
		abandon_requested.emit()
	else:
		_abandon_armed = true
		abandon_button.text = "CONFIRM ABANDON"
