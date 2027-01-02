extends SceneTree
## 验证音效总线、真实游戏事件接线、合成音源区分和固定音效池。

const Library = preload("res://scripts/audio/sfx_library.gd")
const RoomSfx = preload("res://scripts/audio/room_sfx.gd")
const AudioRelease = preload("res://scripts/audio/audio_release.gd")
const Route = preload("res://scripts/world/laboratory_route.gd")
const Driver = preload("res://scripts/equipment/vector_driver.gd")
const Main = preload("res://scenes/core/prototype.tscn")
const MAX_VOICES := 6

var _failed := false

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> bool:
	if not condition:
		_failed = true
		push_error(message)
	return condition

func _frames(count: int) -> void:
	for _index in range(count):
		await physics_frame

func _mouse(button: MouseButton, pressed: bool, point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = point
	event.global_position = point
	root.push_input(event, true)

func _move_pointer(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	root.push_input(event, true)

# 正常运行由房间创建音效器；本专项显式挂载同一实例以检查真实混音器。
func _ensure_room_audio(room: Node) -> Node:
	var audio := room.get_node_or_null("RoomSfx")
	if audio != null:
		return audio
	audio = RoomSfx.new()
	audio.name = "RoomSfx"
	room.add_child(audio)
	return audio

func _run() -> void:
	if not await _check_unique_streams():
		quit(1)
		return
	if not _check_ambience_streams():
		quit(1)
		return
	var laboratory := _make_laboratory()
	root.add_child(laboratory)
	var audio := _ensure_room_audio(laboratory)
	await _frames(2)
	if not await _check_audio_bus(audio):
		quit(1)
		return
	if not await _check_vector_events(laboratory, audio):
		quit(1)
		return
	if not await _check_contact_event(laboratory, audio):
		quit(1)
		return
	if not _check_voice_limit(audio):
		quit(1)
		return
	await _frames(45)
	if not await _check_pause(audio):
		quit(1)
		return
	audio._last_played_ms.clear()
	audio._play(Library.Cue.ROOM_CLEAR)
	var last_voice: AudioStreamPlayer = audio._players[(audio._next_voice - 1 + MAX_VOICES) % MAX_VOICES]
	var last_voice_id := last_voice.get_instance_id()
	var playback_refs := AudioRelease.capture(audio)
	if not _check(last_voice.playing and playback_refs.size() >= 2, "销毁前必须捕获正在播放的音源与播放实例"):
		quit(1)
		return
	laboratory.queue_free()
	await process_frame
	await process_frame
	if not _check(not is_instance_id_valid(last_voice_id), "房间销毁时必须释放全部播放器"):
		quit(1)
		return
	if not _check(await AudioRelease.wait_for_release(self, playback_refs), "混音器完成播放后必须释放房间音源和播放实例"):
		quit(1)
		return
	if not await _check_switch_event():
		quit(1)
		return
	if not await _check_boss_events():
		quit(1)
		return
	await _check_window_close()

# 最后通过窗口关闭信号退出，保留正常关闭路径对 SceneTree 的控制权。
func _check_window_close() -> void:
	var game := Main.instantiate()
	root.add_child(game)
	await process_frame
	var start: Vector2 = game.menu.start_button.get_global_rect().get_center()
	_mouse(MOUSE_BUTTON_LEFT, true, start)
	_mouse(MOUSE_BUTTON_LEFT, false, start)
	await _frames(3)
	if not _check(not auto_accept_quit and is_instance_valid(game.active_room), "关闭请求由游戏处理，且实验室应已打开"):
		quit(1)
		return
	var room: Node = game.active_room
	var audio := _ensure_room_audio(room)
	await _frames(2)
	_mouse(MOUSE_BUTTON_LEFT, true, room.get_node("MassA").position)
	await _frames(2)
	var refs := AudioRelease.capture(audio)
	if not _check(refs.size() >= 4 and audio._ambience.playing, "关闭前应有环境声与冲击音效"):
		quit(1)
		return
	game.pause_layer.pause_button.pressed.emit()
	if not _check(paused, "从暂停中的房间关闭窗口"):
		quit(1)
		return
	root.close_requested.emit()
	root.close_requested.emit()
	await process_frame
	if not _check(not paused and game.active_room == null and not is_instance_valid(room), "关闭窗口应销毁房间并解除暂停"):
		quit(1)
		return
	if not _check(await AudioRelease.wait_for_release(self, refs), "关闭窗口应释放音源和播放实例"):
		quit(1)
		return
	print("P5_AUDIO_RUNTIME_SMOKE_OK")

func _check_unique_streams() -> bool:
	var streams: Array[PackedByteArray] = []
	for cue in range(Library.Cue.size()):
		var stream: AudioStreamWAV = Library.make_stream(cue)
		if not _check(not stream.data.is_empty(), "每类事件都必须生成 PCM 音源"):
			return false
		for previous in streams:
			if not _check(stream.data != previous, "不同事件必须使用不同的合成音源"):
				return false
		streams.append(stream.data)
	return true

func _check_ambience_streams() -> bool:
	var samples: Array[PackedByteArray] = []
	for style in [Library.Ambience.LABORATORY, Library.Ambience.STATION]:
		var stream := Library.make_ambience(style)
		var data := stream.data
		if not _check(stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and stream.loop_begin == 0 and stream.loop_end * 2 == data.size() and stream.mix_rate == Library.SAMPLE_RATE, "环境声音源必须完整循环"):
			return false
		var peak := 0
		for frame in range(stream.loop_end):
			peak = maxi(peak, absi(data.decode_s16(frame * 2)))
		var seam := absi(data.decode_s16(0) - data.decode_s16(data.size() - 2))
		if not _check(peak > 500 and peak < 2400 and seam < 400, "机械环境声应保持低电平，循环接缝不能突变"):
			return false
		samples.append(data)
	return _check(samples[0] != samples[1], "实验室通风和装配站设备应使用不同的环境声音源")

func _make_laboratory() -> Node2D:
	var laboratory := (load("res://scenes/laboratory/motion_laboratory.tscn") as PackedScene).instantiate()
	laboratory.get_node("Player").global_position = Vector2(250, 330)
	var first := laboratory.get_node("MassA") as RigidBody2D
	var second := laboratory.get_node("MassB") as RigidBody2D
	first.global_position = Vector2(430, 330)
	second.global_position = Vector2(850, 330)
	for body in [first, second]:
		body.gravity_scale = 0.0
		body.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
		body.linear_damp = 0.0
	for enemy_name in ["EnemyA", "EnemyB", "EnemyProjectile"]:
		var enemy := laboratory.get_node(enemy_name) as RigidBody2D
		enemy.freeze = true
		enemy.global_position = Vector2(1800, 300)
	return laboratory

func _check_audio_bus(audio: Node) -> bool:
	var bus_index := AudioServer.get_bus_index("SFX")
	if not _check(bus_index >= 0, "工程必须配置独立 SFX 总线"):
		return false
	if not _check(audio._players.size() == MAX_VOICES, "房间必须只创建固定数量的音效声部"):
		return false
	if not _check(audio._ambience.playing and audio._ambience.bus == "SFX" and audio._ambience.volume_db == 0.0, "环境声必须循环播放并受音效总线控制"):
		return false
	for player in audio._players:
		if not _check(player.bus == "SFX", "音效播放器必须使用独立 SFX 总线"):
			return false
	return true

func _check_vector_events(laboratory: Node2D, audio: Node) -> bool:
	var body := laboratory.get_node("MassA") as RigidBody2D
	_mouse(MOUSE_BUTTON_LEFT, true, body.global_position)
	await _frames(2)
	_mouse(MOUSE_BUTTON_LEFT, false, body.global_position)
	await _frames(2)
	if not _check(audio._last_played_ms.has(Library.Cue.IMPULSE) and audio._streams.has(Library.Cue.IMPULSE), "正常冲击输入必须触发冲击音效"):
		return false
	_mouse(MOUSE_BUTTON_RIGHT, true, body.global_position)
	await _frames(2)
	var aim := body.global_position + Vector2.UP * 140.0
	_move_pointer(aim)
	await _frames(2)
	_mouse(MOUSE_BUTTON_RIGHT, false, aim)
	await _frames(2)
	return _check(audio._last_played_ms.has(Library.Cue.REDIRECT) and audio._streams.has(Library.Cue.REDIRECT), "成功付费折轨必须触发折轨音效")

func _check_contact_event(laboratory: Node2D, audio: Node) -> bool:
	var first := laboratory.get_node("MassA") as RigidBody2D
	var second := laboratory.get_node("MassB") as RigidBody2D
	await process_frame
	PhysicsServer2D.body_set_state(first.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(0.0, Vector2(450, 360)))
	PhysicsServer2D.body_set_state(second.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(0.0, Vector2(510, 360)))
	PhysicsServer2D.body_set_state(first.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, Vector2(160, 0))
	PhysicsServer2D.body_set_state(second.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, Vector2(-160, 0))
	first.sleeping = false
	second.sleeping = false
	await _frames(15)
	return _check(audio._last_played_ms.has(Library.Cue.IMPACT) and audio._streams.has(Library.Cue.IMPACT), "高速真实刚体接触必须触发碰撞音效")

func _check_voice_limit(audio: Node) -> bool:
	audio._last_played_ms.clear()
	for cue in range(Library.Cue.size() * 3):
		audio._last_played_ms.clear()
		audio._play(cue % Library.Cue.size())
	if not _check(audio.get_child_count() == MAX_VOICES + 1 and audio._ambience.playing, "连续事件不得扩张音效播放器池或抢占环境声"):
		return false
	if not _check(audio._players.size() == MAX_VOICES and audio._streams.size() == Library.Cue.size(), "音源缓存和播放器池都必须有界"):
		return false
	return _check(audio._next_voice >= 0 and audio._next_voice < MAX_VOICES, "循环声部位置必须保持在池边界内")

func _check_pause(audio: Node) -> bool:
	audio._last_played_ms.clear()
	audio._play(Library.Cue.ROOM_CLEAR)
	var voice: AudioStreamPlayer = audio._players[(audio._next_voice - 1 + MAX_VOICES) % MAX_VOICES]
	paused = true
	await process_frame
	var paused_with_tree: bool = voice.stream_paused and audio._ambience.stream_paused
	paused = false
	await process_frame
	return _check(paused_with_tree and not voice.stream_paused and not audio._ambience.stream_paused, "暂停和恢复时必须同步冻结和恢复事件音效与环境声")

func _check_boss_events() -> bool:
	var room := Route.create(2, Driver.new(), true)
	root.add_child(room)
	var audio := _ensure_room_audio(room)
	await _frames(3)
	if not _check(audio._last_played_ms.has(Library.Cue.ENEMY_WARNING), "首领真实预警必须触发提示音"):
		room.queue_free()
		return false
	for _frame in range(80):
		if audio._last_played_ms.has(Library.Cue.ENEMY_LAUNCH):
			break
		await physics_frame
	if not _check(audio._last_played_ms.has(Library.Cue.ENEMY_LAUNCH), "首领真实发射必须触发攻击音效"):
		room.queue_free()
		return false
	var playback_refs := AudioRelease.capture(audio)
	room.queue_free()
	await process_frame
	return _check(await AudioRelease.wait_for_release(self, playback_refs), "首领房音效完成播放后必须释放音源和播放实例")

func _check_switch_event() -> bool:
	var room := Route.create(0, Driver.new(), true)
	root.add_child(room)
	var audio := _ensure_room_audio(room)
	await _frames(2)
	if not _check(audio._ambience.volume_db == RoomSfx.STANDBY_VOLUME_DB, "供电未恢复前设备环境声应保持待机音量"):
		room.queue_free()
		return false
	var cargo := room.get_node("MassA") as RigidBody2D
	_mouse(MOUSE_BUTTON_LEFT, true, cargo.global_position)
	await _frames(2)
	_mouse(MOUSE_BUTTON_LEFT, false, cargo.global_position)
	await _frames(75)
	var switch: Node = room.get_node("MomentumSwitch")
	if not _check(switch.is_activated and audio._last_played_ms.has(Library.Cue.SWITCH) and audio._ambience.volume_db == 0.0, "真实动量开关激活必须触发机关音效并恢复设备声强"):
		room.queue_free()
		return false
	var playback_refs := AudioRelease.capture(audio)
	room.queue_free()
	await process_frame
	return _check(await AudioRelease.wait_for_release(self, playback_refs), "机关房音效完成播放后必须释放音源和播放实例")
