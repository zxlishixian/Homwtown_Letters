## API 客户端应用编排层
## Phase 1 之后：
## - ApiClient 负责前端输入、调用后端、以及 backend 不可用时的本地 fallback；
## - world model / profile model / generation_context 的主状态源在后端；
## - 直接调用 LLM/Image API 仍保留，但 retrieval / fusion 主导权已迁移到 backend。
extends Node

signal request_completed(action: String, result: Dictionary)
signal request_failed(action: String, error: String)
signal memory_analysis_completed(memory_id: String, status: String, message: String)


# ─── 工具函数 ───

func _has_text_api() -> bool:
	var s := SettingsManager.get_text_settings()
	return s.get("apiKey", "") != ""

func _has_image_api() -> bool:
	var s := SettingsManager.get_image_settings()
	return s.get("apiKey", "") != ""


func _has_backend() -> bool:
	return BackendApiService.is_enabled()

func _pick(items: Array, index: int):
	if items.size() == 0:
		return null
	return items[index % items.size()]


# ─── 游戏初始化 ───

func init_game(hometown_input: Dictionary, hometown_profile: Dictionary) -> Dictionary:
	GameState.initialize_game(hometown_input, hometown_profile)
	if _has_backend():
		_begin_hometown_bootstrap(hometown_input, hometown_profile)
	return {"ok": true, "data": GameState.to_save_dict()}


# ─── 推进一天（核心：LLM 生成或本地回退）───

