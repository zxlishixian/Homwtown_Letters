## 记忆存储器
## 负责把多模态输入整理成统一的原始记忆结构，并附带提取后的结构化特征
class_name MemoryStore


static func normalize_memory_input(entry: Dictionary, current_day: int, hometown_profile: Dictionary = {}) -> Dictionary:
	var timestamp := str(entry.get("timestamp", Time.get_datetime_string_from_system()))
	var text := str(entry.get("text", "")).strip_edges()
	var tags := _normalize_string_array(entry.get("tags", []))
	var keywords := _normalize_string_array(entry.get("keywords", []))
	var modalities := _collect_modalities(entry)
	var analysis_result: Dictionary = entry.get("analysis_result", {})

	var memory := {
		"id": str(entry.get("id", "memory-%d" % int(Time.get_unix_time_from_system()))),
		"text": text,
		"text_memory": str(entry.get("text_memory", text)).strip_edges(),
		"tags": tags,
		"keywords": keywords,
		"timestamp": timestamp,
		"day_recorded": int(entry.get("day_recorded", current_day)),
		"location_hint": str(entry.get("location_hint", entry.get("location", ""))).strip_edges(),
		"emotion_hint": str(entry.get("emotion_hint", entry.get("emotion", ""))).strip_edges(),
		"optional_image": str(entry.get("optional_image", "")).strip_edges(),
		"image_memory": str(entry.get("image_memory", entry.get("optional_image", ""))).strip_edges(),
		"optional_video": str(entry.get("optional_video", "")).strip_edges(),
		"optional_audio": str(entry.get("optional_audio", "")).strip_edges(),
		"modalities": modalities,
		"source_kind": str(entry.get("source_kind", "player_memory")),
		"analysis_status": str(entry.get("analysis_status", "raw_saved")),
		"pending_analysis": bool(entry.get("pending_analysis", false)),
		"analysis_updated_at": str(entry.get("analysis_updated_at", timestamp)),
		"fingerprint": str(entry.get("fingerprint", "")),
		"raw_inputs": {
			"text": text,
			"image": str(entry.get("optional_image", "")).strip_edges(),
			"video": str(entry.get("optional_video", "")).strip_edges(),
			"audio": str(entry.get("optional_audio", "")).strip_edges(),
			"keywords": keywords,
		},
	}

	memory["visual_elements"] = _infer_visual_elements(memory)
	memory["analysis_result"] = analysis_result
	memory["extracted_features"] = _analysis_to_legacy_features(
		analysis_result if not analysis_result.is_empty() else MemoryInterpreterLLM._fallback_analysis(memory, hometown_profile)
	)
	return memory


static func _collect_modalities(entry: Dictionary) -> Array:
	var modalities: Array = []
	if str(entry.get("text", "")).strip_edges() != "":
		modalities.append("text")
	if str(entry.get("optional_image", "")).strip_edges() != "":
		modalities.append("image")
	if str(entry.get("optional_video", "")).strip_edges() != "":
		modalities.append("video")
	if str(entry.get("optional_audio", "")).strip_edges() != "":
		modalities.append("audio")
	return modalities


static func _infer_visual_elements(memory: Dictionary) -> Array:
	var results: Array = []
	var haystack := "%s %s %s" % [
		memory.get("text", ""),
		memory.get("optional_image", ""),
		memory.get("optional_video", ""),
	]
	var clues := {
		"湖面": ["湖", "江", "河", "水"],
		"远山": ["山", "远山"],
		"老街": ["老街", "街道", "巷子"],
		"校门": ["学校", "校门", "操场"],
		"路灯": ["灯", "路灯", "招牌"],
		"雾气": ["雾", "水气"],
		"小店": ["小店", "商店", "摊子"],
	}
	for label in clues:
		for token in clues[label]:
			if haystack.containsn(token):
				results.append(label)
				break
	return _normalize_string_array(results)


static func _normalize_string_array(items: Variant) -> Array:
	var results: Array = []
	if items is Array:
		for item in items:
			var value := str(item).strip_edges()
			if value != "" and not results.has(value):
				results.append(value)
	elif items is String:
		for part in str(items).split(","):
			var clean := part.strip_edges()
			if clean != "" and not results.has(clean):
				results.append(clean)
	return results


static func _analysis_to_legacy_features(analysis: Dictionary) -> Dictionary:
	return {
		"places": _normalize_string_array(analysis.get("place_candidates", [])),
		"sensory_biases": _normalize_string_array(analysis.get("sensory", [])),
		"emotional_tones": _normalize_string_array(analysis.get("emotion", [])),
		"time_biases": [],
		"motifs": _normalize_string_array(analysis.get("identity_signals", [])) + _normalize_string_array(analysis.get("objects", [])),
		"narrative_disposition": _normalize_string_array(analysis.get("narrative_tone", [])),
		"visual_elements": _normalize_string_array(analysis.get("visual_clues", [])),
		"life_details": _normalize_string_array(analysis.get("objects", [])),
		"modalities": _normalize_string_array(analysis.get("modalities", [])),
	}
