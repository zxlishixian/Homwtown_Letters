## 全局游戏状态管理器
## 管理玩家档案、每日进度、明信片、信件与记忆
extends Node

signal state_changed
signal day_advanced(day_index: int)
signal initialized
signal memory_analysis_updated(memory_id: String, status: String)

# ─── 玩家状态 ───
var hometown_input: Dictionary = {}
var hometown_profile: Dictionary = {}
var current_day: int = 0
var preferences: Dictionary = {
	"favorite_places": [],
	"chosen_items": [],
	"last_message": "",
}
var unlocked_places: Array = []
var collected_postcards: Array = []
var today_postcards: Array = []
var letters: Array = []
var memories: Array = []
var past_self_profile: Dictionary = {}
var viewed_postcard_ids: Array = []
var latest_daily: Dictionary = {}
var pending_intent: Dictionary = {}
var letter_signals: Array = []
var pending_search_queries: Array = []
var world_events: Array = []
var is_initialized: bool = false


func _ready() -> void:
	# 尝试加载已有存档
	var save_data = SaveManager.load_game()
	if save_data and save_data is Dictionary and save_data.get("is_initialized", false):
		_restore_from_save(save_data)


func initialize_game(input: Dictionary, profile: Dictionary) -> void:
	hometown_input = input
	hometown_profile = profile
	current_day = 0
	preferences = {"favorite_places": [], "chosen_items": [], "last_message": ""}
	unlocked_places = []
	collected_postcards = []
	today_postcards = []
	letters = []
	memories = []
	past_self_profile = {}
	viewed_postcard_ids = []
	latest_daily = {}
	pending_intent = {}
	letter_signals = []
	pending_search_queries = []
	world_events = []
	is_initialized = true
	_unlock_initial_places()
	SaveManager.save_game()
	initialized.emit()
	state_changed.emit()


func reset_progress() -> void:
	hometown_input = {}
	hometown_profile = {}
	current_day = 0
	preferences = {"favorite_places": [], "chosen_items": [], "last_message": ""}
	unlocked_places = []
	collected_postcards = []
	today_postcards = []
	letters = []
	memories = []
	past_self_profile = {}
	viewed_postcard_ids = []
	latest_daily = {}
	pending_intent = {}
	letter_signals = []
	pending_search_queries = []
	world_events = []
	is_initialized = false
	SaveManager.delete_save()
	state_changed.emit()


# ─── 地点解锁逻辑 ───

func _unlock_initial_places() -> void:
	var places: Array = hometown_profile.get("placesForDailyScenes", [])
	# 初始解锁前 3 个地点
	for i in range(mini(3, places.size())):
		var place_name: String = places[i].get("name", "")
		if place_name != "" and not unlocked_places.has(place_name):
			unlocked_places.append(place_name)


func _unlock_places_for_day(action: Dictionary) -> void:
	var places: Array = hometown_profile.get("placesForDailyScenes", [])
	# 基础解锁：3 + 每 2 天多 1 个
	@warning_ignore("integer_division")
	var base_count = mini(places.size(), 3 + current_day / 2)
	for i in range(base_count):
		var place_name: String = places[i].get("name", "")
		if place_name != "" and not unlocked_places.has(place_name):
			unlocked_places.append(place_name)

	# 行动解锁：按 effectTag 匹配 kind
	var effect_tag: String = action.get("effectTag", "")
	if effect_tag != "":
		for place in places:
			if place.get("kind", "") == effect_tag:
				var p_name: String = place.get("name", "")
				if p_name != "" and not unlocked_places.has(p_name):
					unlocked_places.append(p_name)


# ─── 偏好更新 ───

func _update_preferences(action: Dictionary) -> void:
	if action.is_empty():
		return
	var label: String = action.get("label", "")
	if label != "":
		var items: Array = preferences.get("chosen_items", [])
		items.append(label)
		if items.size() > 5:
			items = items.slice(items.size() - 5)
		preferences["chosen_items"] = items

	var effect_tag: String = action.get("effectTag", "")
	if effect_tag in ["lake", "school"]:
		var fav: Array = preferences.get("favorite_places", [])
		if not fav.has(effect_tag):
			fav.append(effect_tag)
		preferences["favorite_places"] = fav

	if effect_tag == "message":
		preferences["last_message"] = action.get("prompt", "")


# ─── 存档序列化 ───

func to_save_dict() -> Dictionary:
	return {
		"is_initialized": is_initialized,
		"hometown_input": hometown_input,
		"hometown_profile": hometown_profile,
		"current_day": current_day,
		"preferences": preferences,
		"unlocked_places": unlocked_places,
		"collected_postcards": collected_postcards,
		"today_postcards": today_postcards,
		"letters": letters,
		"memories": memories,
		"past_self_profile": past_self_profile,
		"viewed_postcard_ids": viewed_postcard_ids,
		"latest_daily": latest_daily,
		"pending_intent": pending_intent,
		"letter_signals": letter_signals,
		"pending_search_queries": pending_search_queries,
		"world_events": world_events,
	}


