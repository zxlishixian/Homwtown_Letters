extends Control

@onready var summary_label: Label = %SummaryLabel
@onready var meta_label: Label = %MetaLabel
@onready var affinity_list: VBoxContainer = %AffinityList
@onready var sensory_list: VBoxContainer = %SensoryList
@onready var emotion_list: VBoxContainer = %EmotionList
@onready var attention_list: VBoxContainer = %AttentionList
@onready var memory_entries: VBoxContainer = %MemoryEntries


func _ready() -> void:
	GameState.state_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	GameState.refresh_past_self_profile()
	var profile: Dictionary = GameState.past_self_profile
	summary_label.text = str(profile.get("summary", "过去的我还没有形成明显的长期画像。"))
	meta_label.text = "当前天数：%d  ·  原始记忆：%d  ·  已沉淀记忆：%d" % [
		GameState.current_day,
		GameState.memories.size(),
		int(profile.get("mature_memory_count", 0)),
	]

	_fill_weighted_list(affinity_list, profile.get("latent_place_affinities", []), "还没有明显偏爱地点")
	_fill_weighted_list(sensory_list, profile.get("sensory_biases", []), "感官偏好还很弱")
	_fill_weighted_list(emotion_list, profile.get("emotional_tones", []), "情绪底色还没清晰成形")
	_fill_weighted_list(attention_list, profile.get("scene_attention", []), "暂时还没有稳定的景物关注点")
	_fill_memory_entries()


func _fill_weighted_list(container: VBoxContainer, items: Array, empty_text: String) -> void:
	for child in container.get_children():
		child.queue_free()

	if items.is_empty():
		container.add_child(_make_note_label(empty_text))
		return

	for item in items:
		var label := Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_color_override("font_color", Color("#35291F"))
		label.text = "• %s  (%.2f)" % [str(item.get("name", "")), float(item.get("score", 0.0))]
		container.add_child(label)


func _fill_memory_entries() -> void:
	for child in memory_entries.get_children():
		child.queue_free()

	if GameState.memories.is_empty():
		memory_entries.add_child(_make_note_label("还没有原始记忆。先去 Memory 页写下一段回忆，再回来查看画像如何变化。"))
		return

	for memory in GameState.memories:
		var panel := PanelContainer.new()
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

		var label := Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_color_override("font_color", Color("#35291F"))
		var maturity := MemoryInterpreter.maturity_weight(memory, GameState.current_day)
		var analysis: Dictionary = memory.get("analysis_result", {})
		if analysis.is_empty():
			analysis = MemoryInterpreterLLM._fallback_analysis(memory, GameState.hometown_profile)
		label.text = "%s\n成熟度：%.2f  ·  记录日：%d  ·  显性度：%.2f\nsummary：%s\nscene_type：%s\nplace_candidates：%s\nsensory：%s\nemotion：%s\nnarrative_tone：%s\nobjects：%s\npeople：%s\nidentity_signals：%s\nvisual_clues：%s\nmemory_weight：%.2f" % [
			str(memory.get("text", "无文字记忆")),
			maturity,
			int(memory.get("day_recorded", 0)),
			float(analysis.get("explicitness", 0.0)),
			str(analysis.get("summary", "")),
			str(analysis.get("scene_type", "")),
			"、".join(analysis.get("place_candidates", [])),
			"、".join(analysis.get("sensory", [])),
			"、".join(analysis.get("emotion", [])),
			"、".join(analysis.get("narrative_tone", [])),
			"、".join(analysis.get("objects", [])),
			"、".join(analysis.get("people", [])),
			"、".join(analysis.get("identity_signals", [])),
			"、".join(analysis.get("visual_clues", [])),
			float(analysis.get("memory_weight", 0.0)),
		]
		panel.add_child(label)
		memory_entries.add_child(panel)


func _make_note_label(text: String) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", Color("#6F5A45"))
	label.text = text
	return label