func next_day(action_id: String = "") -> Dictionary:
	# 查找行动
	var action: Dictionary = {}
	for choice in SeedData.DEFAULT_DAILY_CHOICES:
		if choice.id == action_id:
			action = choice
			break

	GameState.current_day += 1
	var day_index: int = GameState.current_day
	var profile: Dictionary = GameState.hometown_profile
	var letter_context: Array = GameState.letters
	var pending_intent: Dictionary = GameState.pending_intent
	GameState.refresh_past_self_profile()
	var past_self_profile: Dictionary = GameState.past_self_profile
	# fallback only：backend 可用且后续返回权威 profile 时，这里不会成为最终主导来源。
	var image_memory_refs := _recent_image_memory_references()

	# ── 生成每日场景 ──
	var daily: Dictionary = {}
	if _has_text_api():
		var prompt := PromptBuilder.daily_scene_prompt(profile, day_index, action, letter_context, past_self_profile, pending_intent)
		var llm_result := await LlmService.chat_completion(SettingsManager.get_text_settings(), prompt)
		if llm_result.get("ok", false):
			daily = LlmService.parse_json_content(llm_result.get("content", ""))

	# 如果 LLM 失败或未配置，使用本地回退
	if daily.is_empty():
		daily = _fallback_daily(profile, day_index, action, past_self_profile)
	_apply_pending_intent_to_daily(daily, pending_intent)

	daily["dayIndex"] = day_index
	daily["playerAction"] = action
	daily["postcardId"] = "postcard-%d-%d" % [day_index, int(Time.get_unix_time_from_system())]
	daily["timestamp"] = Time.get_datetime_string_from_system()

	# ── 生成明信片文案 ──
	var postcard_text: Dictionary = {}
	var generation_context: Dictionary = {}
	var retrieval_bundle: Dictionary = {}
	# 主路径：优先向 backend 请求 generation_context。
	# 只有 backend 不可用或请求失败时，才回退到本地 retrieval bundle。
	if _has_backend():
		var pending_world_events: Array = GameState.pending_world_events()
		var backend_generation := await BackendApiService.generation_context(
			str(daily.get("currentPlace", "")),
			day_index,
			GameState.hometown_input,
			profile,
			daily,
			letter_context,
			past_self_profile,
			image_memory_refs,
			_recent_memory_analysis_for_backend(),
			GameState.pending_intent,
			GameState.letter_signals,
			pending_world_events,
			action,
		)
		if backend_generation.get("ok", false):
			var generation_data: Dictionary = backend_generation.get("data", {})
			generation_context = generation_data.get("generation_context", {})
			var authoritative_profile: Dictionary = generation_data.get("past_self_profile", {})
			if not authoritative_profile.is_empty():
				GameState.apply_authoritative_profile(authoritative_profile)
				past_self_profile = GameState.past_self_profile
			retrieval_bundle = PromptBuilder._generation_context_to_retrieval_bundle(generation_context)
			GameState.mark_world_events_synced(_world_event_ids(pending_world_events))
	if retrieval_bundle.is_empty():
		# fallback 路径：保留旧 retrieval 链，确保 backend 不可用时游戏仍可运行。
		retrieval_bundle = await _get_retrieval_bundle(
			str(daily.get("currentPlace", "")),
			day_index,
			profile,
			past_self_profile,
			image_memory_refs
		)
	if _has_text_api():
		var pc_prompt := ""
		if not generation_context.is_empty():
			pc_prompt = PromptBuilder.postcard_prompt_from_context(
				profile,
				daily,
				letter_context,
				generation_context,
				image_memory_refs,
			)
		else:
			pc_prompt = PromptBuilder.postcard_prompt(
				profile,
				daily.get("currentPlace", ""),
				daily.get("mood", ""),
				daily.get("weather", ""),
				daily.get("timeOfDay", ""),
				daily.get("eventSummary", ""),
				daily.get("imagePrompt", ""),
				letter_context,
				past_self_profile,
				retrieval_bundle,
				image_memory_refs,
			)
		var pc_result := await LlmService.chat_completion(SettingsManager.get_text_settings(), pc_prompt)
		if pc_result.get("ok", false):
			postcard_text = LlmService.parse_json_content(pc_result.get("content", ""))

	if postcard_text.is_empty():
		postcard_text = _fallback_postcard_text(profile, daily, day_index, past_self_profile, retrieval_bundle)
	postcard_text = _sanitize_postcard_text(postcard_text)

	# ── 生成明信片图像 ──
	var image_url := ""
	var image_result: Dictionary = {}
	var image_prompt := ""
	if not generation_context.is_empty():
		image_prompt = PromptBuilder.image_generation_prompt_from_context(
			profile,
			daily,
			postcard_text,
			generation_context,
			image_memory_refs
		)
	else:
		image_prompt = PromptBuilder.image_generation_prompt(
			profile,
			daily,
			postcard_text,
			past_self_profile,
			retrieval_bundle,
			image_memory_refs
		)
	if image_prompt != "":
		image_result = await ImageService.generate_image(SettingsManager.get_image_settings(), image_prompt)
		image_url = str(image_result.get("imageUrl", ""))
		if bool(image_result.get("usedFallback", false)):
			push_warning("Image generation fallback used: %s" % str(image_result.get("error", "unknown error")))

	if image_url == "":
		var normalized_image_settings := ImageService.normalize_image_settings(SettingsManager.get_image_settings())
		image_result = {
			"requestedSize": ImageService.resolve_requested_size(normalized_image_settings),
			"effectiveSize": ImageService.resolve_requested_size(normalized_image_settings),
			"usedSizeFallback": false,
			"usedFallback": true,
			"error": "图像模型没有返回图像地址，已使用横向占位图。",
			"failureReason": "missing_image_url",
			"providerStatusCode": 0,
			"providerErrorMessage": "",
			"providerErrorCode": "",
			"providerErrorType": "",
		}
		image_url = ImageService._fallback_svg(image_prompt if image_prompt != "" else daily.get("currentPlace", "故乡"))

	# ── 缓存图片到本地 user://postcards/ ──
	var postcard_id: String = daily.get("postcardId", "")
	var image_path := ""
	var cached_image_width := 0
	var cached_image_height := 0
	if image_url != "" and not image_url.begins_with("data:image/svg"):
		image_path = await _cache_image(image_url, postcard_id)
		var cached_dimensions := _inspect_cached_image(image_path)
		cached_image_width = int(cached_dimensions.get("width", 0))
		cached_image_height = int(cached_dimensions.get("height", 0))

	# ── 组装明信片 ──
	var postcard := {
		"id": daily.get("postcardId", ""),
		"date": Time.get_datetime_string_from_system(),
		"title": postcard_text.get("title", ""),
		"body": postcard_text.get("body", ""),
		"text_content": postcard_text.get("body", ""),
		"place": daily.get("currentPlace", ""),
		"location": daily.get("currentPlace", ""),
		"mood": daily.get("mood", ""),
		"timeOfDay": daily.get("timeOfDay", ""),
		"weather": daily.get("weather", ""),
		"tags": postcard_text.get("tags", [daily.get("currentPlace", ""), daily.get("mood", "")]),
		"imagePrompt": image_prompt,
		"imageUrl": image_url,
		"image_url": image_url,
		"imagePath": image_path,
		"image_path": image_path,
		"requested_image_size": str(image_result.get("requestedSize", "")),
		"effective_image_size": str(image_result.get("effectiveSize", "")),
		"used_size_fallback": bool(image_result.get("usedSizeFallback", false)),
		"size_fallback_reason": str(image_result.get("sizeFallbackReason", "")),
		"used_image_fallback": bool(image_result.get("usedFallback", false)),
		"image_generation_error": str(image_result.get("error", "")),
		"image_failure_reason": str(image_result.get("failureReason", "")),
		"image_provider_status_code": int(image_result.get("providerStatusCode", 0)),
		"image_provider_error_message": str(image_result.get("providerErrorMessage", "")),
		"image_provider_error_code": str(image_result.get("providerErrorCode", "")),
		"image_provider_error_type": str(image_result.get("providerErrorType", "")),
		"cached_image_width": cached_image_width,
		"cached_image_height": cached_image_height,
		"createdAt": Time.get_datetime_string_from_system(),
		"source": "generated",
		"retrievalSummary": retrieval_bundle.get("scene_summary", ""),
	}

	# ── 更新 GameState ──
	GameState.latest_daily = daily
	GameState.add_postcard(postcard, true)
	_resolve_pending_intent_if_consumed(daily, pending_intent)
	GameState._update_preferences(action)
	GameState._unlock_places_for_day(action)
	SaveManager.save_game()
	GameState.day_advanced.emit(day_index)
	GameState.state_changed.emit()

	request_completed.emit("next_day", {"daily_state": daily, "postcard": postcard, "image_result": image_result})
	return {"ok": true, "data": {"daily_state": daily, "postcard": postcard, "image_result": image_result}}


func save_letter(entry: Dictionary) -> Dictionary:
	var letter := {
		"id": "letter-%d" % int(Time.get_unix_time_from_system()),
		"text": str(entry.get("text", "")).strip_edges(),
		"recommended_place": str(entry.get("recommended_place", "")).strip_edges(),
		"mood": str(entry.get("mood", "")).strip_edges(),
		"suggestion": str(entry.get("suggestion", "")).strip_edges(),
		"timestamp": Time.get_datetime_string_from_system(),
	}
	GameState.add_letter(letter)
	var pending := _extract_pending_intent_from_letter(letter)
	if not pending.is_empty():
		GameState.set_pending_intent(pending)
	var letter_event := _build_letter_world_event(letter, pending)
	if not letter_event.is_empty():
		GameState.add_world_event(letter_event)
	if bool(pending.get("is_new_place", false)):
		var unknown_event := _build_unknown_place_world_event(letter, pending)
		if not unknown_event.is_empty():
			GameState.add_world_event(unknown_event)
	var letter_signal := _extract_letter_signal_from_letter(letter, pending)
	if not letter_signal.is_empty():
		GameState.add_letter_signal(letter_signal)
		GameState.add_pending_search_queries(_build_pending_search_queries(letter_signal))
		await _apply_letter_signal_to_world(letter, letter_signal)
	return {"ok": true, "data": letter}


