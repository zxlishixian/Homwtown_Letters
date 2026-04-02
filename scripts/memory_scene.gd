extends Control

@onready var hometown_name: Label = %HometownName
@onready var hometown_desc: Label = %HometownDesc
@onready var btn_write_memory: Button = %BtnWriteMemory
@onready var memory_list: VBoxContainer = %MemoryList
@onready var profile_intro: Label = %ProfileIntro
@onready var places_flow: HFlowContainer = %PlacesFlow
@onready var sensory_flow: HFlowContainer = %SensoryFlow
@onready var identity_list: VBoxContainer = %IdentityList
@onready var recent_list: VBoxContainer = %RecentList
@onready var not_ready_label: Label = %NotReadyLabel
@onready var content_vbox: VBoxContainer = %ContentVBox
@onready var toast_layer: Control = %ToastLayer
@onready var detail_overlay: Control = %MemoryDetailOverlay
@onready var detail_dim: ColorRect = %Dim
@onready var detail_panel: PanelContainer = %DetailPanel
@onready var btn_close_detail: Button = %BtnCloseDetail
@onready var detail_title: Label = %DetailTitle
@onready var detail_body: Label = %DetailBody
@onready var detail_meta: Label = %DetailMeta
@onready var detail_image_wrap: PanelContainer = %DetailImageWrap
@onready var detail_image: TextureRect = %DetailImage
@onready var detail_image_note: Label = %DetailImageNote

var _detail_memory: Dictionary = {}

func _ready() -> void:
	btn_write_memory.pressed.connect(_on_open_write_page)
	btn_close_detail.pressed.connect(_hide_memory_detail)
	detail_dim.gui_input.connect(_on_detail_overlay_input)
	GameState.state_changed.connect(_refresh)
	ApiClient.memory_analysis_completed.connect(_on_memory_analysis_completed)
	_refresh()


func _refresh() -> void:
	if not GameState.is_initialized:
		not_ready_label.visible = true
		content_vbox.visible = false
		return

	not_ready_label.visible = false
	content_vbox.visible = true

	var profile: Dictionary = GameState.hometown_profile
	hometown_name.text = "记忆册 · %s" % profile.get("hometownName", "故乡")
	hometown_desc.text = "这里放着我想起来的一些事。它们会先被收下，再一点点沉进过去的我心里。"

	_fill_profile_panel()
	_fill_memory_list()


func _on_open_write_page() -> void:
	SceneRouter.goto("memory_write")


func _fill_memory_list() -> void:
	for child in memory_list.get_children():
		child.queue_free()

	for memory in GameState.memories:
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.custom_minimum_size = Vector2(0, 132)
		panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		panel.gui_input.connect(func(event: InputEvent): _on_memory_card_input(event, memory))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#F7F5EF")
		sb.border_color = Color("#AFCBFF")
		sb.border_width_left = 1
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
		sb.corner_radius_top_left = 12
		sb.corner_radius_top_right = 12
		sb.corner_radius_bottom_left = 12
		sb.corner_radius_bottom_right = 12
		sb.content_margin_left = 12
		sb.content_margin_top = 10
		sb.content_margin_right = 12
		sb.content_margin_bottom = 10
		panel.add_theme_stylebox_override("panel", sb)

		var vbox := VBoxContainer.new()
		vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vbox.add_theme_constant_override("separation", 6)

		var body := Label.new()
		body.text = _memory_preview_text(memory)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.custom_minimum_size = Vector2(0, 64)
		body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		body.add_theme_color_override("font_color", Color("#35291F"))
		body.add_theme_font_size_override("font_size", 15)
		vbox.add_child(body)

		var tags: Array = memory.get("tags", [])
		if not tags.is_empty():
			var tag_label := Label.new()
			tag_label.text = "标签：" + "、".join(tags)
			tag_label.add_theme_color_override("font_color", Color("#6F5A45"))
			tag_label.add_theme_font_size_override("font_size", 12)
			vbox.add_child(tag_label)

		var meta := Label.new()
		meta.text = "%s\n%s" % [_friendly_analysis_status(str(memory.get("analysis_status", "raw_saved"))), str(memory.get("timestamp", ""))]
		meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		meta.add_theme_color_override("font_color", Color("#6F5A45"))
		meta.add_theme_font_size_override("font_size", 12)
		vbox.add_child(meta)

		if str(memory.get("optional_image", "")).strip_edges() != "":
			var attachment := Label.new()
			attachment.text = "已附上一张图片"
			attachment.add_theme_color_override("font_color", Color("#5E8E73"))
			attachment.add_theme_font_size_override("font_size", 12)
			vbox.add_child(attachment)

		var open_hint := Label.new()
		open_hint.text = "点开看完整内容"
		open_hint.add_theme_color_override("font_color", Color("#35515C"))
		open_hint.add_theme_font_size_override("font_size", 12)
		vbox.add_child(open_hint)

		panel.add_child(vbox)
		memory_list.add_child(panel)


