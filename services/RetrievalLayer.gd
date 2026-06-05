## 本地 Retrieval Fallback 层
## 真正的联网搜索、evidence 融合与 generation_context 主链已迁移到后端。
## Godot 端这里只负责：
## 1. backend 不可用时的本地兜底；
## 2. 把本地故乡资料与已有画像整理成 prompt 可用的最小上下文。
## 注意：这里不再是正常主证据源。
class_name RetrievalLayer


static func retrieve_place_bundle(hometown_input: Dictionary, hometown_profile: Dictionary, place_name: String,
		past_self_profile: Dictionary, current_day: int) -> Dictionary:
	var bundle := {
		"place_name": place_name,
		"generated_day": current_day,
		"local_facts": _collect_local_facts(hometown_input, hometown_profile, place_name),
		"local_visual_cues": _collect_local_visual_cues(hometown_profile, place_name),
		"life_cues": _collect_life_cues(hometown_profile, place_name),
		"memory_resonance": _collect_memory_resonance(past_self_profile, place_name),
		"remote_text_snippets": [],
		"remote_photo_refs": [],
		"evidence_sources": ["local_profile_only"],
		"scene_summary": "",
	}

	bundle["scene_summary"] = _build_scene_summary(bundle)
	return bundle


static func bundle_to_prompt_context(bundle: Dictionary) -> String:
	return (
		"- 场景背景可参考：%s\n" % "；".join(bundle.get("local_facts", []))
		+ "- 画面里可自然出现：%s\n" % "、".join(bundle.get("local_visual_cues", []))
		+ "- 日常氛围可参考：%s\n" % "、".join(bundle.get("life_cues", []))
		+ "- 过去的我更容易注意：%s\n" % "、".join(bundle.get("memory_resonance", []))
		+ "- 真实资料里提到：%s\n" % "；".join(bundle.get("remote_text_snippets", []))
		+ "- 图片参考里能看到：%s\n" % "、".join(_photo_titles(bundle.get("remote_photo_refs", [])))
		+ "- 组合后的生活场景参考：%s" % str(bundle.get("scene_summary", ""))
	)


static func _collect_local_facts(hometown_input: Dictionary, hometown_profile: Dictionary, place_name: String) -> Array:
	var facts: Array = []
	var hometown_name := str(hometown_profile.get("hometownName", "故乡"))
	facts.append("%s在%s的日常里" % [place_name, hometown_name])
	for place in hometown_profile.get("placesForDailyScenes", []):
		if str(place.get("name", "")) == place_name:
			facts.append(str(place.get("description", "")))
			break
	for landmark in hometown_profile.get("landmarks", []):
		if place_name.contains(str(landmark)) or str(landmark).contains(place_name):
			facts.append("地点与地标“%s”有关" % str(landmark))
	var resolved := HometownResolver.resolve(hometown_input)
	var geo_identity := str(resolved.get("geographicIdentity", "")).strip_edges()
	if geo_identity != "":
		facts.append(geo_identity)
	return _unique_strings(facts)


static func _collect_local_visual_cues(hometown_profile: Dictionary, place_name: String) -> Array:
	var cues: Array = []
	for hint in hometown_profile.get("visualStyleHints", []):
		cues.append(str(hint))
	for item in hometown_profile.get("localCulture", []):
		var text := str(item)
		if text.contains("湖") or place_name.contains("湖"):
			cues.append("水汽、雾感和湖边空气")
		if text.contains("街") or place_name.contains("街"):
			cues.append("街边招牌、暖灯和步行尺度")
		if text.contains("学校") or place_name.contains("学"):
			cues.append("校门、放学路和书包感")
	return _unique_strings(cues)


static func _collect_life_cues(hometown_profile: Dictionary, place_name: String) -> Array:
	var cues: Array = []
	for item in hometown_profile.get("localCulture", []):
		cues.append(str(item))
	for dialect in hometown_profile.get("dialectHints", []):
		cues.append("方言气息：" + str(dialect))
	if place_name.contains("湖"):
		cues.append("真实感来自清晨水雾、栏杆、堤岸、远山和潮湿空气")
	if place_name.contains("街"):
		cues.append("真实感来自店招、路边摊、行人尺度、电线杆和白天街景")
	if place_name.contains("小学") or place_name.contains("学校"):
		cues.append("真实感来自校门、操场边缘、放学后的人流和树影")
	return _unique_strings(cues)


static func _collect_memory_resonance(past_self_profile: Dictionary, place_name: String) -> Array:
	var results: Array = []
	for item in past_self_profile.get("latent_place_affinities", []):
		var name := str(item.get("name", ""))
		if name != "" and (place_name.contains(name) or name.contains(place_name) or item.get("score", 0.0) >= 0.5):
			results.append(name)
	for item in past_self_profile.get("scene_attention", []):
		results.append(str(item.get("name", "")))
	return _unique_strings(results)


static func _build_scene_summary(bundle: Dictionary) -> String:
	var segments: PackedStringArray = []
	if not bundle.get("local_facts", []).is_empty():
		segments.append("场景背景里有" + "；".join(bundle.get("local_facts", []).slice(0, 3)))
	if not bundle.get("local_visual_cues", []).is_empty():
		segments.append("画面可带" + "、".join(bundle.get("local_visual_cues", []).slice(0, 4)))
	if not bundle.get("life_cues", []).is_empty():
		segments.append("日常气息来自" + "；".join(bundle.get("life_cues", []).slice(0, 3)))
	if not bundle.get("remote_text_snippets", []).is_empty():
		segments.append("真实资料提示" + "；".join(bundle.get("remote_text_snippets", []).slice(0, 2)))
	if not bundle.get("memory_resonance", []).is_empty():
		segments.append("过去的我会更容易注意" + "、".join(bundle.get("memory_resonance", []).slice(0, 4)))
	return " ".join(segments)


static func _photo_titles(items: Array) -> PackedStringArray:
	var titles: PackedStringArray = []
	for item in items:
		if item is Dictionary:
			titles.append(str(item.get("title", "")))
	return titles


static func _unique_strings(items: Array) -> Array:
	var results: Array = []
	for item in items:
		var value := str(item).strip_edges()
		if value != "" and not results.has(value):
			results.append(value)
	return results
