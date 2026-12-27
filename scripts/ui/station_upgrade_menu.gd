extends Control
## 工段结算后预览本轮抽出的强化；第二次排除已领取项。
const Driver = preload("res://scripts/equipment/vector_driver.gd")
const Station = preload("res://scripts/world/assembly_station.gd")
const Rewards = preload("res://scripts/equipment/station_rewards.gd")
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
var route_selector: OptionButton
var risk_toggle: CheckButton
var contract_selected := false
var contract_earned := false
var _abandon_armed := false

# 在固定的 1280 × 720 逻辑视口内布局，整块选项都能点击。
func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label(self, tr("Run seed: %d") % run_seed, 38, 14, MUTED)
	_label(self, "ABANDONED ASSEMBLY STATION", 74, 16, ACCENT)
	var second := first_upgrade != Driver.Upgrade.NONE
	_label(self, "Choose a second driver upgrade" if second else "Choose a driver upgrade", 112, 36, INK)
	_label(self, "Choose a different upgrade before entering Gantry." if second else "Choose a route below, then one upgrade. Rewards last until this run ends.", 176, 18, MUTED)
	if second:
		_label(self, tr("Installed: %s") % tr(TITLES[first_upgrade]), 208, 17, ACCENT)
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
		_add_route_selector()
		_add_contract_selector()
	elif contract_selected:
		_label(self, "Contract fulfilled: choose from all remaining upgrades." if contract_earned else "Contract failed: normal two-choice reward.", 550, 18, ACCENT if contract_earned else MUTED)
	if not buttons.is_empty():
		(buttons.values()[0] as Button).grab_focus()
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

# 路线在领取第一项强化前选择；第二奖励菜单不提供路线切换。
func _add_route_selector() -> void:
	route_selector = OptionButton.new()
	route_selector.position = Vector2(76, 540)
	route_selector.size = Vector2(520, 42)
	route_selector.add_item(Station.freight_route_label(freight_encounter), Station.DispatchRoute.FREIGHT)
	route_selector.add_item("Relay service bay / Momentum transfer", Station.DispatchRoute.RELAY)
	route_selector.add_item("Elastic return bay / Rebound", Station.DispatchRoute.REBOUND)
	route_selector.add_item("Brake calibration bay / Re-accelerate", Station.DispatchRoute.CALIBRATION)
	route_selector.select(0)
	add_child(route_selector)
	route_selector.get_popup().set_item_tooltip(0, tr(Station.freight_instruction(freight_encounter)))
	route_selector.get_popup().set_item_tooltip(1, tr("Transfer momentum, activate the switch and defeat the guard."))
	route_selector.get_popup().set_item_tooltip(2, tr("Bounce the puck off the rail, activate the return switch and defeat the guard."))
	route_selector.get_popup().set_item_tooltip(3, tr("Brake the cargo, impulse it again, pass the switch and defeat the guard."))

# 默认不启用契约，明确展示代价和奖励；只在首项奖励前允许选择。
func _add_contract_selector() -> void:
	risk_toggle = CheckButton.new()
	risk_toggle.position = Vector2(644, 540)
	risk_toggle.size = Vector2(560, 42)
	risk_toggle.text = "Overload contract"
	risk_toggle.button_pressed = false
	add_child(risk_toggle)
	_label(self, "Contract: second bay starts at 50% energy. No damage or retry before confirming clear earns a third choice.", 584, 15, MUTED)

func selected_risk_contract() -> bool:
	return is_instance_valid(risk_toggle) and risk_toggle.button_pressed

func selected_dispatch_route() -> int:
	return route_selector.get_selected_id() if is_instance_valid(route_selector) else -1

# 数值来自战斗使用的同一份快照计算，保留增幅模块叠加后的非整数结果。
func _add_choice(choice: Driver.Upgrade, stat: String, base: Dictionary, hint: String) -> void:
	var button := Button.new()
	button.position = Vector2((76 if offered_upgrades.size() == 3 else 268) + buttons.size() * 384, 248)
	button.size = Vector2(360, 282)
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

# 用装配站的线条和信号灯颜色分别表示冲击、可控范围和电芯。
func _draw_symbol(button: Button, choice: Driver.Upgrade) -> void:
	var center := button.size * Vector2(0.5, 0.22)
	match choice:
		Driver.Upgrade.IMPULSE:
			for x in [-26, -6, 14]:
				var tip := center + Vector2(x + 15, 0)
				button.draw_line(tip + Vector2(-18, -20), tip, ACCENT, 5, true)
				button.draw_line(tip, tip + Vector2(-18, 20), ACCENT, 5, true)
		Driver.Upgrade.RANGE:
			button.draw_circle(center, 5, ACCENT)
			for radius in [16, 28]:
				button.draw_arc(center, radius, -1.1, 1.1, 32, ACCENT, 3, true)
				button.draw_arc(center, radius, PI - 1.1, PI + 1.1, 32, ACCENT, 3, true)
		Driver.Upgrade.EFFICIENCY:
			button.draw_arc(center, 25, -PI * 0.5, PI * 1.3, 36, ACCENT, 3, true)
			button.draw_line(center + Vector2(-12, 4), center + Vector2(0, 16), ACCENT, 4, true)
			button.draw_line(center + Vector2(0, 16), center + Vector2(16, -12), ACCENT, 4, true)
		Driver.Upgrade.CAPACITY:
			button.draw_rect(Rect2(center - Vector2(30, 16), Vector2(60, 32)), ACCENT, false, 3)
			button.draw_rect(Rect2(center + Vector2(31, -7), Vector2(5, 14)), ACCENT)
			for x in [-23, -6, 11]:
				button.draw_rect(Rect2(center + Vector2(x, -10), Vector2(12, 20)), ACCENT)

# 与房间内的放弃操作一致，第二次点击才清除整轮进度。
func _request_abandon() -> void:
	if _abandon_armed:
		abandon_requested.emit()
	else:
		_abandon_armed = true
		abandon_button.text = "CONFIRM ABANDON"