func _extract_pending_intent_from_letter(letter: Dictionary) -> Dictionary:
	var text := str(letter.get("text", "")).strip_edges()
	var recommended_place := str(letter.get("recommended_place", "")).strip_edges()
	var target := _canonical_place_name(recommended_place)
	var is_new_place := false
	if target == "":
		var matched := _match_place_from_text(text)
		target = str(matched.get("target", "")).strip_edges()
		is_new_place = bool(matched.get("is_new_place", false))
	if target == "":
		return {}
	return {
		"type": "visit_place",
		"target": target,
		"time_hint": "next_day",
		"source_letter_id": str(letter.get("id", "")),
		"status": "pending",
		"is_new_place": is_new_place,
	}


func _extract_letter_signal_from_letter(letter: Dictionary, pending_intent: Dictionary = {}) -> Dictionary:
	var text := str(letter.get("text", "")).strip_edges()
	var target := str(pending_intent.get("target", "")).strip_edges()
	var is_new_place := bool(pending_intent.get("is_new_place", false))
	if target == "":
		var matched := _match_place_from_text(text)
		target = str(matched.get("target", "")).strip_edges()
		is_new_place = bool(matched.get("is_new_place", false))
	if target == "":
		return {}
	var keywords := _extract_letter_keywords(text, target)
	return {
		"type": "place_signal",
		"places": [target],
		"keywords": keywords,
		"priority": "high",
		"source_letter_id": str(letter.get("id", "")),
		"status": "active",
		"is_new_place": is_new_place,
	}


func _match_place_from_text(text: String) -> Dictionary:
	if text == "":
		return {}
	var canonical_target := _canonical_place_name(text)
	if canonical_target != "":
		return {"target": canonical_target, "is_new_place": false}
	var candidates: PackedStringArray = []
	for item in GameState.hometown_profile.get("placesForDailyScenes", []):
		if item is Dictionary:
			var name := str(item.get("name", "")).strip_edges()
			if name != "":
				candidates.append(name)
	for landmark in GameState.hometown_profile.get("landmarks", []):
		var landmark_name := str(landmark).strip_edges()
		if landmark_name != "" and not candidates.has(landmark_name):
			candidates.append(landmark_name)
	for name in candidates:
		if text.find(name) != -1:
			return {"target": name, "is_new_place": false}
	var extracted_target := _extract_new_place_candidate(text)
	if extracted_target != "":
		return {"target": extracted_target, "is_new_place": true}
	return {}


func _canonical_place_name(text: String) -> String:
	var normalized := text.strip_edges()
	if normalized == "":
		return ""
	var alias_map := {
		"东江吊桥": "东江吊桥",
		"吊桥": "东江吊桥",
		"东江湖大坝": "东江湖大坝",
		"大坝": "东江湖大坝",
		"兴宁完小校门口": "兴宁完小校门口",
		"兴宁完小": "兴宁完小",
		"校门": "兴宁完小校门口",
		"学校门口": "兴宁完小校门口",
		"兴隆街": "兴隆街",
		"寒溪小潭": "寒溪小潭",
		"小潭": "寒溪小潭",
		"寒溪": "寒溪小潭",
	}
	for alias in alias_map.keys():
		if normalized.find(alias) != -1:
			return str(alias_map[alias])
	for item in GameState.hometown_profile.get("placesForDailyScenes", []):
		if item is Dictionary:
			var name := str(item.get("name", "")).strip_edges()
			if name != "" and normalized.find(name) != -1:
				return name
	for landmark in GameState.hometown_profile.get("landmarks", []):
		var landmark_name := str(landmark).strip_edges()
		if landmark_name != "" and normalized.find(landmark_name) != -1:
			return landmark_name
	return ""


func _extract_new_place_candidate(text: String) -> String:
	var normalized := text.strip_edges()
	if normalized == "":
		return ""
	var patterns := [
		["去", "看看"],
		["去", "吧"],
		["去", "走走"],
		["去", "逛逛"],
		["想去", "看看"],
		["想去", "走走"],
		["想去", "逛逛"],
		["想去", "吧"],
		["去", ""],
		["想去", ""],
	]
	for pattern in patterns:
		var start_token: String = str(pattern[0])
		var end_token: String = str(pattern[1])
		var start: int = normalized.find(start_token)
		if start == -1:
			continue
		var from_index: int = start + start_token.length()
		var candidate: String = _trim_punctuation(normalized.substr(from_index, normalized.length() - from_index))
		if end_token != "":
			var end: int = candidate.find(end_token)
			if end != -1:
				candidate = candidate.substr(0, end)
		candidate = _trim_punctuation(candidate)
		candidate = _normalize_new_place_phrase(candidate)
		if candidate != "":
			return candidate
	return ""


