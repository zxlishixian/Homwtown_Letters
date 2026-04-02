## 画像更新器
## 负责把单条记忆的 LLM 分析结果，按弱影响/累积影响/延迟影响融合进长期画像
class_name ProfileUpdater


static func build_profile(memories: Array, current_day: int, hometown_profile: Dictionary = {}) -> Dictionary:
	var profile: Dictionary = PastSelfProfile.empty_profile(current_day)
	profile["memory_count"] = memories.size()
	if memories.is_empty():
		return profile

	var place_scores: Dictionary = {}
	var sensory_scores: Dictionary = {}
	var emotion_scores: Dictionary = {}
	var time_scores: Dictionary = {}
	var motif_scores: Dictionary = {}
	var attention_scores: Dictionary = {}
	var disposition_scores: Dictionary = {}
	var identity_scores: Dictionary = {}
	var scene_type_scores: Dictionary = {}
	var object_scores: Dictionary = {}
	var recent_scores: Dictionary = {}

	for memory in memories:
		var analysis: Dictionary = memory.get("analysis_result", {})
		if analysis.is_empty():
			analysis = MemoryInterpreterLLM._fallback_analysis(memory, hometown_profile)

		var base_weight: float = clampf(float(analysis.get("memory_weight", 0.25)), 0.05, 1.0)
		var maturity: float = MemoryInterpreter.maturity_weight(memory, current_day)
		var recent_shadow: float = MemoryInterpreter.recent_shadow_weight(memory, current_day)
		var explicitness: float = clampf(float(analysis.get("explicitness", 0.4)), 0.0, 1.0)
		var mature_weight: float = base_weight * maturity
		var recent_weight: float = base_weight * recent_shadow
		var soft_bias: float = lerpf(1.0, 0.72, explicitness)

		if mature_weight >= 0.18:
			profile["mature_memory_count"] = int(profile.get("mature_memory_count", 0)) + 1

		_accumulate(place_scores, analysis.get("place_candidates", []), mature_weight)
		_accumulate(sensory_scores, analysis.get("sensory", []), mature_weight * soft_bias)
		_accumulate(emotion_scores, analysis.get("emotion", []), mature_weight * soft_bias)
		_accumulate(disposition_scores, analysis.get("narrative_tone", []), mature_weight * soft_bias)
		_accumulate(identity_scores, analysis.get("identity_signals", []), mature_weight)
		_accumulate(scene_type_scores, [analysis.get("scene_type", "")], mature_weight)
		_accumulate(object_scores, analysis.get("objects", []), mature_weight * 0.8)
		_accumulate(attention_scores, analysis.get("visual_clues", []), mature_weight)

		var motifs: Array = []
		motifs.append_array(analysis.get("objects", []))
		motifs.append_array(analysis.get("visual_clues", []))
		motifs.append_array(analysis.get("identity_signals", []))
		_accumulate(motif_scores, motifs, mature_weight)
		_accumulate(recent_scores, motifs, recent_weight)

	var recurring_objects := _top_items(object_scores, 6)
	profile["latent_place_affinities"] = _top_items(place_scores, 5)
	profile["sensory_biases"] = _top_items(sensory_scores, 5)
	profile["emotional_tones"] = _top_items(emotion_scores, 5)
	profile["time_biases"] = _top_items(time_scores, 4)
	profile["recurring_motifs"] = _top_items(motif_scores, 8)
	profile["scene_attention"] = _merge_focus_lists(_top_items(attention_scores, 6), recurring_objects)
	profile["narrative_disposition"] = _top_items(disposition_scores, 4)
	profile["identity_signals"] = _top_items(identity_scores, 5)
	profile["recent_memory_signals"] = _top_items(recent_scores, 4)
	profile["scene_type_biases"] = _top_items(scene_type_scores, 4)
	profile["recurring_objects"] = recurring_objects
	profile["emerging_themes"] = profile["recent_memory_signals"]
	profile["summary"] = PastSelfProfile.build_summary(profile, hometown_profile)
	return profile


static func _accumulate(store: Dictionary, items: Array, weight: float) -> void:
	for item in items:
		var key := str(item).strip_edges()
		if key == "":
			continue
		store[key] = float(store.get(key, 0.0)) + weight


static func _top_items(store: Dictionary, limit: int) -> Array:
	var entries: Array = []
	for key in store:
		entries.append({"name": key, "score": float(store[key])})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.get("score", 0.0) > b.get("score", 0.0)
	)
	return entries.slice(0, mini(entries.size(), limit))


static func _merge_focus_lists(primary: Array, secondary: Array) -> Array:
	var merged: Array = []
	for item in primary + secondary:
		var name := str(item.get("name", ""))
		if name == "":
			continue
		var exists := false
		for entry in merged:
			if str(entry.get("name", "")) == name:
				exists = true
				break
		if not exists:
			merged.append(item)
	return merged.slice(0, mini(merged.size(), 6))