func _fill_flow(flow: HFlowContainer, items: Array, bg_color: Color, text_color: Color) -> void:
	for child in flow.get_children():
		child.queue_free()
	for item in items:
		var panel := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg_color
		sb.corner_radius_top_left = 12
		sb.corner_radius_top_right = 12
		sb.corner_radius_bottom_left = 12
		sb.corner_radius_bottom_right = 12
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 4
		sb.content_margin_bottom = 4
		panel.add_theme_stylebox_override("panel", sb)

		var lbl := Label.new()
		lbl.text = str(item)
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.add_theme_color_override("font_color", text_color)
		panel.add_child(lbl)
		flow.add_child(panel)


func _fill_profile_panel() -> void:
	var profile: Dictionary = GameState.past_self_profile
	profile_intro.text = str(profile.get("summary", "有些印象还很轻，但它们已经在心里慢慢留下来了。"))

	_fill_flow(
		places_flow,
		_names_only(profile.get("latent_place_affinities", []), "熟悉的地方还在慢慢浮出来"),
		Color("#AFCBFF"),
		Color("#35515C")
	)
	_fill_flow(
		sensory_flow,
		_names_only(profile.get("sensory_biases", []), "风、光和气味还在慢慢靠近"),
		Color("#A8D5BA"),
		Color("#35515C")
	)
	_fill_phrase_list(identity_list, _identity_phrases(profile))
	_fill_phrase_list(recent_list, _recent_impression_phrases(profile))


func _fill_phrase_list(container: VBoxContainer, phrases: Array) -> void:
	for child in container.get_children():
		child.queue_free()
	for phrase in phrases:
		var label := Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_color_override("font_color", Color("#5A4A39"))
		label.add_theme_font_size_override("font_size", 13)
		label.text = "• " + str(phrase)
		container.add_child(label)


func _identity_phrases(profile: Dictionary) -> Array:
	var phrases: Array = []
	for item in profile.get("identity_signals", []):
		var name := str(item.get("name", ""))
		if name != "":
			phrases.append(_identity_line(name))
		if phrases.size() >= 4:
			break
	for item in profile.get("narrative_disposition", []):
		var name := str(item.get("name", ""))
		if name != "":
			phrases.append(_identity_line(name))
		if phrases.size() >= 4:
			break
	if phrases.is_empty():
		phrases.append("有些小习惯还不够明显，但已经在慢慢长出来。")
	return _unique_lines(phrases)


func _recent_impression_phrases(profile: Dictionary) -> Array:
	var phrases: Array = []
	for item in profile.get("recent_memory_signals", []):
		var name := str(item.get("name", ""))
		if name != "":
			phrases.append("最近总会想起%s。" % name)
		if phrases.size() >= 3:
			break
	for item in profile.get("scene_attention", []):
		var name := str(item.get("name", ""))
		if name != "":
			phrases.append("%s，好像慢慢留了下来。" % name)
		if phrases.size() >= 4:
			break
	if phrases.is_empty():
		phrases.append("这阵子留下来的东西还不多，但它们已经开始慢慢沉下来了。")
	return _unique_lines(phrases)


func _identity_line(name: String) -> String:
	if name.contains("不爱说") or name.contains("安静") or name.contains("克制"):
		return "不太会一下子说很多话。"
	if name.contains("细") or name.contains("小"):
		return "会把很小的事情记很久。"
	if name.contains("走") or name.contains("停") or name.contains("看"):
		return "总会在热闹结束后多停一下。"
	if name.contains("风") or name.contains("空气") or name.contains("水"):
		return "会被风和空气里的变化悄悄打动。"
	return name + "，慢慢也成了过去的我的一部分。"


func _names_only(items: Array, empty_text: String) -> Array:
	var values: Array = []
	for item in items:
		var name := str(item.get("name", "")) if item is Dictionary else str(item)
		if name != "":
			values.append(name)
	if values.is_empty():
		values.append(empty_text)
	return values


func _unique_lines(items: Array) -> Array:
	var result: Array = []
	for item in items:
		var text := str(item).strip_edges()
		if text != "" and not result.has(text):
			result.append(text)
	return result