func _normalize_new_place_phrase(text: String) -> String:
	var candidate := _trim_punctuation(text)
	if candidate == "":
		return ""
	var noise_tokens := ["明天", "今天", "那个", "那座", "那条", "一个", "一下", "看看", "走走", "逛逛", "吧", "想", "去"]
	for token in noise_tokens:
		candidate = candidate.replace(token, "")
	candidate = _trim_punctuation(candidate)
	if candidate == "":
		return ""
	var suffix_hints := ["吊桥", "大坝", "校门", "小潭", "老街", "桥", "湖", "巷", "街", "路"]
	var has_hint := false
	for hint in suffix_hints:
		if candidate.find(hint) != -1:
			has_hint = true
			break
	if not has_hint:
		return ""
	if candidate.length() > 14:
		candidate = _trim_punctuation(candidate.substr(0, 14))
	return candidate


func _trim_punctuation(text: String) -> String:
	var result := text.strip_edges()
	var punctuations := ["，", "。", "！", "？", "、", ",", ".", "!", "?", "；", ";", "：", ":"]
	var changed := true
	while changed and result != "":
		changed = false
		for token in punctuations:
			if result.begins_with(token):
				result = result.substr(token.length()).strip_edges()
				changed = true
			if result.ends_with(token):
				result = result.left(result.length() - token.length()).strip_edges()
				changed = true
	return result


func _extract_letter_keywords(text: String, target: String) -> Array:
	var keywords: Array = []
	var keyword_map := {
		"吊桥": ["吊桥", "桥边", "湖风"],
		"大坝": ["大坝", "护栏", "水面反光"],
		"校门": ["校门", "放学", "街道"],
		"兴隆街": ["小店", "招牌", "摊位"],
		"小潭": ["小潭", "小路", "水凉", "树影"],
	}
	for key in keyword_map.keys():
		if target.find(key) != -1 or text.find(key) != -1:
			for item in keyword_map[key]:
				if not keywords.has(item):
					keywords.append(item)
	for token in ["桥边", "湖风", "小店", "招牌", "摊位", "校门", "放学", "小潭", "小路", "树影", "水凉", "护栏", "水面反光"]:
		if text.find(token) != -1 and not keywords.has(token):
			keywords.append(token)
	return keywords


func _build_pending_search_queries(letter_signal: Dictionary) -> Array:
	var result: Array = []
	if letter_signal.is_empty():
		return result
	var places: Array = letter_signal.get("places", [])
	var target := str(places[0]).strip_edges() if not places.is_empty() else ""
	if target == "":
		return result
	var keywords: Array = letter_signal.get("keywords", [])
	var first_keyword := str(keywords[0]).strip_edges() if not keywords.is_empty() else ""
	var query_candidates := [
		"%s 资兴" % target,
		"资兴 %s" % target,
		"%s 风景" % target,
	]
	if first_keyword != "":
		query_candidates.append("%s %s" % [target, first_keyword])
	for query in query_candidates:
		var clean := str(query).strip_edges()
		if clean != "" and not result.has(clean):
			result.append(clean)
	return result


func _build_letter_world_event(letter: Dictionary, pending_intent: Dictionary) -> Dictionary:
	if letter.is_empty():
		return {}
	return {
		"id": "event-letter-%s" % str(letter.get("id", "")),
		"type": "letter_intent_event",
		"payload": {
			"letter_id": str(letter.get("id", "")),
			"text": str(letter.get("text", "")).strip_edges(),
			"target": str(pending_intent.get("target", "")).strip_edges(),
			"is_new_place": bool(pending_intent.get("is_new_place", false)),
		},
		"priority": "high",
		"status": "pending",
	}


func _build_unknown_place_world_event(letter: Dictionary, pending_intent: Dictionary) -> Dictionary:
	var target := str(pending_intent.get("target", "")).strip_edges()
	if target == "":
		return {}
	return {
		"id": "event-unknown-%s" % str(letter.get("id", "")),
		"type": "unknown_place_event",
		"payload": {
			"letter_id": str(letter.get("id", "")),
			"text": str(letter.get("text", "")).strip_edges(),
			"target": target,
		},
		"priority": "high",
		"status": "pending",
	}


func _world_event_ids(events: Array) -> Array:
	var ids: Array = []
	for event_data in events:
		if not (event_data is Dictionary):
			continue
		var event_id := str(event_data.get("id", "")).strip_edges()
		if event_id != "":
			ids.append(event_id)
	return ids


func _apply_letter_signal_to_world(letter: Dictionary, letter_signal: Dictionary) -> void:
	if letter_signal.is_empty():
		return
	var places: Array = letter_signal.get("places", [])
	if places.is_empty():
		return
	var target := str(places[0]).strip_edges()
	if target == "":
		return
	var keywords: Array = letter_signal.get("keywords", [])
	var signal_memory_seed := {
		"id": "letter-memory-%d" % int(Time.get_unix_time_from_system()),
		"text": str(letter.get("text", "")).strip_edges(),
		"tags": ["letter_signal", "intent", "place_signal"],
		"keywords": keywords,
		"location_hint": target,
		"emotion_hint": str(letter.get("mood", "")).strip_edges(),
		"timestamp": Time.get_datetime_string_from_system(),
		"day_recorded": GameState.current_day,
		"source_kind": "player_letter_signal",
		"analysis_status": "pending_analysis",
		"pending_analysis": true,
		"fingerprint": "letter-signal|%s|%s" % [str(letter.get("id", "")), target],
	}
	var signal_memory := MemoryStore.normalize_memory_input(signal_memory_seed, GameState.current_day, GameState.hometown_profile)
	signal_memory["source_letter_id"] = str(letter.get("id", ""))
	signal_memory["analysis_status"] = "pending_analysis"
	signal_memory["pending_analysis"] = true
	GameState.add_memory(signal_memory, not _has_backend())
	if _has_backend():
		var backend_result := await BackendApiService.submit_memory(
			signal_memory,
			GameState.hometown_profile,
			GameState.past_self_profile,
			GameState.current_day,
		)
		if backend_result.get("ok", false):
			var data: Dictionary = backend_result.get("data", {})
			var analysis: Dictionary = data.get("analysis", {})
			var profile: Dictionary = data.get("profile", {})
			GameState.apply_memory_analysis(
				str(signal_memory.get("id", "")),
				analysis,
				"analysis_complete",
				profile,
				false
			)
		else:
			GameState.update_memory_analysis(str(signal_memory.get("id", "")), {}, "analysis_failed")


