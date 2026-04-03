extends Control

@onready var status_label: Label = %StatusLabel
@onready var base_text: Label = %BaseText
@onready var evidence_text: Label = %EvidenceText
@onready var memory_text: Label = %MemoryText
@onready var profile_text: Label = %ProfileText
@onready var diff_text: Label = %DiffText
@onready var logs_text: Label = %LogsText


func _ready() -> void:
	call_deferred("_refresh")


func _refresh() -> void:
	var backend := SettingsManager.get_backend_settings()
	if not bool(backend.get("enabled", true)):
		status_label.text = "故乡 Agent 当前已关闭。先在设置里打开它，再回来观察。"
		status_label.add_theme_color_override("font_color", Color("#7A3C2F"))
		return

	status_label.text = "正在读取后端观察数据……"
	status_label.add_theme_color_override("font_color", Color("#35515C"))

	var health := await BackendApiService.health()
	if not health.get("ok", false):
		status_label.text = "后端没有连通：%s\n当前地址：%s" % [
			str(health.get("error", "未知错误")),
			str(backend.get("baseUrl", "")),
		]
		status_label.add_theme_color_override("font_color", Color("#7A3C2F"))
		_fill_empty()
		return

	var hometown := await BackendApiService.debug_hometown()
	var profile := await BackendApiService.debug_profile()
	var logs := await BackendApiService.debug_logs()
	var agent := await BackendApiService.debug_agent()

	status_label.text = "故乡 Agent 已连通。\nBase URL：%s\nUser ID：%s" % [
		str(backend.get("baseUrl", "")),
		str(backend.get("userId", "")),
	]
	status_label.add_theme_color_override("font_color", Color("#35515C"))

	_fill_hometown(hometown.get("data", {}) if hometown.get("ok", false) else {})
	_fill_profile(profile.get("data", {}) if profile.get("ok", false) else {})
	_fill_logs(logs.get("data", {}) if logs.get("ok", false) else {}, agent.get("data", {}) if agent.get("ok", false) else {})


func _fill_empty() -> void:
	base_text.text = "还没有拿到故乡档案。"
	evidence_text.text = "还没有证据库内容。"
	memory_text.text = "还没有可观察的记忆影响。"
	profile_text.text = "还没有画像数据。"
	diff_text.text = "还没有差异可比。"
	logs_text.text = "还没有日志。"


func _fill_hometown(hometown: Dictionary) -> void:
	var base_profile: Dictionary = hometown.get("base_profile", {})
	var evidence_cache: Dictionary = hometown.get("evidence_cache", {})
	var scene_evidence: Dictionary = evidence_cache.get("scene_evidence", {})
	var image_evidence: Array = evidence_cache.get("image_evidence", [])
	var query_history: Array = evidence_cache.get("query_history", [])

	base_text.text = "家乡：%s\n骨架摘要：%s\n核心地点：%s\n日常场景：%s" % [
		str(base_profile.get("place_name", "还没有")),
		str(base_profile.get("summary", "还没有建立基础故乡骨架。")),
		_join_strings(base_profile.get("key_places", [])),
		_join_strings(base_profile.get("daily_scenes", [])),
	]

	var scene_lines: Array[String] = []
	for key in scene_evidence.keys():
		var entries: Array = scene_evidence.get(key, [])
		scene_lines.append("%s：%d 条证据" % [str(key), entries.size()])
	if scene_lines.is_empty():
		scene_lines.append("还没有有效场景证据，说明召回或清洗还没跑通。")
	evidence_text.text = "场景证据：\n%s\n\n图片证据：%d 条\n查询历史：%d 次" % [
		"\n".join(scene_lines),
		image_evidence.size(),
		query_history.size(),
	]

	var diff: Dictionary = hometown.get("profile_diff", {})
	diff_text.text = "新增地点：%s\n强化视觉特征：%s\n场景权重变化：%s" % [
		_join_strings(diff.get("added_places", [])),
		_join_strings(diff.get("strengthened_visuals", [])),
		_join_strings(diff.get("scene_weight_changes", [])),
	]


func _fill_profile(profile: Dictionary) -> void:
	var current_profile: Dictionary = profile.get("current_profile", {})
	var memory_ledger: Array = profile.get("memory_ledger", [])
	var timeline: Array = profile.get("timeline", [])

	profile_text.text = "当前画像：%s\n\n地点偏好：%s\n感官偏好：%s\n身份线索：%s\n画像时间线：%d 条" % [
		str(current_profile.get("summary", "还没有成形。")),
		_join_weighted(current_profile.get("latent_place_affinities", [])),
		_join_weighted(current_profile.get("sensory_biases", [])),
		_join_strings(current_profile.get("identity_signals", [])),
		timeline.size(),
	]

	var memory_lines: Array[String] = []
	for entry in memory_ledger.slice(max(memory_ledger.size() - 4, 0), memory_ledger.size()):
		var analysis: Dictionary = entry.get("analysis", {})
		memory_lines.append("• %s\n  地点：%s\n  视觉：%s\n  搜索：%s" % [
			str(entry.get("text", "")).left(28),
			_join_strings(analysis.get("place_candidates", [])),
			_join_strings(analysis.get("visual_clues", [])),
			_join_strings(analysis.get("search_queries", [])),
		])
	if memory_lines.is_empty():
		memory_lines.append("还没有后端记忆账本。先写一条记忆，再回来检查这条链是否真的打通。")
	memory_text.text = "\n".join(memory_lines)


func _fill_logs(logs: Dictionary, agent: Dictionary) -> void:
	var search_log: Array = logs.get("search_log", [])
	var agent_log: Array = agent.get("agent_log", [])
	var lines: Array[String] = []
	for entry in search_log.slice(max(search_log.size() - 6, 0), search_log.size()):
		lines.append("• [%s] %s -> %s (%s)" % [
			str(entry.get("trigger", entry.get("event", "search"))),
			str(entry.get("query", "")),
			str(entry.get("result_count", entry.get("status", ""))),
			str(entry.get("source_hint", entry.get("error", ""))),
		])
	for entry in agent_log.slice(max(agent_log.size() - 4, 0), agent_log.size()):
		lines.append("• agent: %s / %s" % [str(entry.get("event", "")), str(entry.get("detail", ""))])
	if lines.is_empty():
		lines.append("还没有搜索日志。说明故乡 Agent 还没真正被触发，或者请求没有进后端。")
	logs_text.text = "\n".join(lines)


func _join_strings(items: Variant) -> String:
	var texts: Array[String] = []
	for item in items if items is Array else []:
		var value := str(item).strip_edges()
		if value != "":
			texts.append(value)
	return "、".join(texts) if not texts.is_empty() else "还没有"


func _join_weighted(items: Variant) -> String:
	var texts: Array[String] = []
	for item in items if items is Array else []:
		if item is Dictionary:
			texts.append("%s(%.2f)" % [str(item.get("name", "")), float(item.get("score", 0.0))])
	return "、".join(texts) if not texts.is_empty() else "还没有"