func _friendly_analysis_status(status: String) -> String:
	match status:
		"pending_analysis":
			return "正在整理这段记忆…"
		"analysis_complete":
			return "这段记忆已经放进记忆册"
		"analysis_failed":
			return "先收下了，整理会稍后再试"
		_:
			return "这段记忆已经收下了"


func _show_memory_detail(memory: Dictionary) -> void:
	_detail_memory = memory
	detail_title.text = "这段记忆"
	detail_body.text = str(memory.get("text", ""))
	var meta_lines: Array = [str(memory.get("timestamp", ""))]
	var tags: Array = memory.get("tags", [])
	if not tags.is_empty():
		meta_lines.append("标签：" + "、".join(tags))
	meta_lines.append(_friendly_analysis_status(str(memory.get("analysis_status", "raw_saved"))))
	detail_meta.text = "\n".join(meta_lines)

	var image_path := str(memory.get("image_memory", memory.get("optional_image", ""))).strip_edges()
	if image_path != "":
		var texture := _load_memory_texture(image_path)
		if texture:
			detail_image.texture = texture
			detail_image_wrap.visible = true
		else:
			detail_image.texture = null
			detail_image_wrap.visible = false
		detail_image_note.text = _memory_image_note(memory)
		detail_image_note.visible = true
	else:
		detail_image.texture = null
		detail_image_wrap.visible = false
		detail_image_note.visible = false

	detail_overlay.visible = true
	detail_overlay.modulate.a = 0.0
	detail_panel.scale = Vector2(0.97, 0.97)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(detail_overlay, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(detail_panel, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _hide_memory_detail() -> void:
	if not detail_overlay.visible:
		return
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(detail_overlay, "modulate:a", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(detail_panel, "scale", Vector2(0.98, 0.98), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tween.finished
	detail_overlay.visible = false


func _on_detail_overlay_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_hide_memory_detail()


func _on_memory_card_input(event: InputEvent, memory: Dictionary) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_show_memory_detail(memory)


func _memory_preview_text(memory: Dictionary) -> String:
	var text := str(memory.get("text", "")).strip_edges()
	if text.length() <= 88:
		return text
	return text.left(88).rstrip("，。！？；：,.!?;: ") + "…"


func _load_memory_texture(path_text: String) -> Texture2D:
	var path := path_text.strip_edges()
	if path == "":
		return null
	if path.begins_with("user://"):
		path = ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		var image := Image.new()
		if image.load(path) == OK:
			return ImageTexture.create_from_image(image)
	var resource := load(path_text)
	return resource if resource is Texture2D else null


func _memory_image_note(memory: Dictionary) -> String:
	var analysis: Dictionary = memory.get("analysis_result", {})
	var clues: Array = analysis.get("visual_clues", [])
	if not clues.is_empty():
		var preview: Array = []
		for clue in clues.slice(0, mini(clues.size(), 3)):
			preview.append(str(clue))
		return "这张照片已经被收进记忆册了。它会记住里面的%s，以后寄来的画面也会慢慢参考它。" % "、".join(preview)
	return "这张照片已经被收进记忆册了。它里面的颜色、地方和空气感，会一点点留在后面的明信片里。"


func _on_memory_analysis_completed(memory_id: String, status: String, message: String) -> void:
	if not is_inside_tree():
		return
	if status == "analysis_complete":
		_show_toast(message)
	elif status == "analysis_failed":
		_show_toast("这段记忆先收好了，整理会稍后再试。")


func _show_toast(message: String) -> void:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.968627, 0.960784, 0.937255, 0.96)
	sb.border_color = Color("#A8D5BA")
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 12
	sb.corner_radius_top_right = 12
	sb.corner_radius_bottom_left = 12
	sb.corner_radius_bottom_right = 12
	sb.shadow_color = Color(0.12, 0.09, 0.06, 0.12)
	sb.shadow_size = 6
	sb.content_margin_left = 14
	sb.content_margin_top = 10
	sb.content_margin_right = 14
	sb.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", sb)

	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", Color("#35515C"))
	label.add_theme_font_size_override("font_size", 13)
	panel.add_child(label)
	toast_layer.add_child(panel)

	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -300.0
	panel.offset_right = 0.0
	panel.offset_top = float(toast_layer.get_child_count() - 1) * 62.0
	panel.offset_bottom = panel.offset_top + 52.0
	panel.modulate.a = 0.0
	panel.position.y += 8.0

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(panel, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(panel, "position:y", panel.position.y - 8.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(1.8).timeout
	var fade := create_tween()
	fade.set_parallel(true)
	fade.tween_property(panel, "modulate:a", 0.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fade.tween_property(panel, "position:y", panel.position.y - 4.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await fade.finished
	if is_instance_valid(panel):
		panel.queue_free()