func _apply_pending_intent_to_daily(daily: Dictionary, pending_intent: Dictionary) -> void:
	if pending_intent.is_empty():
		return
	if str(pending_intent.get("status", "")) != "pending":
		return
	if str(pending_intent.get("type", "")) != "visit_place":
		return
	var target := str(pending_intent.get("target", "")).strip_edges()
	if target == "":
		return
	daily["currentPlace"] = target
	var summary := str(daily.get("eventSummary", "")).strip_edges()
	if summary == "" or summary.find(target) == -1:
		daily["eventSummary"] = "我真的去了%s看了看。" % target


func _resolve_pending_intent_if_consumed(daily: Dictionary, pending_intent: Dictionary) -> void:
	if pending_intent.is_empty():
		return
	if str(pending_intent.get("status", "")) != "pending":
		return
	if str(pending_intent.get("type", "")) != "visit_place":
		return
	var target := str(pending_intent.get("target", "")).strip_edges()
	if target == "":
		return
	if str(daily.get("currentPlace", "")) == target:
		GameState.clear_pending_intent()


func save_memory(entry: Dictionary) -> Dictionary:
	var current_profile: Dictionary = GameState.past_self_profile
	if current_profile.is_empty() and not GameState.memories.is_empty() and not _has_backend():
		GameState.refresh_past_self_profile()
		current_profile = GameState.past_self_profile

	var fingerprint := _memory_fingerprint(entry)
	if GameState.has_recent_memory_fingerprint(fingerprint):
		return {"ok": false, "error": "这段记忆刚刚已经收下了。"}

	var memory_seed := {
		"id": "memory-%d" % int(Time.get_unix_time_from_system()),
		"text": str(entry.get("text", "")).strip_edges(),
		"tags": entry.get("tags", []),
		"keywords": entry.get("keywords", []),
		"optional_image": str(entry.get("optional_image", "")).strip_edges(),
		"image_memory": str(entry.get("image_memory", entry.get("optional_image", ""))).strip_edges(),
		"optional_video": str(entry.get("optional_video", "")).strip_edges(),
		"optional_audio": str(entry.get("optional_audio", "")).strip_edges(),
		"location_hint": str(entry.get("location_hint", entry.get("location", ""))).strip_edges(),
		"emotion_hint": str(entry.get("emotion_hint", entry.get("emotion", ""))).strip_edges(),
		"timestamp": Time.get_datetime_string_from_system(),
		"day_recorded": GameState.current_day,
		"analysis_status": "pending_analysis",
		"pending_analysis": true,
		"fingerprint": fingerprint,
	}
	memory_seed["analysis_result"] = {}
	var memory := MemoryStore.normalize_memory_input(memory_seed, GameState.current_day, GameState.hometown_profile)
	memory["analysis_status"] = "pending_analysis"
	memory["pending_analysis"] = true
	GameState.add_world_event({
		"id": "event-memory-%s" % str(memory.get("id", "")),
		"type": "memory_event",
		"payload": {
			"memory_id": str(memory.get("id", "")),
			"text": str(memory.get("text", "")).strip_edges(),
			"location_hint": str(memory.get("location_hint", "")).strip_edges(),
		},
		"priority": "normal",
		"status": "pending",
	})
	GameState.add_memory(memory, not _has_backend())
	_begin_memory_analysis(memory, current_profile)
	return {"ok": true, "data": memory}


func _begin_memory_analysis(memory: Dictionary, current_profile: Dictionary) -> void:
	call_deferred("_run_memory_analysis", memory, current_profile)


func _run_memory_analysis(memory: Dictionary, current_profile: Dictionary) -> void:
	var analysis_result := {}
	var updated_profile := {}
	var backend_authoritative := false
	if _has_backend():
		var backend_result := await BackendApiService.submit_memory(memory, GameState.hometown_profile, current_profile, GameState.current_day)
		if backend_result.get("ok", false):
			analysis_result = backend_result.get("data", {}).get("analysis", {})
			updated_profile = backend_result.get("data", {}).get("profile", {})
			backend_authoritative = true
	if analysis_result.is_empty():
		analysis_result = await MemoryInterpreterLLM.analyze_memory(memory, GameState.hometown_profile, current_profile)
	if analysis_result.is_empty():
		GameState.update_memory_analysis(str(memory.get("id", "")), {}, "analysis_failed")
		memory_analysis_completed.emit(str(memory.get("id", "")), "analysis_failed", "这段记忆先收好了，整理时出了一点小差错。")
		return
	GameState.apply_memory_analysis(
		str(memory.get("id", "")),
		analysis_result,
		"analysis_complete",
		updated_profile,
		not backend_authoritative
	)
	memory_analysis_completed.emit(str(memory.get("id", "")), "analysis_complete", "这段记忆已经慢慢收进记忆册了。")


func _begin_hometown_bootstrap(hometown_input: Dictionary, hometown_profile: Dictionary) -> void:
	call_deferred("_run_hometown_bootstrap", hometown_input, hometown_profile)


