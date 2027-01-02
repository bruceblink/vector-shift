extends Button
## 每个计时入口独立显示本机纪录，切换语言只刷新文案。
const MenuArt = preload("res://scripts/ui/menu_art.gd")
const TimeTrial = preload("res://scripts/core/time_trial.gd")
const RESULTS := {
	TimeTrial.Course.CROSSFEED: "CROSSFEED CLEAR  |  %.3f s",
	TimeTrial.Course.SPRINT: "SPRINT CLEAR  |  %.3f s",
	TimeTrial.Course.INTERCEPT: "INTERCEPT CLEAR  |  %.3f s",
}
var course: TimeTrial.Course
var best_ms := 0

func _init(selected: TimeTrial.Course) -> void:
	course = selected
	theme = MenuArt.dialog_theme()
	theme_type_variation = "PrimaryButton"
	add_theme_font_size_override("font_size", 14)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	refresh()

func refresh(milliseconds := best_ms) -> void:
	best_ms = milliseconds
	if course == TimeTrial.Course.INTERCEPT:
		text = tr("Aerial relay")
		if best_ms > 0:
			text = tr("Aerial relay  |  Best %.3f s") % (best_ms / 1000.0)
		tooltip_text = tr("Strike A into B to power the switch. Return a shot to defeat the air guard.")
	elif course == TimeTrial.Course.SPRINT:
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
