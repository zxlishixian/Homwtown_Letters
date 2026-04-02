## 记忆解释器
## 将原始记忆提炼为结构化特征，并逐渐累积为“过去的我”的长期画像
class_name MemoryInterpreter

const _PLACE_MOTIFS := {
	"lake": ["湖", "湖边", "湖面", "江", "河", "水边", "水面", "码头", "堤岸"],
	"school": ["学校", "小学", "中学", "教室", "操场", "放学", "校门", "书包"],
	"street": ["老街", "街道", "街口", "巷子", "巷口", "转角", "路口", "小店"],
	"bridge": ["桥", "桥边", "桥头"],
	"shop": ["小店", "商店", "冰柜", "摊子", "早餐店", "粉店"],
	"home": ["家里", "厨房", "窗台", "客厅", "院子", "门口"],
}

const _SENSORY_MOTIFS := {
	"晚风": ["风", "晚风", "湖风"],
	"潮湿空气": ["潮湿", "水气", "雾气", "湿润"],
	"灯光": ["灯", "灯光", "暖灯", "招牌", "路灯"],
	"饭菜香气": ["饭香", "饭菜香", "油烟", "早餐", "香味"],
	"方言": ["方言", "口音", "乡音"],
	"雨意": ["雨", "雨点", "伞"],
}

const _EMOTION_MOTIFS := {
	"安静": ["安静", "平静", "轻", "缓"],
	"怀旧": ["怀旧", "想起", "以前", "从前", "旧", "童年"],
	"克制": ["克制", "没说", "忍住", "收着"],
	"细腻": ["细小", "轻轻", "慢慢", "一点点"],
	"柔软": ["温柔", "柔软", "软", "暖"],
}

const _TIME_MOTIFS := {
	"黄昏": ["黄昏", "傍晚", "天快黑", "晚饭前"],
	"清晨": ["清晨", "早晨", "晨雾", "一早"],
	"放学后": ["放学", "下课", "回家路上"],
	"夜里": ["夜里", "入夜", "晚上"],
}


static func extract_features(memory: Dictionary, hometown_profile: Dictionary = {}) -> Dictionary:
	var haystack := _build_haystack(memory)
	var tags: Array = memory.get("tags", [])
	var places: Array = _extract_places(haystack, tags, hometown_profile)
	var sensory: Array = _extract_keywords(haystack, _SENSORY_MOTIFS)
	var emotions: Array = _extract_keywords(haystack, _EMOTION_MOTIFS)
	var times: Array = _extract_keywords(haystack, _TIME_MOTIFS)
	var motifs: Array = _merge_unique([places, sensory, times, tags])
	var dispositions: Array = _derive_dispositions(sensory, emotions, times)
	var modalities: Array = memory.get("modalities", [])
	var visual_elements: Array = memory.get("visual_elements", [])

	return {
		"places": places,
		"sensory_biases": sensory,
		"emotional_tones": emotions,
		"time_biases": times,
		"motifs": motifs,
		"narrative_disposition": dispositions,
		"visual_elements": _merge_unique([visual_elements, places, sensory]),
		"life_details": _derive_life_details(haystack),
		"modalities": modalities,
	}


static func build_past_self_profile(memories: Array, current_day: int, hometown_profile: Dictionary = {}) -> Dictionary:
	return ProfileUpdater.build_profile(memories, current_day, hometown_profile)


static func maturity_weight(memory: Dictionary, current_day: int) -> float:
	var recorded_day := int(memory.get("day_recorded", current_day))
	var age := maxi(current_day - recorded_day, 0)
	match age:
		0:
			return 0.05
		1:
			return 0.12
		2:
			return 0.22
		3:
			return 0.35
		4:
			return 0.50
		5:
			return 0.62
		_:
			return 0.75


static func recent_shadow_weight(memory: Dictionary, current_day: int) -> float:
	var recorded_day := int(memory.get("day_recorded", current_day))
	var age := maxi(current_day - recorded_day, 0)
	if age <= 1:
		return 0.16
	if age == 2:
		return 0.12
	return 0.05


static func profile_to_prompt_context(past_self_profile: Dictionary) -> String:
	return PastSelfProfile.to_prompt_context(past_self_profile)


