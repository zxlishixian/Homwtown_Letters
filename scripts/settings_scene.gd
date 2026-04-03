## 设置页 — 文本/图像模型双栏配置
extends Control

@onready var txt_provider: LineEdit = %TxtProvider
@onready var txt_base_url: LineEdit = %TxtBaseUrl
@onready var txt_api_key: LineEdit = %TxtApiKey
@onready var txt_model: LineEdit = %TxtModel
@onready var txt_temp: LineEdit = %TxtTemperature
@onready var txt_tokens: LineEdit = %TxtMaxTokens
@onready var txt_extra_headers: LineEdit = %TxtExtraHeaders

@onready var img_provider: LineEdit = %ImgProvider
@onready var img_base_url: LineEdit = %ImgBaseUrl
@onready var img_api_key: LineEdit = %ImgApiKey
@onready var img_model: LineEdit = %ImgModel
@onready var img_aspect_preset: OptionButton = %ImgAspectPreset
@onready var img_width: LineEdit = %ImgWidth
@onready var img_height: LineEdit = %ImgHeight
@onready var img_size: LineEdit = %ImgSize
@onready var img_quality: LineEdit = %ImgQuality
@onready var img_size_hint: Label = %ImgSizeHint
@onready var bgm_enabled: CheckButton = %BgmEnabled
@onready var bgm_volume: HSlider = %BgmVolume
@onready var backend_enabled: CheckButton = %BackendEnabled
@onready var backend_base_url: LineEdit = %BackendBaseUrl
@onready var backend_user_id: LineEdit = %BackendUserId
@onready var backend_status: Label = %BackendStatus
@onready var btn_check_backend: Button = %BtnCheckBackend
@onready var btn_open_agent_debug: Button = %BtnOpenAgentDebug

@onready var btn_save: Button = %BtnSave
@onready var btn_reset: Button = %BtnReset
@onready var btn_reset_save: Button = %BtnResetSave
@onready var btn_test_text: Button = %BtnTestText
@onready var btn_test_image: Button = %BtnTestImage
@onready var status_label: Label = %SettingsStatus
@onready var text_status: Label = %TextStatus
@onready var image_status: Label = %ImageStatus
@onready var reset_overlay: Control = %ResetOverlay
@onready var btn_cancel_reset: Button = %BtnCancelReset
@onready var btn_confirm_reset: Button = %BtnConfirmReset

var _settings: Dictionary = {}
var _syncing_audio_ui := false


func _ready() -> void:
	_apply_input_styles([
		txt_provider, txt_base_url, txt_api_key, txt_model, txt_temp, txt_tokens, txt_extra_headers,
		img_provider, img_base_url, img_api_key, img_model, img_width, img_height, img_size, img_quality,
		backend_base_url, backend_user_id,
	])
	_setup_aspect_options()
	btn_save.pressed.connect(_on_save)
	btn_reset.pressed.connect(_on_reset)
	btn_reset_save.pressed.connect(_on_open_reset_confirm)
	btn_test_text.pressed.connect(_on_test_text)
	btn_test_image.pressed.connect(_on_test_image)
	btn_cancel_reset.pressed.connect(_on_close_reset_confirm)
	btn_confirm_reset.pressed.connect(_on_confirm_reset_save)
	btn_check_backend.pressed.connect(_on_check_backend)
	btn_open_agent_debug.pressed.connect(_on_open_agent_debug)
	img_aspect_preset.item_selected.connect(_on_aspect_preset_selected)
	img_width.text_changed.connect(_on_dimension_changed)
	img_height.text_changed.connect(_on_dimension_changed)
	img_size.text_changed.connect(_on_img_size_changed)
	bgm_enabled.toggled.connect(_on_bgm_toggled)
	bgm_volume.value_changed.connect(_on_bgm_volume_changed)
	backend_enabled.toggled.connect(_on_backend_toggled)
	_load_settings()


func _load_settings() -> void:
	var result := await ApiClient.get_settings()
	if result.get("ok", false):
		_settings = result.get("data", {})
		_fill_fields()
	else:
		status_label.text = "无法加载设置"


