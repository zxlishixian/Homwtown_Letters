## 真实场景检索层
## 在图像生成前聚合地点的真实资料、生活线索和照片参考，再整理成结构化场景证据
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
		"evidence_sources": [],
		"scene_summary": "",
	}

	var remote_summary := await _fetch_wikipedia_summary(place_name)
	if remote_summary != "":
		bundle["remote_text_snippets"].append(remote_summary)
		bundle["evidence_sources"].append("wikipedia_summary")

	var remote_photos := await _fetch_commons_photo_refs(place_name)
	if not remote_photos.is_empty():
		bundle["remote_photo_refs"] = remote_photos
		bundle["evidence_sources"].append("wikimedia_commons")

	bundle["scene_summary"] = _build_scene_summary(bundle)
	return bundle


static func bundle_to_prompt_context(bundle: Dictionary) -> String:
	return (
		"- 本地资料：%s\n" % "；".join(bundle.get("local_facts", []))
		+ "- 视觉线索：%s\n" % "、".join(bundle.get("local_visual_cues", []))
		+ "- 生活气息：%s\n" % "、".join(bundle.get("life_cues", []))
		+ "- 与过去的我产生共振的长期偏好：%s\n" % "、".join(bundle.get("memory_resonance", []))
		+ "- 检索到的文字资料摘要：%s\n" % "；".join(bundle.get("remote_text_snippets", []))
		+ "- 检索到的真实照片线索：%s\n" % "、".join(_photo_titles(bundle.get("remote_photo_refs", [])))
		+ "- 证据整合后的场景摘要：%s" % str(bundle.get("scene_summary", ""))
	)


static func _collect_local_facts(hometown_input: Dictionary, hometown_profile: Dictionary, place_name: String) -> Array:
	var facts: Array = []
	var hometown_name := str(hometown_profile.get("hometownName", "故乡"))
	facts.append("%s属于%s的日常生活场景" % [place_name, hometown_name])
	for place in hometown_profile.get("placesForDailyScenes", []):
		if str(place.get("name", "")) == place_name:
			facts.append(str(place.get("description", "")))
			break
	for landmark in hometown_profile.get("landmarks", []):
		if place_name.contains(str(landmark)) or str(landmark).contains(place_name):
			facts.append("地点与地标“%s”有关" % str(landmark))
	var resolved := HometownResolver.resolve(hometown_input)
	facts.append("地理气质：" + str(resolved.get("geographicIdentity", "")))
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
		segments.append("本地事实：" + "；".join(bundle.get("local_facts", []).slice(0, 3)))
	if not bundle.get("local_visual_cues", []).is_empty():
		segments.append("视觉特征：" + "、".join(bundle.get("local_visual_cues", []).slice(0, 4)))
	if not bundle.get("life_cues", []).is_empty():
		segments.append("生活线索：" + "；".join(bundle.get("life_cues", []).slice(0, 3)))
	if not bundle.get("remote_text_snippets", []).is_empty():
		segments.append("检索摘要：" + "；".join(bundle.get("remote_text_snippets", []).slice(0, 2)))
	if not bundle.get("memory_resonance", []).is_empty():
		segments.append("与过去的我产生共振的细节：" + "、".join(bundle.get("memory_resonance", []).slice(0, 4)))
	return " ".join(segments)


static func _fetch_wikipedia_summary(place_name: String) -> String:
	var url := "https://zh.wikipedia.org/api/rest_v1/page/summary/%s" % place_name.uri_encode()
	var result := await _http_get_json(url)
	if not result.get("ok", false):
		return ""
	var data: Dictionary = result.get("data", {})
	return str(data.get("extract", "")).strip_edges().left(180)


static func _fetch_commons_photo_refs(place_name: String) -> Array:
	var url := "https://commons.wikimedia.org/w/api.php?action=query&generator=search&gsrsearch=%s&gsrnamespace=6&prop=imageinfo&iiprop=url&iiurlwidth=600&format=json&origin=*" % place_name.uri_encode()
	var result := await _http_get_json(url)
	if not result.get("ok", false):
		return []
	var data: Dictionary = result.get("data", {})
	var query: Dictionary = data.get("query", {})
	var pages: Dictionary = query.get("pages", {})
	var refs: Array = []
	for key in pages:
		var page: Dictionary = pages[key]
		var title := str(page.get("title", ""))
		var imageinfo: Array = page.get("imageinfo", [])
		var url_value := ""
		if not imageinfo.is_empty() and imageinfo[0] is Dictionary:
			url_value = str(imageinfo[0].get("thumburl", imageinfo[0].get("url", "")))
		refs.append({"title": title, "url": url_value})
		if refs.size() >= 4:
			break
	return refs


static func _http_get_json(url: String) -> Dictionary:
	var tree := Engine.get_main_loop() as SceneTree
	if not tree:
		return {"ok": false, "error": "无法获取 SceneTree"}

	var http := HTTPRequest.new()
	http.timeout = 8
	tree.root.add_child(http)
	var err := http.request(url)
	if err != OK:
		http.queue_free()
		return {"ok": false, "error": "HTTP 请求失败"}

	var response: Array = await http.request_completed
	http.queue_free()

	var status_code: int = response[1]
	var body: PackedByteArray = response[3]
	if status_code < 200 or status_code >= 300:
		return {"ok": false, "error": "HTTP %d" % status_code}

	var text := body.get_string_from_utf8()
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return {"ok": false, "error": "JSON 解析失败"}
	return {"ok": true, "data": json.data}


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
