## 模型设置持久化管理器
## 存储与读取文本/图像模型的 API 配置
extends Node

const SETTINGS_PATH := "user://model_settings.json"

var text_model: Dictionary = {}
var image_model: Dictionary = {}
var audio_settings: Dictionary = {}
var backend_settings: Dictionary = {}
var updated_at: String = ""


func _ready() -> void:
	_load()
	backend_settings = _normalize_backend_settings(backend_settings)
	_persist()


func get_all() -> Dictionary:
	return {
		"textModel": text_model,
		"imageModel": image_model,
		"audio": audio_settings,
		"backend": backend_settings,
		"updatedAt": updated_at,
	}


func save_all(settings: Dictionary) -> void:
	text_model = settings.get("textModel", text_model)
	image_model = ImageService.normalize_image_settings(settings.get("imageModel", image_model))
	audio_settings = settings.get("audio", audio_settings)
	backend_settings = _normalize_backend_settings(settings.get("backend", backend_settings))
	updated_at = Time.get_datetime_string_from_system()
	_persist()


func reset_to_default() -> void:
	text_model = _default_text()
	image_model = _default_image()
	audio_settings = _default_audio()
	backend_settings = _default_backend()
	updated_at = Time.get_datetime_string_from_system()
	_persist()


func get_text_settings() -> Dictionary:
	if text_model.is_empty():
		return _default_text()
	return text_model


func get_image_settings() -> Dictionary:
	if image_model.is_empty():
		return _default_image()
	return ImageService.normalize_image_settings(image_model)


func get_audio_settings() -> Dictionary:
	if audio_settings.is_empty():
		return _default_audio()
	return audio_settings


func get_backend_settings() -> Dictionary:
	if backend_settings.is_empty():
		backend_settings = _default_backend()
		_persist()
	return _normalize_backend_settings(backend_settings)


# ─── 默认值 ───

func _default_text() -> Dictionary:
	return {
		"provider": "openai",
		"baseUrl": "https://api.openai.com/v1",
		"apiKey": "",
		"model": "gpt-4.1-mini",
		"temperature": 0.8,
		"maxTokens": 900,
		"extraHeaders": "",
	}


func _default_image() -> Dictionary:
	return {
		"provider": "openai",
		"baseUrl": "https://api.openai.com/v1",
		"apiKey": "",
		"model": "dall-e-3",
		"imageSize": "1536x1024",
		"imageAspectPreset": "postcard_landscape",
		"imageWidth": 1536,
		"imageHeight": 1024,
		"quality": "standard",
		"style": "",
	}


func _default_audio() -> Dictionary:
	return {
		"bgmEnabled": true,
		"bgmVolume": 0.72,
	}


func _default_backend() -> Dictionary:
	return {
		"enabled": true,
		"baseUrl": "http://127.0.0.1:8787",
		"userId": _generate_user_id(),
	}


func _normalize_backend_settings(settings: Dictionary) -> Dictionary:
	var normalized := settings.duplicate(true)
	if str(normalized.get("baseUrl", "")).strip_edges() == "":
		normalized["baseUrl"] = "http://127.0.0.1:8787"
	if not normalized.has("enabled"):
		normalized["enabled"] = true
	if str(normalized.get("userId", "")).strip_edges() == "":
		normalized["userId"] = _generate_user_id()
	return normalized


func _generate_user_id() -> String:
	return "player-%s-%d" % [OS.get_unique_id().sha256_text().left(12), Time.get_unix_time_from_system()]


# ─── 持久化 ───

func _persist() -> void:
	var data := get_all()
	var json_str := JSON.stringify(data, "\t")
	var file := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if file:
		file.store_string(json_str)


func _load() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		reset_to_default()
		return
	var file := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
	if not file:
		reset_to_default()
		return
	var json := JSON.new()
	var err := json.parse(file.get_as_text())
	if err != OK:
		reset_to_default()
		return
	var data: Dictionary = json.data if json.data is Dictionary else {}
	text_model = data.get("textModel", _default_text())
	image_model = ImageService.normalize_image_settings(data.get("imageModel", _default_image()))
	audio_settings = data.get("audio", _default_audio())
	backend_settings = _normalize_backend_settings(data.get("backend", _default_backend()))
	updated_at = data.get("updatedAt", "")