func _restore_from_save(data: Dictionary) -> void:
	is_initialized = data.get("is_initialized", false)
	hometown_input = data.get("hometown_input", {})
	hometown_profile = data.get("hometown_profile", {})
	current_day = data.get("current_day", 0)
	preferences = data.get("preferences", {"favorite_places": [], "chosen_items": [], "last_message": ""})
	unlocked_places = data.get("unlocked_places", [])
	collected_postcards = _normalize_postcards(data.get("collected_postcards", []))
	today_postcards = _normalize_postcards(data.get("today_postcards", []))
	letters = data.get("letters", [])
	memories = data.get("memories", [])
	past_self_profile = data.get("past_self_profile", {})
	viewed_postcard_ids = data.get("viewed_postcard_ids", [])
	latest_daily = data.get("latest_daily", {})
	pending_intent = data.get("pending_intent", {})
	letter_signals = data.get("letter_signals", [])
	pending_search_queries = data.get("pending_search_queries", [])
	world_events = data.get("world_events", [])
	if today_postcards.is_empty() and not collected_postcards.is_empty():
		today_postcards = collected_postcards.slice(0, mini(collected_postcards.size(), 3))
	if past_self_profile.is_empty() and not memories.is_empty():
		refresh_past_self_profile()


func add_letter(entry: Dictionary) -> void:
	letters.push_front(entry)
	if letters.size() > 30:
		letters.resize(30)
	preferences["last_message"] = entry.get("text", "")
	SaveManager.save_game()
	state_changed.emit()


func set_pending_intent(intent: Dictionary) -> void:
	pending_intent = intent.duplicate(true) if not intent.is_empty() else {}
	SaveManager.save_game()
	state_changed.emit()


func clear_pending_intent() -> void:
	pending_intent = {}
	SaveManager.save_game()
	state_changed.emit()


func add_letter_signal(signal_data: Dictionary) -> void:
	if signal_data.is_empty():
		return
	letter_signals.push_front(signal_data.duplicate(true))
	if letter_signals.size() > 20:
		letter_signals.resize(20)
	SaveManager.save_game()
	state_changed.emit()


func add_pending_search_queries(queries: Array) -> void:
	for query in queries:
		var text := str(query).strip_edges()
		if text == "":
			continue
		pending_search_queries.push_front(text)
	if pending_search_queries.size() > 20:
		pending_search_queries.resize(20)
	SaveManager.save_game()
	state_changed.emit()


func add_world_event(event_data: Dictionary) -> void:
	if event_data.is_empty():
		return
	var normalized := event_data.duplicate(true)
	normalized["backend_synced"] = bool(event_data.get("backend_synced", false))
	world_events.push_front(normalized)
	if world_events.size() > 60:
		world_events.resize(60)
	SaveManager.save_game()
	state_changed.emit()


func pending_world_events() -> Array:
	var result: Array = []
	for event_data in world_events:
		if not (event_data is Dictionary):
			continue
		if bool(event_data.get("backend_synced", false)):
			continue
		result.append(event_data)
	return result


func mark_world_events_synced(event_ids: Array) -> void:
	if event_ids.is_empty():
		return
	var id_set := {}
	for event_id in event_ids:
		id_set[str(event_id)] = true
	var changed := false
	for i in range(world_events.size()):
		var event_data: Dictionary = world_events[i]
		var event_id := str(event_data.get("id", ""))
		if event_id == "" or not id_set.has(event_id):
			continue
		if not bool(event_data.get("backend_synced", false)):
			event_data["backend_synced"] = true
			world_events[i] = event_data
			changed = true
	if changed:
		SaveManager.save_game()
		state_changed.emit()


func add_memory(entry: Dictionary, refresh_profile: bool = true) -> void:
	var fingerprint := str(entry.get("fingerprint", ""))
	if fingerprint != "" and has_recent_memory_fingerprint(fingerprint):
		return
	memories.push_front(entry)
	if memories.size() > 40:
		memories.resize(40)
	if refresh_profile:
		refresh_past_self_profile()
	SaveManager.save_game()
	state_changed.emit()


func has_recent_memory_fingerprint(fingerprint: String) -> bool:
	if fingerprint == "":
		return false
	for existing in memories.slice(0, mini(memories.size(), 10)):
		if str(existing.get("fingerprint", "")) == fingerprint:
			return true
	return false


func update_memory_analysis(memory_id: String, analysis_result: Dictionary, status: String) -> void:
	for i in range(memories.size()):
		var memory: Dictionary = memories[i]
		if str(memory.get("id", "")) != memory_id:
			continue
		memory["analysis_result"] = analysis_result
		memory["analysis_status"] = status
		memory["pending_analysis"] = status == "pending_analysis"
		memory["analysis_updated_at"] = Time.get_datetime_string_from_system()
		if not analysis_result.is_empty():
			memory["extracted_features"] = MemoryStore._analysis_to_legacy_features(analysis_result)
		memories[i] = memory
		refresh_past_self_profile()
		SaveManager.save_game()
		memory_analysis_updated.emit(memory_id, status)
		state_changed.emit()
		return


