extends Button
## 每个计时入口独立显示本机纪录，切换语言只刷新文案。
const MenuArt = preload("res://scripts/ui/menu_art.gd")
var _sprint: bool
var best_ms := 0

func _init(sprint: bool) -> void:
	_sprint = sprint
	theme = MenuArt.dialog_theme()
	theme_type_variation = "PrimaryButton"
	add_theme_font_size_override("font_size", 15)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	refresh()

func refresh() -> void:
	if _sprint:
		text = tr("Three-bay sprint")
		if best_ms > 0:
			text = tr("Three-bay sprint  |  Best %.3f s") % (best_ms / 1000.0)
		tooltip_text = tr("Standard driver. Race through return, calibration and dual brake. Restart from bay one.")
	else:
		text = tr("Crossfeed time trial")
		if best_ms > 0:
			text = tr("Crossfeed time trial  |  Best %.3f s") % (best_ms / 1000.0)
		tooltip_text = tr("Use the standard driver. Clear both switches and the guard.")
	if best_ms < 0:
		tooltip_text += "\n" + tr("Personal best is unavailable.")
