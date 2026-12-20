extends RefCounted
## 按游戏事件合成短 PCM 音效，不依赖外部音频资源。

enum Cue { IMPULSE, REDIRECT, IMPACT, HIT, SWITCH, REBOUND, BRAKE, ENEMY_WARNING, ENEMY_LAUNCH, PLAYER_HURT, ROOM_CLEAR }

const SAMPLE_RATE := 22050

static func make_stream(cue: int) -> AudioStreamWAV:
	var profile := _profile(cue)
	var duration: float = profile.duration
	var frame_count := roundi(duration * SAMPLE_RATE)
	var pcm := PackedByteArray()
	pcm.resize(frame_count * 2)
	var start_frequency: float = profile.start
	var end_frequency: float = profile.end
	var second_start: float = profile.get("second_start", 0.0)
	var second_end: float = profile.get("second_end", second_start)
	var second_gain: float = profile.get("second_gain", 0.0)
	var overtone: float = profile.overtone
	var grit: float = profile.grit
	var decay: float = profile.decay
	var gain: float = profile.gain
	for frame in range(frame_count):
		var time := float(frame) / SAMPLE_RATE
		var progress := float(frame) / float(frame_count)
		var phase := TAU * (start_frequency * time + (end_frequency - start_frequency) * time * progress * 0.5)
		var second_phase := TAU * (second_start * time + (second_end - second_start) * time * progress * 0.5)
		var envelope := minf(1.0, time / 0.004) * pow(maxf(0.0, 1.0 - progress), decay)
		var tone := sin(phase) + sin(phase * 2.0 + 0.23) * overtone + sin(phase * 3.01 + 0.41) * overtone * 0.35
		tone += sin(second_phase + 0.31) * second_gain
		var transient := (sin(float(frame * 73 + cue * 211)) + sin(float(frame * 139 + cue * 53)) * 0.5) * grit * exp(-time * 58.0)
		var sample := clampf((tone * envelope + transient) * gain, -1.0, 1.0)
		pcm.encode_s16(frame * 2, roundi(sample * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = pcm
	return stream

# 每种事件使用独立音高变化、泛音和噪声比例，保持短促且可区分。
static func _profile(cue: int) -> Dictionary:
	match cue:
		Cue.IMPULSE:
			return {"duration": 0.15, "start": 105.0, "end": 285.0, "overtone": 0.20, "grit": 0.10, "decay": 2.2, "gain": 0.72}
		Cue.REDIRECT:
			return {"duration": 0.22, "start": 240.0, "end": 880.0, "overtone": 0.22, "grit": 0.04, "decay": 1.5, "gain": 0.62}
		Cue.IMPACT:
			return {"duration": 0.20, "start": 145.0, "end": 54.0, "overtone": 0.44, "grit": 0.52, "decay": 3.4, "gain": 0.68}
		Cue.HIT:
			return {"duration": 0.24, "start": 210.0, "end": 92.0, "overtone": 0.36, "grit": 0.24, "decay": 2.8, "gain": 0.70}
		Cue.SWITCH:
			return {"duration": 0.34, "start": 350.0, "end": 610.0, "second_start": 520.0, "second_end": 810.0, "second_gain": 0.40, "overtone": 0.12, "grit": 0.02, "decay": 1.7, "gain": 0.62}
		Cue.REBOUND:
			return {"duration": 0.25, "start": 280.0, "end": 720.0, "second_start": 620.0, "second_end": 420.0, "second_gain": 0.26, "overtone": 0.18, "grit": 0.08, "decay": 2.1, "gain": 0.64}
		Cue.BRAKE:
			return {"duration": 0.36, "start": 390.0, "end": 118.0, "overtone": 0.28, "grit": 0.16, "decay": 2.5, "gain": 0.62}
		Cue.ENEMY_WARNING:
			return {"duration": 0.32, "start": 155.0, "end": 250.0, "second_start": 162.0, "second_end": 258.0, "second_gain": 0.22, "overtone": 0.16, "grit": 0.0, "decay": 0.9, "gain": 0.68}
		Cue.ENEMY_LAUNCH:
			return {"duration": 0.18, "start": 510.0, "end": 130.0, "overtone": 0.28, "grit": 0.12, "decay": 2.3, "gain": 0.64}
		Cue.PLAYER_HURT:
			return {"duration": 0.28, "start": 120.0, "end": 62.0, "overtone": 0.52, "grit": 0.34, "decay": 2.0, "gain": 0.68}
		Cue.ROOM_CLEAR:
			return {"duration": 0.62, "start": 392.0, "end": 587.0, "second_start": 494.0, "second_end": 740.0, "second_gain": 0.42, "overtone": 0.16, "grit": 0.0, "decay": 0.75, "gain": 0.58}
		_:
			return {"duration": 0.12, "start": 220.0, "end": 220.0, "overtone": 0.0, "grit": 0.0, "decay": 1.0, "gain": 0.4}