func _run_hometown_bootstrap(hometown_input: Dictionary, hometown_profile: Dictionary) -> void:
	await BackendApiService.bootstrap_hometown(hometown_input, hometown_profile)


func _memory_fingerprint(entry: Dictionary) -> String:
	var text: String = str(entry.get("text", "")).strip_edges()
	var tags: Array = entry.get("tags", [])
	var image: String = str(entry.get("optional_image", "")).strip_edges()
	return "%s|%s|%s" % [text, ",".join(tags), image]


func _recent_image_memory_references() -> Array:
	var refs: Array = []
	for memory in GameState.memories:
		var image_path := str(memory.get("image_memory", memory.get("optional_image", ""))).strip_edges()
		if image_path == "":
			continue
		var analysis: Dictionary = memory.get("analysis_result", {})
		refs.append({
			"path": image_path,
			"summary": str(analysis.get("summary", memory.get("text", ""))).strip_edges(),
			"visual_clues": analysis.get("visual_clues", memory.get("visual_elements", [])),
			"place_candidates": analysis.get("place_candidates", []),
		})
		if refs.size() >= 3:
			break
	return refs


func _recent_memory_analysis_for_backend(limit: int = 4) -> Array:
	var items: Array = []
	for memory in GameState.memories:
		var analysis: Dictionary = memory.get("analysis_result", {})
		if analysis.is_empty():
			continue
		items.append(analysis)
		if items.size() >= limit:
			break
	return items


func _get_retrieval_bundle(current_place: String, day_index: int, profile: Dictionary,
		past_self_profile: Dictionary, image_memory_refs: Array) -> Dictionary:
	# 兼容旧链路的 retrieval fallback。
	# 正常情况下，next_day() 应先走 backend generation_context；
	# 这里只在 backend 不可用、失败或显式回退时使用。
	if _has_backend():
		var backend := await BackendApiService.evidence_context(
			current_place,
			day_index,
			GameState.hometown_input,
			profile,
			past_self_profile,
			image_memory_refs,
			_recent_memory_analysis_for_backend()
		)
		if backend.get("ok", false):
			var data: Dictionary = backend.get("data", {})
			var retrieval: Dictionary = data.get("retrieval", {})
			var fusion: Dictionary = data.get("fusion", {})
			return {
				"place_name": current_place,
				"local_facts": _backend_base_facts(retrieval.get("base_profile", {}), current_place),
				"local_visual_cues": _backend_strings(fusion.get("player_shaped_bias", {}).get("sensory", [])),
				"life_cues": [],
				"memory_resonance": _backend_strings(fusion.get("player_shaped_bias", {}).get("recent", [])),
				"remote_text_snippets": _backend_snippets(retrieval.get("current_scene_evidence", [])),
				"remote_photo_refs": retrieval.get("image_evidence", []),
				"evidence_sources": _backend_sources(retrieval.get("current_scene_evidence", [])),
				"scene_summary": _backend_scene_summary(fusion, retrieval),
			}
	return RetrievalLayer.retrieve_place_bundle(
		GameState.hometown_input,
		profile,
		current_place,
		past_self_profile,
		day_index
	)


func _backend_base_facts(base_profile: Dictionary, current_place: String) -> Array:
	var facts: Array = []
	var hometown_name := str(base_profile.get("hometown_name", "")).strip_edges()
	if hometown_name != "":
		facts.append("%s在%s的日常里" % [current_place, hometown_name])
	var province := str(base_profile.get("province", "")).strip_edges()
	var city := str(base_profile.get("city", "")).strip_edges()
	var county := str(base_profile.get("county", "")).strip_edges()
	var geo := " ".join([province, city, county]).strip_edges()
	if geo != "":
		facts.append("位置在%s" % geo)
	return facts


func _backend_strings(items: Variant) -> Array:
	var result: Array = []
	if items is Array:
		for item in items:
			if item is Dictionary:
				var name := str(item.get("name", "")).strip_edges()
				if name != "":
					result.append(name)
			else:
				var text := str(item).strip_edges()
				if text != "":
					result.append(text)
	return result


func _backend_snippets(items: Variant) -> Array:
	var result: Array = []
	if items is Array:
		for item in items:
			if item is Dictionary:
				var text := str(item.get("snippet", item.get("title", ""))).strip_edges()
				if text != "":
					result.append(text)
	return result


func _backend_sources(items: Variant) -> Array:
	var result: Array = []
	if items is Array:
		for item in items:
			if item is Dictionary:
				var text := str(item.get("source_hint", "")).strip_edges()
				if text != "" and not result.has(text):
					result.append(text)
	return result


func _backend_scene_summary(fusion: Dictionary, retrieval: Dictionary) -> String:
	var prompt_context: Dictionary = fusion.get("prompt_context", {})
	var current_scene: Array = retrieval.get("current_scene_evidence", [])
	var snippets := _backend_snippets(current_scene)
	return "证据更像%s；最近记忆在写%s；长期画像决定语气是%s。" % [
		"、".join(snippets.slice(0, mini(snippets.size(), 2))),
		"、".join(_backend_strings(prompt_context.get("memory_decides_what", []))),
		str(prompt_context.get("profile_decides_how", "")),
	]


# ─── 解析家乡上下文（纯本地） ───

func resolve_hometown(input: Dictionary) -> Dictionary:
	var context := HometownResolver.resolve(input)
	return {"ok": true, "data": context}


# ─── 生成家乡档案（LLM 或回退） ───