func _fill_fields() -> void:
	var txt: Dictionary = _settings.get("textModel", {})
	txt_provider.text = str(txt.get("provider", ""))
	txt_base_url.text = str(txt.get("baseUrl", ""))
	txt_api_key.text = str(txt.get("apiKey", ""))
	txt_model.text = str(txt.get("model", ""))
	txt_temp.text = str(txt.get("temperature", 0.8))
	txt_tokens.text = str(txt.get("maxTokens", 900))
	txt_extra_headers.text = str(txt.get("extraHeaders", ""))

	var img: Dictionary = ImageService.normalize_image_settings(_settings.get("imageModel", {}))
	img_provider.text = str(img.get("provider", ""))
	img_base_url.text = str(img.get("baseUrl", ""))
	img_api_key.text = str(img.get("apiKey", ""))
	img_model.text = str(img.get("model", ""))
	img_size.placeholder_text = "推荐横图：1536x1024 / 1792x1024 / 1024x1024"
	var preset := str(img.get("imageAspectPreset", "postcard_landscape"))
	_select_aspect_preset(preset)
	img_width.text = str(int(img.get("imageWidth", 1536)))
	img_height.text = str(int(img.get("imageHeight", 864)))
	img_size.editable = false
	_sync_image_size_preview()
	img_quality.text = str(img.get("quality", "standard"))
	_update_image_size_hint()

	_syncing_audio_ui = true
	var audio: Dictionary = _settings.get("audio", SettingsManager.get_audio_settings())
	bgm_enabled.button_pressed = bool(audio.get("bgmEnabled", true))
	bgm_volume.value = float(audio.get("bgmVolume", 0.72))
	bgm_volume.editable = bgm_enabled.button_pressed
	bgm_enabled.add_theme_color_override("font_color", Color("#35291F"))
	bgm_enabled.add_theme_color_override("font_hover_color", Color("#35291F"))
	bgm_enabled.add_theme_color_override("font_pressed_color", Color("#35291F"))
	bgm_enabled.add_theme_color_override("font_disabled_color", Color("#7A6756"))

	var backend: Dictionary = _settings.get("backend", SettingsManager.get_backend_settings())
	backend_enabled.button_pressed = bool(backend.get("enabled", true))
	backend_enabled.add_theme_color_override("font_color", Color("#35291F"))
	backend_enabled.add_theme_color_override("font_hover_color", Color("#35291F"))
	backend_enabled.add_theme_color_override("font_pressed_color", Color("#35291F"))
	backend_enabled.add_theme_color_override("font_disabled_color", Color("#7A6756"))
	backend_base_url.text = str(backend.get("baseUrl", "http://127.0.0.1:8787"))
	backend_user_id.text = str(backend.get("userId", ""))
	_syncing_audio_ui = false
	call_deferred("_refresh_backend_status")


func _gather_settings() -> Dictionary:
	return {
		"textModel": {
			"provider": txt_provider.text,
			"baseUrl": txt_base_url.text,
			"apiKey": txt_api_key.text,
			"model": txt_model.text,
			"temperature": txt_temp.text.to_float(),
			"maxTokens": txt_tokens.text.to_int(),
			"extraHeaders": txt_extra_headers.text,
		},
		"imageModel": {
			"provider": img_provider.text,
			"baseUrl": img_base_url.text,
			"apiKey": img_api_key.text,
			"model": img_model.text,
			"imageAspectPreset": _current_aspect_preset(),
			"imageWidth": img_width.text.to_int(),
			"imageHeight": img_height.text.to_int(),
			"imageSize": ImageService.resolve_requested_size({
				"imageWidth": img_width.text.to_int(),
				"imageHeight": img_height.text.to_int(),
				"imageSize": img_size.text,
				"imageAspectPreset": _current_aspect_preset(),
			}),
			"quality": img_quality.text,
		},
		"audio": {
			"bgmEnabled": bgm_enabled.button_pressed,
			"bgmVolume": bgm_volume.value,
		},
		"backend": {
			"enabled": backend_enabled.button_pressed,
			"baseUrl": backend_base_url.text.strip_edges(),
			"userId": backend_user_id.text.strip_edges(),
		},
		"updatedAt": Time.get_datetime_string_from_system(),
	}


