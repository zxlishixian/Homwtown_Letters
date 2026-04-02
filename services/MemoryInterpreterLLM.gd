## 记忆 LLM 解释器
## 负责调用文本模型真正分析单条记忆，并输出结构化 JSON
class_name MemoryInterpreterLLM


static func analyze_memory(memory: Dictionary, hometown_profile: Dictionary = {}, current_profile: Dictionary = {}) -> Dictionary:
	var settings: Dictionary = SettingsManager.get_text_settings()
	if str(settings.get("apiKey", "")).strip_edges() == "":
		return _fallback_analysis(memory, hometown_profile)

	var prompt := PromptBuilder.memory_analysis_prompt(memory, hometown_profile, current_profile)
	var result := await LlmService.chat_completion(settings, prompt, 900)
	if not result.get("ok", false):
		return _fallback_analysis(memory, hometown_profile)

	var parsed: Dictionary = LlmService.parse_json_content(result.get("content", ""))
	if parsed.is_empty():
		return _fallback_analysis(memory, hometown_profile)
	return _normalize_analysis(parsed, memory, hometown_profile)


static func _normalize_analysis(raw: Dictionary, memory: Dictionary, hometown_profile: Dictionary = {}) -> Dictionary:
	var normalized := {
		"summary": str(raw.get("summary", "")).strip_edges(),
		"scene_type": str(raw.get("scene_type", "")).strip_edges(),
		"sensory": _normalize_string_array(raw.get("sensory", [])),
		"emotion": _normalize_string_array(raw.get("emotion", [])),
		"narrative_tone": _normalize_string_array(raw.get("narrative_tone", [])),
		"objects": _normalize_string_array(raw.get("objects", [])),
		"people": _normalize_string_array(raw.get("people", [])),
		"place_candidates": _normalize_string_array(raw.get("place_candidates", [])),
		"identity_signals": _normalize_string_array(raw.get("identity_signals", [])),
		"visual_clues": _normalize_string_array(raw.get("visual_clues", [])),
		"memory_weight": clampf(float(raw.get("memory_weight", 0.32)), 0.05, 1.0),
		"explicitness": clampf(float(raw.get("explicitness", 0.35)), 0.0, 1.0),
		"raw_model": str(SettingsManager.get_text_settings().get("model", "")),
		"analysis_version": "llm_v1",
	}

	if normalized["summary"] == "":
		normalized["summary"] = str(memory.get("text", "")).strip_edges().left(42)
	if normalized["scene_type"] == "":
		normalized["scene_type"] = _infer_scene_type(normalized["place_candidates"], hometown_profile)
	if normalized["place_candidates"].is_empty():
		normalized["place_candidates"] = _infer_places_from_hometown(memory, hometown_profile)
	if normalized["visual_clues"].is_empty():
		normalized["visual_clues"] = MemoryStore._normalize_string_array(memory.get("visual_elements", []))
	return normalized


static func _fallback_analysis(memory: Dictionary, hometown_profile: Dictionary = {}) -> Dictionary:
	var extracted: Dictionary = MemoryInterpreter.extract_features(memory, hometown_profile)
	return {
		"summary": str(memory.get("text", "")).strip_edges().left(42),
		"scene_type": _infer_scene_type(extracted.get("places", []), hometown_profile),
		"sensory": _normalize_string_array(extracted.get("sensory_biases", [])),
		"emotion": _normalize_string_array(extracted.get("emotional_tones", [])),
		"narrative_tone": _normalize_string_array(extracted.get("narrative_disposition", [])),
		"objects": _normalize_string_array(extracted.get("life_details", [])),
		"people": [],
		"place_candidates": _normalize_string_array(extracted.get("places", [])),
		"identity_signals": _normalize_string_array(extracted.get("motifs", [])),
		"visual_clues": _normalize_string_array(extracted.get("visual_elements", [])),
		"memory_weight": 0.22,
		"explicitness": 0.4,
		"raw_model": "fallback_rules",
		"analysis_version": "fallback_v1",
	}


static func _infer_scene_type(place_candidates: Array, hometown_profile: Dictionary = {}) -> String:
	for value in place_candidates:
		var text := str(value)
		if text.contains("湖") or text.contains("江") or text.contains("河"):
			return "waterside"
		if text.contains("街") or text.contains("巷"):
			return "street"
		if text.contains("校") or text.contains("操场"):
			return "school"
		if text.contains("店") or text.contains("摊"):
			return "shopfront"
	for place in hometown_profile.get("placesForDailyScenes", []):
		var kind := str(place.get("kind", ""))
		if kind != "":
			return kind
	return "daily_scene"


static func _infer_places_from_hometown(memory: Dictionary, hometown_profile: Dictionary) -> Array:
	var haystack := str(memory.get("text", "")) + " " + str(memory.get("location_hint", ""))
	var matches: Array = []
	for place in hometown_profile.get("placesForDailyScenes", []):
		var name := str(place.get("name", ""))
		if name != "" and haystack.containsn(name):
			matches.append(name)
	return _normalize_string_array(matches)


static func _normalize_string_array(items: Variant) -> Array:
	var results: Array = []
	if items is Array:
		for item in items:
			var value := str(item).strip_edges()
			if value != "" and not results.has(value):
				results.append(value)
	elif items is String:
		for item in str(items).split(","):
			var value := item.strip_edges()
			if value != "" and not results.has(value):
				results.append(value)
	return results
