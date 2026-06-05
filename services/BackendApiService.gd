## 后端 API 访问层
## 负责把 Godot 客户端和后台证据系统连接起来。
## Phase 1 之后：
## - /api/generation/context 是生成链 retrieval / fusion 的主入口；
## - /api/evidence/context 保留为兼容旧链路的 fallback 接口；
## - profile 的权威来源优先来自 backend 返回。
class_name BackendApiService


static func is_enabled() -> bool:
	var settings := SettingsManager.get_backend_settings()
	return bool(settings.get("enabled", false)) and str(settings.get("baseUrl", "")).strip_edges() != ""


static func health() -> Dictionary:
	return await _get_json("/health")


static func debug_hometown() -> Dictionary:
	var data := await _get_json("/debug/hometown/%s" % _user_id())
	if data.get("ok", null) == false:
		return data
	return {"ok": true, "data": data}


static func debug_profile() -> Dictionary:
	var data := await _get_json("/debug/profile/%s" % _user_id())
	if data.get("ok", null) == false:
		return data
	return {"ok": true, "data": data}


static func debug_logs() -> Dictionary:
	var data := await _get_json("/debug/logs/%s" % _user_id())
	if data.get("ok", null) == false:
		return data
	return {"ok": true, "data": data}


static func debug_agent() -> Dictionary:
	var data := await _get_json("/debug/agent/%s" % _user_id())
	if data.get("ok", null) == false:
		return data
	return {"ok": true, "data": data}


static func bootstrap_hometown(hometown_input: Dictionary, hometown_profile: Dictionary) -> Dictionary:
	return await _post_json("/api/hometown/bootstrap", {
		"user_id": _user_id(),
		"hometown_input": hometown_input,
		"hometown_profile": hometown_profile,
	})


static func submit_memory(memory: Dictionary, hometown_profile: Dictionary, current_profile: Dictionary, current_day: int) -> Dictionary:
	return await _post_json("/api/memory/submit", {
		"user_id": _user_id(),
		"memory": memory,
		"current_day": current_day,
		"hometown_profile": hometown_profile,
		"current_profile": current_profile,
		"text_settings": SettingsManager.get_text_settings(),
	})


static func evidence_context(current_place: String, current_day: int, hometown_input: Dictionary,
		hometown_profile: Dictionary, past_self_profile: Dictionary, image_memory_refs: Array, recent_memory_analysis: Array) -> Dictionary:
	# 兼容旧链路：仅在 generation_context 不可用或尚未接管时使用。
	return await _post_json("/api/evidence/context", {
		"user_id": _user_id(),
		"current_place": current_place,
		"current_day": current_day,
		"hometown_input": hometown_input,
		"hometown_profile": hometown_profile,
		"past_self_profile": past_self_profile,
		"image_memory_refs": image_memory_refs,
		"recent_memory_analysis": recent_memory_analysis,
	})


static func generation_context(current_place: String, current_day: int, hometown_input: Dictionary,
		hometown_profile: Dictionary, daily_state: Dictionary, player_letters: Array,
		past_self_profile: Dictionary, image_memory_refs: Array, recent_memory_analysis: Array,
		pending_intent: Dictionary = {}, letter_signals: Array = [], world_events: Array = [],
		action: Dictionary = {}) -> Dictionary:
	# 生成链主入口：正常情况下，ApiClient.next_day() 应优先使用这里返回的
	# world model + profile model + fusion 结果，而不是本地 retrieval。
	return await _post_json("/api/generation/context", {
		"user_id": _user_id(),
		"current_place": current_place,
		"current_day": current_day,
		"hometown_input": hometown_input,
		"hometown_profile": hometown_profile,
		"daily_state": daily_state,
		"player_letters": player_letters,
		"past_self_profile": past_self_profile,
		"image_memory_refs": image_memory_refs,
		"recent_memory_analysis": recent_memory_analysis,
		"pending_intent": pending_intent,
		"letter_signals": letter_signals,
		"world_events": world_events,
		"action": action,
	})


static func _user_id() -> String:
	return str(SettingsManager.get_backend_settings().get("userId", ""))


static func _get_json(path: String) -> Dictionary:
	var settings := SettingsManager.get_backend_settings()
	var base_url := str(settings.get("baseUrl", "")).trim_suffix("/")
	if base_url == "":
		return {"ok": false, "error": "后端未配置。"}
	var tree := Engine.get_main_loop() as SceneTree
	if not tree:
		return {"ok": false, "error": "无法获取 SceneTree。"}
	var http := HTTPRequest.new()
	http.timeout = 20
	tree.root.add_child(http)
	var err := http.request(base_url + path, PackedStringArray(), HTTPClient.METHOD_GET)
	if err != OK:
		http.queue_free()
		return {"ok": false, "error": "HTTP 请求失败：%d" % err}
	var response: Array = await http.request_completed
	http.queue_free()
	return _parse_response(response)


static func _post_json(path: String, payload: Dictionary) -> Dictionary:
	var settings := SettingsManager.get_backend_settings()
	var base_url := str(settings.get("baseUrl", "")).trim_suffix("/")
	if base_url == "":
		return {"ok": false, "error": "后端未配置。"}
	var tree := Engine.get_main_loop() as SceneTree
	if not tree:
		return {"ok": false, "error": "无法获取 SceneTree。"}
	var http := HTTPRequest.new()
	http.timeout = 45
	tree.root.add_child(http)
	var headers: PackedStringArray = ["Content-Type: application/json"]
	var err := http.request(base_url + path, headers, HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		http.queue_free()
		return {"ok": false, "error": "HTTP 请求失败：%d" % err}
	var response: Array = await http.request_completed
	http.queue_free()
	return _parse_response(response)


static func _parse_response(response: Array) -> Dictionary:
	var status_code: int = response[1]
	var body: PackedByteArray = response[3]
	var body_text: String = body.get_string_from_utf8()
	if status_code < 200 or status_code >= 300:
		return {"ok": false, "error": "后端请求失败：%d %s" % [status_code, body_text.left(200)]}
	var json := JSON.new()
	if json.parse(body_text) != OK:
		return {"ok": false, "error": "后端返回 JSON 解析失败。"}
	return json.data if json.data is Dictionary else {"ok": false, "error": "后端返回格式错误。"}