func _on_save() -> void:
	status_label.text = "保存中……"
	_settings = _gather_settings()
	var result := await ApiClient.save_settings(_settings)
	if result.get("ok", false):
		AudioManager.apply_settings(_settings.get("audio", {}))
		status_label.text = "设置已保存。"
	else:
		status_label.text = "保存失败：" + result.get("error", "")


func _on_reset() -> void:
	SettingsManager.reset_to_default()
	_settings = SettingsManager.get_all()
	_fill_fields()
	AudioManager.apply_settings(_settings.get("audio", {}))
	status_label.text = "已恢复默认设置。"
	text_status.text = "尚未测试"
	image_status.text = "尚未测试"


func _on_open_reset_confirm() -> void:
	reset_overlay.visible = true


func _on_close_reset_confirm() -> void:
	reset_overlay.visible = false


func _on_confirm_reset_save() -> void:
	btn_confirm_reset.disabled = true
	btn_cancel_reset.disabled = true
	status_label.text = "正在清除存档……"
	GameState.reset_progress()
	reset_overlay.visible = false
	btn_confirm_reset.disabled = false
	btn_cancel_reset.disabled = false
	status_label.text = "存档已重置，正在回到游戏开头。"
	var main_node = get_tree().root.get_node_or_null("Main")
	if main_node and main_node.has_method("_on_scene_changed"):
		main_node.hide_nav()
	SceneRouter.goto("title")


func _on_test_text() -> void:
	text_status.text = "测试中……"
	btn_test_text.disabled = true
	# 将当前表单值写入 SettingsManager，确保测试使用最新配置
	_settings = _gather_settings()
	SettingsManager.save_all(_settings)
	var result := await ApiClient.test_text_model()
	btn_test_text.disabled = false
	if result.get("ok", false):
		text_status.add_theme_color_override("font_color", Color("#4E8B57"))
		text_status.text = "✓ %s" % result.get("message", "连接成功")
	else:
		text_status.add_theme_color_override("font_color", Color.RED)
		text_status.text = "✗ %s" % result.get("error", "连接失败")


func _on_test_image() -> void:
	image_status.text = "测试中……"
	btn_test_image.disabled = true
	_settings = _gather_settings()
	SettingsManager.save_all(_settings)
	var result := await ApiClient.test_image_model()
	btn_test_image.disabled = false
	if result.get("ok", false):
		image_status.add_theme_color_override("font_color", Color("#4E8B57"))
		image_status.text = "✓ %s" % result.get("message", "连接成功")
	else:
		image_status.add_theme_color_override("font_color", Color.RED)
		image_status.text = "✗ %s" % result.get("error", "连接失败")


func _on_check_backend() -> void:
	btn_check_backend.disabled = true
	await _refresh_backend_status()
	btn_check_backend.disabled = false


func _on_open_agent_debug() -> void:
	_settings = _gather_settings()
	SettingsManager.save_all(_settings)
	SceneRouter.goto("agent_debug")


func _apply_input_styles(fields: Array[LineEdit]) -> void:
	for field in fields:
		var normal := StyleBoxFlat.new()
		normal.bg_color = Color("#F7F5EF")
		normal.border_color = Color("#AFCBFF")
		normal.border_width_left = 2
		normal.border_width_top = 2
		normal.border_width_right = 2
		normal.border_width_bottom = 2
		normal.corner_radius_top_left = 12
		normal.corner_radius_top_right = 12
		normal.corner_radius_bottom_left = 12
		normal.corner_radius_bottom_right = 12
		normal.content_margin_left = 12
		normal.content_margin_top = 9
		normal.content_margin_right = 12
		normal.content_margin_bottom = 9

		var focus := normal.duplicate() as StyleBoxFlat
		focus.border_color = Color("#A8D5BA")

		field.add_theme_stylebox_override("normal", normal)
		field.add_theme_stylebox_override("focus", focus)
		field.add_theme_stylebox_override("read_only", normal)
		field.add_theme_color_override("font_color", Color("#35515C"))
		field.add_theme_color_override("font_placeholder_color", Color("#7A90A8"))
		field.add_theme_color_override("caret_color", Color("#35291F"))
		field.add_theme_color_override("selection_color", Color(0.686275, 0.796078, 0.921569, 0.38))


