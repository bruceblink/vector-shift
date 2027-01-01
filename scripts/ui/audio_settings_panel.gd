extends Control
## 提供可在装配菜单和暂停界面打开的临时音效设置面板。
const Settings = preload("res://scripts/ui/audio_settings.gd")
const MenuArt = preload("res://scripts/ui/menu_art.gd")
const ACCENT := Color("65DACE")
const INK := Color("DEE5DF")
const MUTED := Color("A8B6BF")

signal closed

var volume_slider: HSlider
var volume_value: Label
var save_status: Label
var storage_path := Settings.PATH
var title_label: Label
var sound_effects_label: Label
var close_button: Button
var dialog_panel: PanelContainer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_interface()
	Settings.apply_saved_volume(storage_path)

# 调节时即时更新总线并保存单一音量值；0% 表示关闭音效。
func _build_interface() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.07, 0.10, 0.78)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dialog_panel = PanelContainer.new()
	dialog_panel.name = "AudioSettingsDialog"
	dialog_panel.custom_minimum_size = Vector2(520, 230)
	dialog_panel.theme = MenuArt.dialog_theme()
	dialog_panel.add_theme_stylebox_override("panel", MenuArt.dialog_panel(24))
	center.add_child(dialog_panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 16)
	dialog_panel.add_child(stack)
	title_label = Label.new()
	title_label.name = "Heading"
	title_label.text = tr("AUDIO SETTINGS")
	title_label.add_theme_font_size_override("font_size", 24)
	title_label.add_theme_color_override("font_color", ACCENT)
	stack.add_child(title_label)
	var volume_row := HBoxContainer.new()
	stack.add_child(volume_row)
	sound_effects_label = Label.new()
	sound_effects_label.name = "SoundEffectsLabel"
	sound_effects_label.text = tr("Sound effects")
	sound_effects_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sound_effects_label.add_theme_font_size_override("font_size", 17)
	sound_effects_label.add_theme_color_override("font_color", INK)
	volume_row.add_child(sound_effects_label)
	volume_value = Label.new()
	volume_value.name = "VolumeValue"
	volume_value.custom_minimum_size.x = 76
	volume_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	volume_value.add_theme_font_size_override("font_size", 17)
	volume_value.add_theme_color_override("font_color", ACCENT)
	volume_row.add_child(volume_value)
	volume_slider = HSlider.new()
	volume_slider.name = "VolumeSlider"
	volume_slider.min_value = 0.0
	volume_slider.max_value = 100.0
	volume_slider.step = 1.0
	volume_slider.custom_minimum_size = Vector2(440, 34)
	volume_slider.focus_mode = Control.FOCUS_ALL
	var track := StyleBoxFlat.new()
	track.bg_color = Color("101B24")
	track.set_corner_radius_all(3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	volume_slider.add_theme_stylebox_override("slider", track)
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = Color("527A82")
	volume_slider.add_theme_stylebox_override("grabber_area", fill)
	var focused_fill := fill.duplicate() as StyleBoxFlat
	focused_fill.bg_color = ACCENT
	volume_slider.add_theme_stylebox_override("grabber_area_highlight", focused_fill)
	volume_slider.value = Settings.effective_volume(storage_path) * 100.0
	volume_slider.value_changed.connect(_on_volume_changed)
	stack.add_child(volume_slider)
	save_status = Label.new()
	save_status.name = "SaveStatus"
	save_status.add_theme_font_size_override("font_size", 13)
	save_status.add_theme_color_override("font_color", MUTED)
	stack.add_child(save_status)
	close_button = Button.new()
	close_button.name = "CloseButton"
	close_button.text = tr("CLOSE")
	close_button.custom_minimum_size = Vector2(120, 38)
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	close_button.focus_mode = Control.FOCUS_ALL
	close_button.pressed.connect(_close)
	stack.add_child(close_button)
	MenuArt.link_dialog_controls(volume_slider, close_button)
	_update_volume_text(volume_slider.value)
	volume_slider.grab_focus()

func _on_volume_changed(value: float) -> void:
	_update_volume_text(value)
	if Settings.save_volume(value / 100.0, storage_path):
		save_status.text = tr("Saved on this device.")
	else:
		save_status.text = tr("Could not save audio settings.")

func _update_volume_text(value: float) -> void:
	volume_value.text = tr("Off") if value <= 0.0 else "%d%%" % roundi(value)

func _close() -> void:
	closed.emit()

# 主菜单没有暂停层时，Esc 在 GUI 完成导航后关闭设置面板。
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE:
		_close()
		get_viewport().set_input_as_handled()