static func _build_haystack(memory: Dictionary) -> String:
	var parts: PackedStringArray = []
	var text := str(memory.get("text", "")).strip_edges()
	if text != "":
		parts.append(text)
	for field in ["location_hint", "emotion_hint", "optional_image", "optional_video", "optional_audio"]:
		var value := str(memory.get(field, "")).strip_edges()
		if value != "":
			parts.append(value.get_file().get_basename())
	var keywords: Array = memory.get("keywords", [])
	if not keywords.is_empty():
		parts.append(" ".join(keywords))
	var tags: Array = memory.get("tags", [])
	if not tags.is_empty():
		parts.append(" ".join(tags))
	return " ".join(parts)


static func _extract_places(haystack: String, tags: Array, hometown_profile: Dictionary) -> Array:
	var results: Array = []
	for place in hometown_profile.get("placesForDailyScenes", []):
		var place_name := str(place.get("name", ""))
		if place_name != "" and (haystack.containsn(place_name) or tags.has(place_name)):
			results.append(place_name)
	for key in _PLACE_MOTIFS:
		for token in _PLACE_MOTIFS[key]:
			if haystack.containsn(token):
				results.append(token)
				break
	return _unique_strings(results)


static func _extract_keywords(haystack: String, bank: Dictionary) -> Array:
	var results: Array = []
	for label in bank:
		for token in bank[label]:
			if haystack.containsn(token):
				results.append(label)
				break
	return _unique_strings(results)


static func _derive_dispositions(sensory: Array, emotions: Array, times: Array) -> Array:
	var results: Array = []
	if sensory.has("灯光") or times.has("黄昏"):
		results.append("更容易在傍晚和灯光里停留")
	if sensory.has("潮湿空气") or sensory.has("晚风"):
		results.append("对空气和水边气息更敏感")
	if emotions.has("安静") or emotions.has("克制"):
		results.append("叙述更安静克制")
	if emotions.has("怀旧"):
		results.append("容易把眼前景物看成旧日回声")
	if emotions.has("细腻") or sensory.has("方言"):
		results.append("会先注意细小生活痕迹")
	return _unique_strings(results)


static func _derive_life_details(haystack: String) -> Array:
	var results: Array = []
	if haystack.containsn("放学"):
		results.append("放学后的路")
	if haystack.containsn("晚饭") or haystack.containsn("饭"):
		results.append("晚饭前后的烟火气")
	if haystack.containsn("小店") or haystack.containsn("商店"):
		results.append("街边小店")
	if haystack.containsn("雾"):
		results.append("雾气和水意")
	return _unique_strings(results)


static func _build_summary(profile: Dictionary, hometown_profile: Dictionary) -> String:
	var place_names := _names_only(profile.get("latent_place_affinities", []))
	var tones := _names_only(profile.get("emotional_tones", []))
	var senses := _names_only(profile.get("sensory_biases", []))
	var attention := _names_only(profile.get("scene_attention", []))
	var hometown_name := str(hometown_profile.get("hometownName", "故乡"))
	return "%s里的过去的我，慢慢被%s这些地方、%s这些情绪，以及%s这些感官线索塑形；描述场景时，更容易先注意%s。不要直接复述单条记忆，而要把它们当作长期底色。" % [
		hometown_name,
		"、".join(place_names) if not place_names.is_empty() else "熟悉的日常角落",
		"、".join(tones) if not tones.is_empty() else "温柔而克制的情绪",
		"、".join(senses) if not senses.is_empty() else "缓慢的生活气息",
		"、".join(attention) if not attention.is_empty() else "细小却真实的生活细节",
	]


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


static func _names_only(items: Array) -> PackedStringArray:
	var names: PackedStringArray = []
	for item in items:
		if item is Dictionary:
			names.append(str(item.get("name", "")))
		else:
			names.append(str(item))
	return names


static func _merge_unique(groups: Array) -> Array:
	var results: Array = []
	for group in groups:
		for item in group:
			var value := str(item).strip_edges()
			if value != "" and not results.has(value):
				results.append(value)
	return results


static func _unique_strings(items: Array) -> Array:
	var results: Array = []
	for item in items:
		var value := str(item).strip_edges()
		if value != "" and not results.has(value):
			results.append(value)
	return results