func _on_bgm_toggled(enabled: bool) -> void:
	if _syncing_audio_ui:
		return
	bgm_volume.editable = enabled
	AudioManager.set_enabled(enabled)
	_persist_audio_settings()


func _on_bgm_volume_changed(value: float) -> void:
	if _syncing_audio_ui:
		return
	AudioManager.set_volume(value)
	_persist_audio_settings()


func _on_backend_toggled(_enabled: bool) -> void:
	if _settings.is_empty():
		return
	_settings = _gather_settings()
	SettingsManager.save_all(_settings)
	call_deferred("_refresh_backend_status")


func _persist_audio_settings() -> void:
	var saved := SettingsManager.get_all()
	saved["audio"] = {
		"bgmEnabled": bgm_enabled.button_pressed,
		"bgmVolume": bgm_volume.value,
	}
	SettingsManager.save_all(saved)


func _refresh_backend_status() -> void:
	var gathered := _gather_settings()
	SettingsManager.save_all(gathered)
	var backend: Dictionary = gathered.get("backend", {})
	if not bool(backend.get("enabled", true)):
		backend_status.text = "故乡 Agent 当前已关闭。游戏会退回到本地旧逻辑，不会走后台证据系统。"
		backend_status.add_theme_color_override("font_color", Color("#7A3C2F"))
		return
	if str(backend.get("baseUrl", "")).strip_edges() == "":
		backend_status.text = "故乡 Agent 还没有填写后端地址。"
		backend_status.add_theme_color_override("font_color", Color("#7A3C2F"))
		return
	backend_status.text = "正在检查故乡 Agent ……"
	backend_status.add_theme_color_override("font_color", Color("#35515C"))
	var health := await BackendApiService.health()
	if not health.get("ok", false):
		backend_status.text = "故乡 Agent 没有连通：%s" % str(health.get("error", "未知错误"))
		backend_status.add_theme_color_override("font_color", Color("#7A3C2F"))
		return
	var hometown := await BackendApiService.debug_hometown()
	var profile := await BackendApiService.debug_profile()
	if not hometown.get("ok", false) and not profile.get("ok", false):
		backend_status.text = "后端在线，但调试接口还没拿到有效数据。你可以先生成故乡档案、写一条记忆，再回来查看。"
		backend_status.add_theme_color_override("font_color", Color("#4F4031"))
		return
	var hometown_data: Dictionary = hometown.get("data", {})
	var profile_data: Dictionary = profile.get("data", {})
	var base_profile: Dictionary = hometown_data.get("base_profile", {})
	var current_profile: Dictionary = profile_data.get("current_profile", {})
	var scene_count := 0
	var evidence_cache: Dictionary = hometown_data.get("evidence_cache", {})
	for _key in evidence_cache.get("scene_evidence", {}):
		scene_count += 1
	var timeline_count := (profile_data.get("timeline", []) as Array).size()
	backend_status.text = "故乡 Agent 已连通。当前 User ID：%s。基础故乡骨架：%s；场景证据：%d 组；画像时间线：%d 条。%s" % [
		str(backend.get("userId", "")),
		"已建立" if not base_profile.is_empty() else "尚未建立",
		scene_count,
		timeline_count,
		"现在可以打开观察页直接看它怎么长。" if not current_profile.is_empty() or scene_count > 0 else "先玩一会儿，证据和画像会慢慢长出来。",
	]
	backend_status.add_theme_color_override("font_color", Color("#35515C"))


func _on_img_size_changed(_new_text: String) -> void:
	_update_image_size_hint()


func _on_aspect_preset_selected(_index: int) -> void:
	var preset := _current_aspect_preset()
	match preset:
		"square":
			img_width.text = "1024"
			img_height.text = "1024"
			img_width.editable = false
			img_height.editable = false
		"four_three":
			img_width.text = "1536"
			img_height.text = "1024"
			img_width.editable = false
			img_height.editable = false
		"sixteen_nine":
			img_width.text = "1536"
			img_height.text = "1024"
			img_width.editable = false
			img_height.editable = false
		"postcard_landscape":
			img_width.text = "1536"
			img_height.text = "1024"
			img_width.editable = false
			img_height.editable = false
		_:
			img_width.editable = true
			img_height.editable = true
	_sync_image_size_preview()
	_update_image_size_hint()


