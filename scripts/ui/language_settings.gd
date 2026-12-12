extends Node
## 默认跟随系统语言。玩家从装配菜单切换后，在本机保存选择。
const PATH := "user://language.cfg"

func _ready() -> void:
	var config := ConfigFile.new()
	if config.load(PATH) == OK:
		var saved: Variant = config.get_value("interface", "locale", "")
		if saved in ["en", "zh_CN"]:
			TranslationServer.set_locale(saved)
			return
	TranslationServer.set_locale("zh_CN" if TranslationServer.get_locale().begins_with("zh") else "en")

func toggle() -> void:
	var locale := "en" if TranslationServer.get_locale().begins_with("zh") else "zh_CN"
	TranslationServer.set_locale(locale)
	var config := ConfigFile.new()
	config.set_value("interface", "locale", locale)
	if config.save(PATH) != OK:
		push_warning("无法保存界面语言，本次选择仅对当前运行有效。")
