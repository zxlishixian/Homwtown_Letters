## 全局背景音乐管理器
## 负责自动播放、循环、暂停与音量控制
extends Node

const BGM_PATH := "res://sound_track/面會菜.mp3"

var _player: AudioStreamPlayer


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.name = "BgmPlayer"
	_player.bus = "Master"
	add_child(_player)
	_load_stream()
	call_deferred("_apply_saved_settings")


func _load_stream() -> void:
	var stream := load(BGM_PATH)
	if stream == null:
		push_warning("AudioManager: Failed to load BGM at %s" % BGM_PATH)
		return
	if stream is AudioStreamMP3:
		stream.loop = true
	_player.stream = stream


func _apply_saved_settings() -> void:
	apply_settings(SettingsManager.get_audio_settings())


func apply_settings(audio_settings: Dictionary) -> void:
	set_volume(audio_settings.get("bgmVolume", 0.7))
	set_enabled(audio_settings.get("bgmEnabled", true))


func set_enabled(enabled: bool) -> void:
	if _player == null:
		return
	if enabled:
		if not _player.playing:
			_player.play()
	else:
		_player.stop()


func set_volume(linear: float) -> void:
	if _player == null:
		return
	var volume := clampf(linear, 0.0, 1.0)
	if volume <= 0.001:
		_player.volume_db = -80.0
	else:
		_player.volume_db = linear_to_db(volume)


func is_enabled() -> bool:
	return SettingsManager.get_audio_settings().get("bgmEnabled", true)


func get_volume() -> float:
	return float(SettingsManager.get_audio_settings().get("bgmVolume", 0.7))