func _on_dimension_changed(_new_text: String) -> void:
	_sync_image_size_preview()
	_update_image_size_hint()


func _sync_image_size_preview() -> void:
	img_size.text = ImageService.resolve_requested_size({
		"imageWidth": img_width.text.to_int(),
		"imageHeight": img_height.text.to_int(),
		"imageSize": img_size.text,
	})


func _setup_aspect_options() -> void:
	img_aspect_preset.clear()
	img_aspect_preset.add_item("明信片横图（推荐）")
	img_aspect_preset.set_item_metadata(0, "postcard_landscape")
	img_aspect_preset.add_item("横图 16:9")
	img_aspect_preset.set_item_metadata(1, "sixteen_nine")
	img_aspect_preset.add_item("标准 4:3")
	img_aspect_preset.set_item_metadata(2, "four_three")
	img_aspect_preset.add_item("正方形 1:1")
	img_aspect_preset.set_item_metadata(3, "square")
	img_aspect_preset.add_item("自定义")
	img_aspect_preset.set_item_metadata(4, "custom")


func _select_aspect_preset(value: String) -> void:
	for i in range(img_aspect_preset.item_count):
		if str(img_aspect_preset.get_item_metadata(i)) == value:
			img_aspect_preset.select(i)
			return
	img_aspect_preset.select(img_aspect_preset.item_count - 1)


func _current_aspect_preset() -> String:
	var idx := img_aspect_preset.selected
	if idx < 0:
		return "postcard_landscape"
	return str(img_aspect_preset.get_item_metadata(idx))


func _update_image_size_hint() -> void:
	var capability := ImageService.provider_capability_summary({
		"provider": img_provider.text,
		"model": img_model.text,
		"imageWidth": img_width.text.to_int(),
		"imageHeight": img_height.text.to_int(),
		"imageSize": img_size.text,
		"imageAspectPreset": _current_aspect_preset(),
	})
	var size_text := str(capability.get("requestedSize", img_size.text)).strip_edges()
	if size_text == "":
		img_size_hint.text = "这里控制的只是生成图片的尺寸，不会影响任何 UI 按钮或页面布局。"
		img_size_hint.add_theme_color_override("font_color", Color("#4F4031"))
		return
	var parts := size_text.to_lower().replace("×", "x").split("x")
	if parts.size() != 2:
		img_size_hint.text = "尺寸格式请写成 宽x高，例如 1536x864。"
		img_size_hint.add_theme_color_override("font_color", Color("#7A3C2F"))
		return
	var width := parts[0].to_int()
	var height := parts[1].to_int()
	if width <= 0 or height <= 0:
		img_size_hint.text = "尺寸格式请写成 宽x高，例如 1536x864。"
		img_size_hint.add_theme_color_override("font_color", Color("#7A3C2F"))
		return
	if width == height:
		img_size_hint.text = "当前会请求 1:1 方图。它只影响生成图片本身，不会影响任何界面布局。"
		img_size_hint.add_theme_color_override("font_color", Color("#4F4031"))
		return
	if width < height:
		img_size_hint.text = "当前是竖图比例。生成后进入明信片时裁切会更明显，但不会影响任何 UI 布局。"
		img_size_hint.add_theme_color_override("font_color", Color("#7A3C2F"))
		return
	var ratio := "%.2f" % (float(width) / float(height))
	var effective := str(capability.get("effectivePreferredSize", size_text))
	if bool(capability.get("usesFallback", false)):
		img_size_hint.text = "当前会请求 %s（比例 %s），但这个模型更可能退回到 %s。系统会优先尝试横图，再由裁切兜底。" % [size_text, ratio, effective]
		img_size_hint.add_theme_color_override("font_color", Color("#7A3C2F"))
	else:
		img_size_hint.text = "当前会请求 %s（比例 %s）。这个设置只影响 AI 出图尺寸与明信片裁切，不会影响界面按钮比例。" % [size_text, ratio]
		img_size_hint.add_theme_color_override("font_color", Color("#35515C"))
