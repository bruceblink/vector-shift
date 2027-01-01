extends CanvasLayer
## 仅原型连续试验使用的暂停层。暂停 SceneTree，避免在暂停期间推进物理或资源时钟。
const ACCENT := Color("65DACE")
const INK := Color("DEE5DF")
const MUTED := Color("A8B6BF")
const AudioSettings = preload("res://scripts/ui/audio_settings.gd")
const AudioSettingsPanel = preload("res://scripts/ui/audio_settings_panel.gd")
const MenuArt = preload("res://scripts/ui/menu_art.gd")

signal pause_changed(paused: bool)

var location_name := "MOTION LABORATORY"

var pause_button: Button
var resume_button: Button
var overlay: Control
var audio_settings_button: Button
var _audio_settings_panel: Control
var audio_settings_path := AudioSettings.PATH
var _owns_pause := false
var _resume_pending := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	_build_interface()

func _build_interface() -> void:
	pause_button = Button.new()
	pause_button.name = "PauseTrial"
	pause_button.text = "PAUSE  [P]"
	pause_button.theme = MenuArt.dialog_theme()
	pause_button.focus_mode = Control.FOCUS_NONE
	pause_button.position = Vector2(360, 642)
	pause_button.size = Vector2(168, 44)
	pause_button.pressed.connect(_pause)
	add_child(pause_button)
	overlay = Control.new()
	overlay.name = "PauseOverlay"
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.07, 0.10, 0.78)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 610
	panel.theme = pause_button.theme
	panel.add_theme_stylebox_override("panel", MenuArt.dialog_panel(24))
	center.add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 14)
	panel.add_child(stack)
	_add_label(stack, tr("%s / PAUSED") % tr(location_name), 25, ACCENT)
	_add_label(stack, "Physics, attack warnings and resource timers are frozen.", 16, INK)
	stack.add_child(HSeparator.new())
	_add_label(stack, "A / D  Move   |   SPACE  Jump / restart   |   SHIFT  Evade", 15, MUTED)
	_add_label(stack, "LMB  Impulse   |   Hold RMB, aim, release  Redirect", 15, MUTED)
	_add_label(stack, "ESC  Cancel an active lock, otherwise pause. P pauses directly.", 15, MUTED)
	_add_label(stack, "Redirect keeps speed. Use the cost preview before release.", 15, MUTED)
	_add_label(stack, "Return light guard shots or use moving masses.\nRetry and abandon still require confirmation after resuming.", 15, MUTED)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	stack.add_child(actions)
	audio_settings_button = Button.new()
	audio_settings_button.text = tr("AUDIO SETTINGS")
	audio_settings_button.custom_minimum_size.y = 46
	audio_settings_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	audio_settings_button.pressed.connect(_open_audio_settings)
	actions.add_child(audio_settings_button)
	resume_button = Button.new()
	resume_button.text = "RESUME TRIAL  [P / ESC]"
	resume_button.theme_type_variation = &"PrimaryButton"
	resume_button.custom_minimum_size = Vector2(248, 46)
	resume_button.pressed.connect(_request_resume)
	actions.add_child(resume_button)
	MenuArt.link_dialog_controls(audio_settings_button, resume_button)
	overlay.hide()

func _add_label(parent: Control, value: String, size: int, color: Color) -> void:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)

func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if is_instance_valid(_audio_settings_panel):
		if key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE:
			_close_audio_settings()
			get_viewport().set_input_as_handled()
			return
		var direct := key.keycode == KEY_P or key.physical_keycode == KEY_P
		if direct or event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
		return
	var direct := key.keycode == KEY_P or key.physical_keycode == KEY_P
	var cancel := event.is_action_pressed("ui_cancel")
	if not direct and not cancel:
		return
	if _owns_pause:
		get_viewport().set_input_as_handled()
		_request_resume()
		return
	if get_tree().paused:
		return
	var vector := get_parent().get_node("VectorSystem")
	# ESC 先交给既有矢量取消逻辑；P 无论是否锁定均可暂停。
	if cancel and not direct and (vector.lock_active or not vector.pending_inputs.is_empty()):
		return
	get_viewport().set_input_as_handled()
	_pause()

# 暂停期间打开独立设置层，Esc 只关闭设置并保留暂停状态。
func _open_audio_settings() -> void:
	if not _owns_pause or is_instance_valid(_audio_settings_panel):
		return
	_audio_settings_panel = AudioSettingsPanel.new()
	_audio_settings_panel.storage_path = audio_settings_path
	_audio_settings_panel.closed.connect(_close_audio_settings)
	overlay.hide()
	add_child(_audio_settings_panel)

func _close_audio_settings() -> void:
	if is_instance_valid(_audio_settings_panel):
		_audio_settings_panel.queue_free()
		_audio_settings_panel = null
		overlay.show()
		audio_settings_button.grab_focus()

# 房间切换已确认时，不允许在延迟切换前新建暂停状态。
func disable_for_transition() -> void:
	pause_button.disabled = true
	set_process_input(false)

func restore_after_failed_transition() -> void:
	pause_button.disabled = false
	set_process_input(true)

func _release_actions() -> void:
	# 丢弃跨暂停边界的移动/跳跃/闪避输入，避免恢复时触发旧按键。
	for action in ["move_left", "move_right", "jump", "evade"]:
		Input.action_release(action)

func _pause() -> void:
	if _owns_pause or get_tree().paused or pause_button.disabled:
		return
	get_parent().get_node("VectorSystem").clear_transient_input("PAUSED")
	_release_actions()
	_owns_pause = true
	pause_button.hide()
	overlay.show()
	resume_button.grab_focus()
	get_tree().paused = true
	pause_changed.emit(true)

func _request_resume() -> void:
	if not _owns_pause or _resume_pending:
		return
	_resume_pending = true
	# 等待 GUI 事件处理完成，再于处理帧恢复，避免在 Godot 物理步中途启用物理。
	get_tree().process_frame.connect(_resume, CONNECT_ONE_SHOT)

func _resume() -> void:
	_resume_pending = false
	if not _owns_pause or not is_inside_tree():
		return
	_release_actions()
	get_parent().get_node("VectorSystem").clear_transient_input("READY")
	overlay.hide()
	pause_button.show()
	_owns_pause = false
	get_tree().paused = false
	pause_changed.emit(false)

func _exit_tree() -> void:
	# 仅释放自身取得的暂停状态，不解除其他系统的暂停。
	if _owns_pause:
		get_tree().paused = false
		_owns_pause = false