func apply_memory_analysis(memory_id: String, analysis_result: Dictionary, status: String, profile: Dictionary = {}, allow_fallback_profile: bool = true) -> void:
	for i in range(memories.size()):
		var memory: Dictionary = memories[i]
		if str(memory.get("id", "")) != memory_id:
			continue
		memory["analysis_result"] = analysis_result
		memory["analysis_status"] = status
		memory["pending_analysis"] = status == "pending_analysis"
		memory["analysis_updated_at"] = Time.get_datetime_string_from_system()
		if not analysis_result.is_empty():
			memory["extracted_features"] = MemoryStore._analysis_to_legacy_features(analysis_result)
		memories[i] = memory
		if not profile.is_empty():
			apply_authoritative_profile(profile)
		elif allow_fallback_profile:
			refresh_past_self_profile()
		SaveManager.save_game()
		memory_analysis_updated.emit(memory_id, status)
		state_changed.emit()
		return


func apply_authoritative_profile(profile: Dictionary) -> void:
	past_self_profile = profile.duplicate(true) if not profile.is_empty() else {}


func refresh_past_self_profile() -> void:
	# fallback only：当 backend 不可用或没有返回权威 profile 时，才用本地画像重建。
	past_self_profile = ProfileUpdater.build_profile(memories, current_day, hometown_profile)


func add_postcard(postcard: Dictionary, make_today: bool = true) -> void:
	var normalized := _normalize_postcard(postcard)
	collected_postcards.push_front(normalized)
	if collected_postcards.size() > 60:
		collected_postcards.resize(60)

	if make_today:
		today_postcards.push_front(normalized)
		if today_postcards.size() > 12:
			today_postcards.resize(12)

	SaveManager.save_game()
	state_changed.emit()


func mark_postcard_viewed(postcard_id: String) -> void:
	if postcard_id == "":
		return
	if not viewed_postcard_ids.has(postcard_id):
		viewed_postcard_ids.append(postcard_id)
	today_postcards = today_postcards.filter(func(card: Dictionary) -> bool:
		return card.get("id", "") != postcard_id
	)
	SaveManager.save_game()
	state_changed.emit()


func normalize_existing_state() -> void:
	collected_postcards = _normalize_postcards(collected_postcards)
	today_postcards = _normalize_postcards(today_postcards)


func _normalize_postcards(items: Array) -> Array:
	var result: Array = []
	for item in items:
		if item is Dictionary:
			result.append(_normalize_postcard(item))
	return result


func _normalize_postcard(postcard: Dictionary) -> Dictionary:
	var text_content := PostcardTextSanitizer.clean_body(str(postcard.get("text_content", postcard.get("body", ""))))
	var location := str(postcard.get("location", postcard.get("place", "")))
	var image_path := str(postcard.get("image_path", postcard.get("imagePath", "")))
	var image_url := str(postcard.get("image_url", postcard.get("imageUrl", "")))
	var created_at := str(postcard.get("date", postcard.get("createdAt", Time.get_datetime_string_from_system())))
	var source := str(postcard.get("source", "generated"))
	var tags: Array = PostcardTextSanitizer.clean_tags(postcard.get("tags", []))
	var requested_image_size := str(postcard.get("requested_image_size", ""))
	var effective_image_size := str(postcard.get("effective_image_size", ""))
	var used_size_fallback := bool(postcard.get("used_size_fallback", false))
	var size_fallback_reason := str(postcard.get("size_fallback_reason", ""))
	var used_image_fallback := bool(postcard.get("used_image_fallback", false))
	var image_generation_error := str(postcard.get("image_generation_error", ""))
	var image_failure_reason := str(postcard.get("image_failure_reason", ""))
	var image_provider_status_code := int(postcard.get("image_provider_status_code", 0))
	var image_provider_error_message := str(postcard.get("image_provider_error_message", ""))
	var image_provider_error_code := str(postcard.get("image_provider_error_code", ""))
	var image_provider_error_type := str(postcard.get("image_provider_error_type", ""))
	return {
		"id": str(postcard.get("id", "postcard-%d" % Time.get_unix_time_from_system())),
		"date": created_at,
		"image_path": image_path,
		"image_url": image_url,
		"text_content": text_content,
		"location": location,
		"tags": tags,
		"source": source,
		"requested_image_size": requested_image_size,
		"effective_image_size": effective_image_size,
		"used_size_fallback": used_size_fallback,
		"size_fallback_reason": size_fallback_reason,
		"used_image_fallback": used_image_fallback,
		"image_generation_error": image_generation_error,
		"image_failure_reason": image_failure_reason,
		"image_provider_status_code": image_provider_status_code,
		"image_provider_error_message": image_provider_error_message,
		"image_provider_error_code": image_provider_error_code,
		"image_provider_error_type": image_provider_error_type,
		"title": PostcardTextSanitizer.clean_title(str(postcard.get("title", ""))),
		"body": text_content,
		"place": location,
		"imagePath": image_path,
		"imageUrl": image_url,
		"createdAt": created_at,
		"timeOfDay": str(postcard.get("timeOfDay", "")),
		"weather": str(postcard.get("weather", "")),
		"mood": str(postcard.get("mood", "")),
		"imagePrompt": str(postcard.get("imagePrompt", "")),
	}