func generate_profile(input: Dictionary, context: Dictionary) -> Dictionary:
	if _has_text_api():
		var prompt := PromptBuilder.hometown_profile_prompt(input, context)
		var llm_result := await LlmService.chat_completion(SettingsManager.get_text_settings(), prompt)
		if llm_result.get("ok", false):
			var parsed := LlmService.parse_json_content(llm_result.get("content", ""))
			if not parsed.is_empty() and parsed.has("hometownName"):
				return {"ok": true, "data": parsed}

	# 回退：基于 context 构建默认档案
	var fallback := _build_fallback_profile(input, context)
	return {"ok": true, "data": fallback}


# ─── 设置读写（使用 SettingsManager 本地存储） ───

func get_settings() -> Dictionary:
	return {"ok": true, "data": SettingsManager.get_all()}

func save_settings(settings: Dictionary) -> Dictionary:
	SettingsManager.save_all(settings)
	return {"ok": true, "data": SettingsManager.get_all()}

func _default_settings() -> Dictionary:
	return SettingsManager.get_all()


# ─── 测试连通性 ───

func test_text_model() -> Dictionary:
	return await LlmService.test_connection(SettingsManager.get_text_settings())

func test_image_model() -> Dictionary:
	return await ImageService.test_connection(SettingsManager.get_image_settings())


# ─── 本地回退逻辑 ───

func _fallback_daily(profile: Dictionary, day_index: int, action: Dictionary, past_self_profile: Dictionary = {}) -> Dictionary:
	var places: Array = profile.get("placesForDailyScenes", [])
	var place = _pick_biased_place(places, day_index - 1, past_self_profile)
	var place_name: String = place.get("name", "故乡") if place is Dictionary else "故乡"

	var culture_items: Array = profile.get("localCulture", [])
	var dialect_hints: Array = profile.get("dialectHints", [])
	var cultural_snippet := ""
	if culture_items.size() > 0:
		cultural_snippet = culture_items[(day_index - 1) % culture_items.size()]

	return {
		"weather": _pick(SeedData.WEATHERS, day_index + 1),
		"season": _pick(SeedData.SEASONS, day_index + 2),
		"timeOfDay": _pick_biased_value(SeedData.TIMES_OF_DAY, day_index + 3, past_self_profile.get("time_biases", [])),
		"currentPlace": place_name,
		"mood": _pick_biased_value(SeedData.MOODS, day_index + 4, past_self_profile.get("emotional_tones", [])),
		"eventSummary": _pick(SeedData.DAILY_EVENT_SEEDS, day_index + 1),
		"culturalSnippet": cultural_snippet,
		"imagePrompt": "%s，bright summer daytime，small town in southern China，lake side，pixel art 2D RPG，light and fresh atmosphere，daily life scene，soft sunlight，gentle breeze，轻微俯视角，环境优先，带湖边护栏、小船、南方绿植、小卖部冰柜、电线杆电线，人物自然走动或坐着，避免夜晚怀旧风" % place_name,
	}


func _fallback_postcard_text(profile: Dictionary, daily: Dictionary, day_index: int,
		past_self_profile: Dictionary = {}, retrieval_bundle: Dictionary = {}) -> Dictionary:
	var place: String = daily.get("currentPlace", "故乡")
	var idx := day_index - 1
	var scene_attention: Array = past_self_profile.get("scene_attention", [])
	var attention_hint := ""
	if not scene_attention.is_empty():
		attention_hint = str(scene_attention[0].get("name", ""))
	var sensory_hint := _first_profile_name(past_self_profile.get("sensory_biases", []))
	var tone_hint := _first_profile_name(past_self_profile.get("emotional_tones", []))
	var disposition_hint := _first_profile_name(past_self_profile.get("narrative_disposition", []))
	var body := _fallback_past_self_body(
		_pick(SeedData.POSTCARD_BODY_SEEDS, idx),
		place,
		attention_hint,
		sensory_hint,
		tone_hint,
		disposition_hint
	)
	return {
		"title": _pick(SeedData.POSTCARD_THEME_SEEDS, idx),
		"body": body,
		"tags": [place, daily.get("mood", ""), daily.get("timeOfDay", "")],
		"imagePrompt": PromptBuilder.image_generation_prompt(
			profile,
			daily,
			{"title": "", "body": "", "tags": []},
			past_self_profile,
			retrieval_bundle,
			_recent_image_memory_references()
		),
	}


func _fallback_past_self_body(seed: String, place: String, attention_hint: String, sensory_hint: String,
		tone_hint: String, disposition_hint: String) -> String:
	var lines: PackedStringArray = []
	var opening := str(seed).strip_edges()
	if opening != "":
		lines.append(opening)
	if attention_hint != "":
		lines.append("我一直看着%s。" % attention_hint)
	elif place != "":
		lines.append("我在%s多站了一会儿。" % place)
	if sensory_hint != "":
		lines.append("%s好像一直在旁边。" % sensory_hint)
	elif tone_hint != "":
		lines.append("我心里有一点%s。" % tone_hint)
	if disposition_hint != "":
		lines.append("我没有说太多。")
	return "\n".join(lines.slice(0, mini(lines.size(), 4)))


func _first_profile_name(items: Array) -> String:
	if items.is_empty():
		return ""
	var item = items[0]
	if item is Dictionary:
		return str(item.get("name", "")).strip_edges()
	return str(item).strip_edges()


func _sanitize_postcard_text(postcard_text: Dictionary) -> Dictionary:
	var clean := postcard_text.duplicate(true)
	clean["title"] = PostcardTextSanitizer.clean_title(str(clean.get("title", "")))
	clean["body"] = PostcardTextSanitizer.clean_body(str(clean.get("body", "")))
	var tags = clean.get("tags", [])
	clean["tags"] = PostcardTextSanitizer.clean_tags(tags)
	if str(clean.get("body", "")).strip_edges() == "":
		clean["body"] = "我在这里站了一会儿。\n风从旁边过去。\n今天也还不错。"
	return clean


