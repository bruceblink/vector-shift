extends RefCounted
## 仅用弱引用观察房间音源和播放实例，避免等待本身延长对象寿命。

static func capture(audio: Node) -> Array[WeakRef]:
	var references: Array[WeakRef] = []
	for player in audio.get_children():
		if player.stream != null:
			references.append(weakref(player.stream))
		# Godot 只允许从正在播放的声部读取播放实例。
		if player.playing:
			var playback: AudioStreamPlayback = player.get_stream_playback()
			if playback != null:
				references.append(weakref(playback))
	return references

# 固定帧率可能快于混音线程。按实际时间等待，超时由调用方报告失败。
static func wait_for_release(tree: SceneTree, references: Array[WeakRef]) -> bool:
	var deadline := Time.get_ticks_msec() + 1500
	for reference in references:
		while is_instance_valid(reference.get_ref()):
			if Time.get_ticks_msec() >= deadline:
				return false
			# 无头固定帧率回归需要让出时间给混音线程，窗口运行只等待下一帧。
			if DisplayServer.get_name() == "headless":
				OS.delay_msec(5)
			await tree.process_frame
	return true
