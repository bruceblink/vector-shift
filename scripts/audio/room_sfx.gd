extends Node2D
## 房间局部音效器，播放循环环境声并监听事件信号，不修改物理状态。

const Library = preload("res://scripts/audio/sfx_library.gd")
const BUS_NAME := "SFX"
const MAX_VOICES := 6
const IMPACT_MIN_SPEED := 210.0
const STANDBY_VOLUME_DB := -12.0

var _players: Array[AudioStreamPlayer] = []
var _streams: Dictionary[int, AudioStreamWAV] = {}
var _last_played_ms: Dictionary[int, int] = {}
var _next_voice := 0
var _last_health := 100.0
var _ambience: AudioStreamPlayer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_create_voice_pool()
	if not _players.is_empty():
		_create_ambience(get_parent())
	_connect_room_events(get_parent())

# 房间销毁时立即停止仍在播放的音流，避免声音跨越重试或换房。
func _exit_tree() -> void:
	if is_instance_valid(_ambience):
		_ambience.stop()
		_ambience.stream = null
	for player in _players:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
	_players.clear()
	_streams.clear()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		if is_instance_valid(_ambience):
			_ambience.stream_paused = true
		for player in _players:
			player.stream_paused = true
	elif what == NOTIFICATION_UNPAUSED:
		if is_instance_valid(_ambience):
			_ambience.stream_paused = false
		for player in _players:
			player.stream_paused = false

func _create_voice_pool() -> void:
	if AudioServer.get_bus_index(BUS_NAME) < 0:
		push_warning("SFX bus is not configured. Room audio is disabled.")
		return
	for index in range(MAX_VOICES):
		var player := AudioStreamPlayer.new()
		player.name = "Voice%02d" % index
		player.process_mode = Node.PROCESS_MODE_PAUSABLE
		player.bus = BUS_NAME
		add_child(player)
		_players.append(player)

# 单独保留一个低音量循环声部，避免事件音效池抢占环境声。
func _create_ambience(room: Node) -> void:
	_ambience = AudioStreamPlayer.new()
	_ambience.name = "Ambience"
	_ambience.process_mode = Node.PROCESS_MODE_PAUSABLE
	_ambience.bus = BUS_NAME
	_ambience.stream = Library.make_ambience(room.ambience)
	if room.ambience == Library.Ambience.STATION and room.get_node("CombatRoom").room_number == 1:
		_ambience.volume_db = STANDBY_VOLUME_DB
	add_child(_ambience)
	_ambience.play()

# 各音源均属于当前实验室实例，房间切换时不会留下全局信号连接。
func _connect_room_events(room: Node) -> void:
	var vector := room.get_node_or_null("VectorSystem")
	if vector != null:
		vector.impulse_applied.connect(_on_impulse_applied)
		vector.redirect_committed.connect(_on_redirect_committed)
	var combat := room.get_node_or_null("CombatSystem")
	if combat != null:
		combat.kinetic_contact.connect(_on_kinetic_contact)
		combat.enemy_impact.connect(_on_enemy_impact)
	var player := room.get_node_or_null("Player")
	if player != null:
		_last_health = player.health
		player.health_changed.connect(_on_health_changed)
	var objective := room.get_node_or_null("CombatRoom")
	if objective != null:
		objective.room_cleared.connect(_on_room_cleared)
		for receiver in objective.momentum_switches():
			receiver.activated.connect(_on_switch_activated)
	_connect_optional_event(room, "ReboundRail", &"rebound_confirmed", _on_rebound_confirmed)
	_connect_optional_event(room, "BrakingField", &"braked", _on_braked)
	for child in room.get_children():
		_connect_enemy_events(child)

func _connect_optional_event(room: Node, node_name: String, event_name: StringName, handler: Callable) -> void:
	var source := room.get_node_or_null(node_name)
	if source != null and source.has_signal(event_name):
		source.connect(event_name, handler)

func _connect_enemy_events(enemy: Node) -> void:
	if not enemy is RigidBody2D:
		return
	if enemy.has_signal(&"attack_warning"):
		enemy.connect(&"attack_warning", _on_enemy_warning)
	if enemy.has_signal(&"attack_launched"):
		enemy.connect(&"attack_launched", _on_enemy_launched)

func _on_impulse_applied(_target: RigidBody2D, _impulse: Vector2) -> void:
	_play(Library.Cue.IMPULSE)

func _on_redirect_committed(_target: RigidBody2D, _previous: Vector2, _current: Vector2, _cost: float) -> void:
	_play(Library.Cue.REDIRECT)

func _on_kinetic_contact(source: RigidBody2D, other: RigidBody2D, speed: float) -> void:
	if speed < IMPACT_MIN_SPEED or not source.is_in_group("kinetic_objects") or not other.is_in_group("kinetic_objects"):
		return
	_play(Library.Cue.IMPACT)

func _on_enemy_impact(_source: RigidBody2D, _enemy: RigidBody2D, _damage: float) -> void:
	_play(Library.Cue.HIT)

func _on_health_changed(current: float, _maximum: float) -> void:
	if current < _last_health:
		_play(Library.Cue.PLAYER_HURT)
	_last_health = current

func _on_switch_activated(_body: RigidBody2D, _momentum: float) -> void:
	# 收料区实际通电后恢复设备声强，其他开关沿用当前环境声。
	if is_instance_valid(_ambience) and _ambience.volume_db == STANDBY_VOLUME_DB:
		_ambience.volume_db = 0.0
	_play(Library.Cue.SWITCH)

func _on_rebound_confirmed(_body: RigidBody2D, _incoming: Vector2, _outgoing: Vector2) -> void:
	_play(Library.Cue.REBOUND)

func _on_braked(_body: RigidBody2D, _before: Vector2, _after: Vector2) -> void:
	_play(Library.Cue.BRAKE)

func _on_enemy_warning(_direction: Vector2, _duration: float) -> void:
	_play(Library.Cue.ENEMY_WARNING)

func _on_enemy_launched() -> void:
	_play(Library.Cue.ENEMY_LAUNCH)

func _on_room_cleared() -> void:
	_play(Library.Cue.ROOM_CLEAR)

# 音效池有界；同类事件设短冷却，减少碰撞和连续受伤造成的重复噪声。
func _play(cue: int) -> void:
	if _players.is_empty():
		return
	var now := Time.get_ticks_msec()
	var previous := int(_last_played_ms.get(cue, -10000))
	if now - previous < _cooldown_msec(cue):
		return
	_last_played_ms[cue] = now
	var voice := _players[_next_voice]
	_next_voice = (_next_voice + 1) % _players.size()
	if voice.playing:
		voice.stop()
	if not _streams.has(cue):
		_streams[cue] = Library.make_stream(cue)
	voice.stream = _streams[cue]
	voice.play()

func _cooldown_msec(cue: int) -> int:
	match cue:
		Library.Cue.IMPACT: return 90
		Library.Cue.HIT, Library.Cue.PLAYER_HURT: return 110
		Library.Cue.ENEMY_WARNING: return 140
		_: return 55