func _pick_biased_place(places: Array, index: int, past_self_profile: Dictionary):
	if places.is_empty():
		return null
	var affinities: Array = past_self_profile.get("latent_place_affinities", [])
	if not affinities.is_empty():
		for affinity in affinities:
			var name := str(affinity.get("name", ""))
			for place in places:
				if str(place.get("name", "")).contains(name):
					return place
	@warning_ignore("unsafe_property_access")
	return places[index % places.size()]


func _pick_biased_value(options: Array, index: int, weighted_items: Array):
	if options.is_empty():
		return ""
	if not weighted_items.is_empty():
		var hint := str(weighted_items[0].get("name", ""))
		for option in options:
			if str(option).contains(hint) or hint.contains(str(option)):
				return option
	return _pick(options, index)


func _build_fallback_profile(input: Dictionary, context: Dictionary) -> Dictionary:
	var hometown_name: String = context.get("hometownName",
		input.get("province", "").replace("省", "") + input.get("city", "").replace("市", "") + input.get("county", ""))

	if context.get("seedMatched", false):
		return SeedData.DEFAULT_HOMETOWN_PROFILE.duplicate(true)

	var landmarks: Array = context.get("landmarks", [])
	var customs: Array = context.get("customs", [])
	var culture_kw: Array = context.get("cultureKeywords", [])
	var atmosphere: Array = context.get("atmosphereStyle", [])

	var all_tags: Array = []
	all_tags.append_array(culture_kw)
	all_tags.append_array(landmarks)
	var memory_tags: Array = []
	var seen := {}
	for tag in all_tags:
		if not seen.has(tag):
			seen[tag] = true
			memory_tags.append(tag)
		if memory_tags.size() >= 8:
			break

	return {
		"hometownName": hometown_name,
		"province": input.get("province", ""),
		"city": input.get("city", ""),
		"county": input.get("county", ""),
		"shortDescription": "%s像一封慢慢写着的旧信，街巷、学校和晚灯把熟悉的日常留在原地，等你隔着时间回望。" % input.get("county", "故乡"),
		"atmosphereKeywords": (atmosphere + culture_kw).slice(0, 6),
		"landmarks": landmarks,
		"placesForDailyScenes": SeedData.DEFAULT_HOMETOWN_PROFILE.get("placesForDailyScenes", []),
		"localCulture": SeedData.DEFAULT_HOMETOWN_PROFILE.get("localCulture", []),
		"dialectHints": SeedData.DEFAULT_HOMETOWN_PROFILE.get("dialectHints", []),
		"postcardThemes": SeedData.DEFAULT_HOMETOWN_PROFILE.get("postcardThemes", []),
		"visualStyleHints": SeedData.DEFAULT_HOMETOWN_PROFILE.get("visualStyleHints", []),
		"memoryTags": memory_tags,
	}


# ─── 图片本地缓存 ───

func _ensure_postcards_dir() -> void:
	var dir := DirAccess.open("user://")
	if dir and not dir.dir_exists("postcards"):
		dir.make_dir("postcards")


func _cache_image(image_source: String, postcard_id: String) -> String:
	_ensure_postcards_dir()
	var save_path := "user://postcards/%s.png" % postcard_id

	# base64 data URL → 解码保存
	if image_source.begins_with("data:image/png;base64,"):
		var b64_data := image_source.substr(len("data:image/png;base64,"))
		var raw := Marshalls.base64_to_raw(b64_data)
		if raw.size() == 0:
			return ""
		var image := Image.new()
		if image.load_png_from_buffer(raw) == OK:
			image.save_png(save_path)
			return save_path
		return ""

	if image_source.begins_with("data:image"):
		# 其他 base64 格式，尝试通用处理
		var comma_pos := image_source.find(",")
		if comma_pos < 0:
			return ""
		var b64_data := image_source.substr(comma_pos + 1)
		var raw := Marshalls.base64_to_raw(b64_data)
		if raw.size() == 0:
			return ""
		var image := Image.new()
		if image.load_png_from_buffer(raw) == OK:
			image.save_png(save_path)
			return save_path
		if image.load_jpg_from_buffer(raw) == OK:
			image.save_png(save_path)
			return save_path
		return ""

	# HTTP URL → 下载保存
	if image_source.begins_with("http"):
		var http := HTTPRequest.new()
		http.timeout = 60
		add_child(http)
		var err := http.request(image_source)
		if err != OK:
			http.queue_free()
			return ""
		var response: Array = await http.request_completed
		http.queue_free()
		var status_code: int = response[1]
		var body: PackedByteArray = response[3]
		if status_code != 200 or body.size() == 0:
			return ""
		var image := Image.new()
		if image.load_png_from_buffer(body) == OK:
			image.save_png(save_path)
			return save_path
		if image.load_jpg_from_buffer(body) == OK:
			image.save_png(save_path)
			return save_path
		if image.load_webp_from_buffer(body) == OK:
			image.save_png(save_path)
			return save_path
		return ""

	return ""


func _inspect_cached_image(image_path: String) -> Dictionary:
	if image_path == "":
		return {}
	var local_path := image_path
	if local_path.begins_with("user://"):
		local_path = ProjectSettings.globalize_path(local_path)
	if not FileAccess.file_exists(local_path):
		return {}
	var image := Image.new()
	if image.load(local_path) != OK:
		return {}
	return {
		"width": image.get_width(),
		"height": image.get_height(),
	}
