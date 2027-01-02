extends AcceptDialog
## 装配站成长与路线记录面板，从同一份已保存记录读取数据。
const Catalog = preload("res://scripts/equipment/equipment_catalog.gd")
const Unlocks = preload("res://scripts/equipment/station_unlocks.gd")
const Progress = preload("res://scripts/core/station_progress.gd")
const Station = preload("res://scripts/world/assembly_station.gd")
const MenuArt = preload("res://scripts/ui/menu_art.gd")
const ROUTE_NAMES := {
	"freight": Station.BAYS[1], "relay": Station.RELAY_BAY,
	"rebound": Station.REBOUND_BAY, "calibration": Station.CALIBRATION_BAY,
	"crossfeed": Station.CROSSFEED_BAY,
}

var _progress: Dictionary = {}
var _recent_unlocks: PackedStringArray = []
var _summary := ""
var _view_routes := false
var _switch_button: Button

func _ready() -> void:
	theme = MenuArt.report_theme()
	exclusive = true
	ok_button_text = "CLOSE"
	_switch_button = add_button("Route records", true, "switch_progress_view")
	custom_action.connect(_on_action)

# 每次打开重新取得菜单的当前状态，不写文件或改变装配。
func open(progress: Dictionary, summary: String, recent_unlocks: PackedStringArray) -> void:
	_progress = progress.duplicate(true)
	_summary = summary
	_recent_unlocks = recent_unlocks.duplicate()
	_view_routes = false
	_refresh()
	popup_centered(Vector2i(820, 450))

func _on_action(action: StringName) -> void:
	if action == &"switch_progress_view":
		_view_routes = not _view_routes
		_refresh()

func _refresh() -> void:
	title = "Route records" if _view_routes else "Module progression"
	_switch_button.text = "Module progression" if _view_routes else "Route records"
	dialog_text = _route_text() if _view_routes else _module_text()

func _module_text() -> String:
	var lines: PackedStringArray = []
	for unlocked in _recent_unlocks:
		lines.append(tr("Just unlocked: %s") % tr(unlocked))
	lines.append(_summary)
	if _progress.get("ok", false) and Unlocks.completed_runs(_progress) > 0:
		var record: Dictionary = _progress.record
		lines.append(tr("Last clear %.1f s  |  Retries %d") % [float(record.last_simulation_ms) / 1000.0, record.last_retries])
	var clears := Unlocks.completed_runs(_progress)
	lines.append("")
	for module in Catalog.MODULES:
		var threshold := Unlocks.required_clears(module.module_id)
		var available := threshold >= 0 and threshold <= clears
		var state := tr("Available in station") if available else (tr("Laboratory only") if threshold < 0 else tr("Station unlock: %d clears") % threshold)
		lines.append("%s  /  %s" % [tr(module.display_name), state])
		lines.append(Catalog.describe(module))
	return "\n".join(lines)

func _route_text() -> String:
	if not _progress.get("ok", false):
		return tr("Station record unavailable or not saved.")
	var record: Dictionary = _progress.record
	var known_runs := 0
	var cleared_routes := 0
	var lines: PackedStringArray = []
	for route_id in Progress.ROUTE_IDS:
		var route: Dictionary = record.routes[route_id]
		known_runs += route.completed_runs
		cleared_routes += int(route.completed_runs > 0)
		lines.append("\n" + tr(ROUTE_NAMES[route_id]))
		lines.append(tr("Recorded clears %d  |  Best %.1f s") % [route.completed_runs, float(route.best_simulation_ms) / 1000.0] if route.completed_runs > 0 else tr("No recorded clear"))
	lines.insert(0, tr("Routes completed: %d / %d") % [cleared_routes, Progress.ROUTE_IDS.size()])
	if known_runs < record.completed_runs:
		lines.append("\n" + tr("Earlier clears without route records: %d") % (record.completed_runs - known_runs))
	return "\n".join(lines)
