## 图像模型服务
## 直接调用 OpenAI 兼容的 images/generations 端点
class_name ImageService

const DEFAULT_LANDSCAPE_SIZE := "1536x1024"
const FALLBACK_LANDSCAPE_SIZE := "1792x1024"
const SQUARE_FALLBACK_SIZE := "1024x1024"
const GPT_IMAGE_SIZES := ["1536x1024", "1024x1024", "1024x1536", "auto"]
const DALLE3_SIZES := ["1792x1024", "1024x1024", "1024x1792"]
const DALLE2_SIZES := ["1024x1024", "512x512", "256x256"]


## 生成明信片图像
static func generate_image(settings: Dictionary, prompt: String) -> Dictionary:
	settings = normalize_image_settings(settings)
	var api_key: String = settings.get("apiKey", "")
	var base_url: String = settings.get("baseUrl", "").trim_suffix("/")
	var model: String = settings.get("model", "")
	var requested_size := resolve_requested_size(settings)

	if api_key == "" or base_url == "" or model == "":
		return {
			"ok": true,
			"imageUrl": _fallback_svg(prompt),
			"usedFallback": true,
			"requestedSize": requested_size,
			"effectiveSize": requested_size,
			"usedSizeFallback": false,
			"sizeFallbackReason": "",
			"error": "图像模型配置不完整，已使用内置明信片插图。",
			"failureReason": "missing_config",
			"providerStatusCode": 0,
			"providerErrorMessage": "",
			"providerErrorCode": "",
			"providerErrorType": "",
		}

	var url := base_url + "/images/generations"
	var headers: PackedStringArray = [
		"Content-Type: application/json",
		"Authorization: Bearer %s" % api_key,
	]

	var tree := Engine.get_main_loop() as SceneTree
	if not tree:
		return {
			"ok": true,
			"imageUrl": _fallback_svg(prompt),
			"usedFallback": true,
			"requestedSize": requested_size,
			"effectiveSize": requested_size,
			"usedSizeFallback": false,
			"sizeFallbackReason": "",
			"error": "无法获取 SceneTree。",
			"failureReason": "missing_scene_tree",
			"providerStatusCode": 0,
			"providerErrorMessage": "",
			"providerErrorCode": "",
			"providerErrorType": "",
		}

	var size_candidates := _build_size_candidates(settings, requested_size)
	var last_error := ""
	var last_reason := ""

	for i in range(size_candidates.size()):
		var candidate_size := str(size_candidates[i])
		var body := {
			"model": model,
			"prompt": prompt,
			"size": candidate_size,
			"quality": settings.get("quality", "standard"),
			"n": 1,
		}
		var style: String = settings.get("style", "")
		if style != "":
			body["style"] = style

		var response := await _perform_generation_request(tree, url, headers, body)
		if response.get("ok", false):
			var payload: Dictionary = response.get("data", {})
			var items: Array = payload.get("data", [])
			if items.is_empty():
				last_error = "图像模型返回为空。"
				last_reason = "provider_empty_data"
				continue
			var first: Dictionary = items[0] if items[0] is Dictionary else {}
			var image_url: String = str(first.get("url", ""))
			if image_url == "":
				var b64: String = str(first.get("b64_json", ""))
				if b64 != "":
					image_url = "data:image/png;base64," + b64
			if image_url == "":
				last_error = "图像模型返回无法识别。"
				last_reason = "provider_unrecognized_payload"
				continue
			return {
				"ok": true,
				"imageUrl": image_url,
				"usedFallback": false,
				"requestedSize": requested_size,
				"effectiveSize": candidate_size,
				"usedSizeFallback": candidate_size != requested_size,
				"sizeFallbackReason": "" if candidate_size == requested_size else "provider_rejected_requested_size",
				"error": "",
				"failureReason": "",
				"providerStatusCode": int(response.get("statusCode", 0)),
				"providerErrorMessage": "",
				"providerErrorCode": "",
				"providerErrorType": "",
			}

		last_error = str(response.get("error", "图像模型请求失败。"))
		last_reason = str(response.get("reason", "request_failed"))
		var last_status_code := int(response.get("statusCode", 0))
		var last_provider_error: Dictionary = response.get("providerError", {})
		var last_provider_message := str(last_provider_error.get("message", "")).strip_edges()
		var last_provider_code := str(last_provider_error.get("code", "")).strip_edges()
		var last_provider_type := str(last_provider_error.get("type", "")).strip_edges()
		if i == size_candidates.size() - 1:
			return {
				"ok": true,
				"imageUrl": _fallback_svg(prompt),
				"usedFallback": true,
				"requestedSize": requested_size,
				"effectiveSize": _final_effective_size(size_candidates, requested_size),
				"usedSizeFallback": _final_effective_size(size_candidates, requested_size) != requested_size,
				"sizeFallbackReason": last_reason,
				"error": last_error if last_error != "" else "图像模型请求失败，已使用横向占位图。",
				"failureReason": last_reason,
				"providerStatusCode": last_status_code,
				"providerErrorMessage": last_provider_message,
				"providerErrorCode": last_provider_code,
				"providerErrorType": last_provider_type,
			}

	return {
		"ok": true,
		"imageUrl": _fallback_svg(prompt),
		"usedFallback": true,
		"requestedSize": requested_size,
		"effectiveSize": _final_effective_size(size_candidates, requested_size),
		"usedSizeFallback": _final_effective_size(size_candidates, requested_size) != requested_size,
		"sizeFallbackReason": last_reason,
		"error": last_error if last_error != "" else "图像模型请求失败，已使用横向占位图。",
		"failureReason": last_reason,
		"providerStatusCode": 0,
		"providerErrorMessage": "",
		"providerErrorCode": "",
		"providerErrorType": "",
	}


## 测试图像模型连通性
static func test_connection(settings: Dictionary) -> Dictionary:
	settings = normalize_image_settings(settings)
	var api_key: String = settings.get("apiKey", "")
	var base_url: String = settings.get("baseUrl", "").trim_suffix("/")
	var model: String = settings.get("model", "")

	if api_key == "" or base_url == "" or model == "":
		return {"ok": false, "error": "图像模型缺少 baseUrl、apiKey 或 model。"}

	var url := base_url + "/images/generations"
	var headers: PackedStringArray = [
		"Content-Type: application/json",
		"Authorization: Bearer %s" % api_key,
	]

	var tree := Engine.get_main_loop() as SceneTree
	if not tree:
		return {"ok": false, "error": "无法获取 SceneTree。"}
	var requested_size := resolve_requested_size(settings)
	var size_candidates := _build_size_candidates(settings, requested_size)
	var last_error := ""
	for candidate in size_candidates:
		var body := {
			"model": model,
			"prompt": "一张横向像素风明信片测试图，bright summer daytime，16:9 landscape",
			"size": str(candidate),
			"quality": settings.get("quality", "standard"),
			"n": 1,
		}
		var response := await _perform_generation_request(tree, url, headers, body)
		if response.get("ok", false):
			return {
				"ok": true,
				"message": "图像模型连接成功（请求尺寸 %s，实际尺寸 %s）" % [requested_size, str(candidate)],
			}
		last_error = str(response.get("error", ""))
	if last_error == "":
		last_error = "图像模型请求失败：未知错误。"
	return {"ok": false, "error": last_error}


## 回退：生成 SVG 占位明信片
static func _fallback_svg(prompt: String) -> String:
	var safe_prompt := prompt.left(56).replace("\"", "'").replace("<", "").replace(">", "")
	var svg := (
		'<svg xmlns="http://www.w3.org/2000/svg" width="1536" height="1024" viewBox="0 0 1536 1024">'
		+ '<defs><linearGradient id="bg" x1="0%" y1="0%" x2="100%" y2="100%">'
		+ '<stop offset="0%" stop-color="#f5ead9"/>'
		+ '<stop offset="50%" stop-color="#d8b18c"/>'
		+ '<stop offset="100%" stop-color="#486f73"/>'
		+ '</linearGradient></defs>'
		+ '<rect width="1536" height="1024" fill="url(#bg)" rx="48"/>'
		+ '<rect x="120" y="98" width="1296" height="828" rx="34" fill="rgba(255,248,238,0.76)" stroke="rgba(92,62,46,0.45)" stroke-width="6"/>'
		+ '<circle cx="1180" cy="220" r="96" fill="rgba(255,236,194,0.6)"/>'
		+ '<path d="M164 724 C344 510 584 520 758 640 C892 722 1100 734 1368 666 L1368 900 L164 900 Z" fill="rgba(83,122,121,0.54)"/>'
		+ '<text x="206" y="860" font-size="34" fill="#583d35">故乡来信</text>'
		+ '<text x="206" y="808" font-size="24" fill="#583d35">' + safe_prompt + '</text>'
		+ '</svg>'
	)
	return "data:image/svg+xml;charset=utf-8," + svg.uri_encode()


static func _perform_generation_request(tree: SceneTree, url: String, headers: PackedStringArray, body: Dictionary) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 120
	tree.root.add_child(http)
	var json_body := JSON.stringify(body)
	var err := http.request(url, headers, HTTPClient.METHOD_POST, json_body)
	if err != OK:
		http.queue_free()
		return {
			"ok": false,
			"error": "图像模型请求失败：%s" % _http_request_error_label(err),
			"reason": "request_init_failed",
			"statusCode": 0,
			"providerError": {},
		}

	var response: Array = await http.request_completed
	http.queue_free()
	var request_result: int = int(response[0])
	var status_code: int = response[1]
	var resp_text: String = response[3].get_string_from_utf8()
	if request_result != HTTPRequest.RESULT_SUCCESS:
		return {
			"ok": false,
			"error": "图像模型请求失败：%s" % _http_result_label(request_result),
			"reason": "transport_failed",
			"statusCode": status_code,
			"providerError": {},
		}
	if status_code < 200 or status_code >= 300:
		var provider_error := _extract_provider_error(resp_text)
		return {
			"ok": false,
			"error": _build_http_error_message("图像模型请求失败", status_code, provider_error, resp_text),
			"reason": _infer_size_failure_reason(status_code, resp_text),
			"statusCode": status_code,
			"providerError": provider_error,
		}

	var json := JSON.new()
	if json.parse(resp_text) != OK:
		var parse_message := "invalid JSON response"
		if json.get_error_message() != "":
			parse_message = "%s (line %d)" % [json.get_error_message(), json.get_error_line()]
		return {
			"ok": false,
			"error": "图像模型请求失败：%s" % parse_message,
			"reason": "json_parse_failed",
			"statusCode": status_code,
			"providerError": {},
		}
	return {
		"ok": true,
		"data": json.data if json.data is Dictionary else {},
		"statusCode": status_code,
		"providerError": {},
	}


static func _extract_provider_error(resp_text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(resp_text) != OK or not (json.data is Dictionary):
		return {}
	var data: Dictionary = json.data
	if data.get("error", null) is Dictionary:
		return data.get("error", {})
	return {}


static func _build_http_error_message(prefix: String, status_code: int, provider_error: Dictionary, resp_text: String) -> String:
	var message := ""
	var code := ""
	var type := ""
	if not provider_error.is_empty():
		message = str(provider_error.get("message", "")).strip_edges()
		code = str(provider_error.get("code", "")).strip_edges()
		type = str(provider_error.get("type", "")).strip_edges()
	var parts: PackedStringArray = []
	if message != "":
		parts.append(message)
	if code != "":
		parts.append("code: %s" % code)
	if type != "":
		parts.append("type: %s" % type)
	if not parts.is_empty():
		return "%s：HTTP %d, %s" % [prefix, status_code, ", ".join(parts)]
	var raw := resp_text.strip_edges()
	if raw == "":
		raw = "empty response body"
	return "%s：HTTP %d, %s" % [prefix, status_code, raw.left(240)]


static func _http_request_error_label(err: int) -> String:
	if err == ERR_CANT_CONNECT:
		return "connection refused"
	if err == ERR_CANT_RESOLVE:
		return "cannot resolve host"
	if err == ERR_TIMEOUT:
		return "timeout"
	return error_string(err)


static func _http_result_label(result: int) -> String:
	match result:
		HTTPRequest.RESULT_CANT_RESOLVE:
			return "cannot resolve host"
		HTTPRequest.RESULT_CANT_CONNECT:
			return "connection refused"
		HTTPRequest.RESULT_CONNECTION_ERROR:
			return "connection error"
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "TLS handshake error"
		HTTPRequest.RESULT_NO_RESPONSE:
			return "no response"
		HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
			return "body size limit exceeded"
		HTTPRequest.RESULT_BODY_DECOMPRESS_FAILED:
			return "body decompress failed"
		HTTPRequest.RESULT_REQUEST_FAILED:
			return "request failed"
		HTTPRequest.RESULT_DOWNLOAD_FILE_CANT_OPEN:
			return "download file can't open"
		HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR:
			return "download file write error"
		HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED:
			return "redirect limit reached"
		HTTPRequest.RESULT_TIMEOUT:
			return "timeout"
		_:
			return "transport error %d" % result


static func resolve_requested_size(settings: Dictionary) -> String:
	settings = normalize_image_settings(settings)
	var width := int(settings.get("imageWidth", 0))
	var height := int(settings.get("imageHeight", 0))
	if width > 0 and height > 0:
		return _normalize_requested_size("%dx%d" % [width, height])
	return _normalize_requested_size(str(settings.get("imageSize", DEFAULT_LANDSCAPE_SIZE)))


static func normalize_image_settings(settings: Dictionary) -> Dictionary:
	var normalized := settings.duplicate(true)
	var preset := str(normalized.get("imageAspectPreset", "postcard_landscape"))
	var image_size := str(normalized.get("imageSize", "")).strip_edges()
	var width := int(normalized.get("imageWidth", 0))
	var height := int(normalized.get("imageHeight", 0))

	if width <= 0 or height <= 0:
		var preset_size := _size_from_preset(preset)
		width = int(preset_size.split("x")[0])
		height = int(preset_size.split("x")[1])

	if image_size in ["", "4x3", "16x9", "1x1", "postcard_landscape", "four_three", "sixteen_nine", "square"]:
		image_size = "%dx%d" % [width, height]

	var normalized_size := _normalize_requested_size(image_size)
	if normalized_size == DEFAULT_LANDSCAPE_SIZE and image_size != DEFAULT_LANDSCAPE_SIZE and (width > 0 and height > 0):
		normalized_size = _normalize_requested_size("%dx%d" % [width, height])

	normalized["imageAspectPreset"] = preset if preset != "" else "postcard_landscape"
	normalized["imageWidth"] = width
	normalized["imageHeight"] = height
	normalized["imageSize"] = normalized_size
	return normalized


static func _normalize_requested_size(size_text: String) -> String:
	var clean := size_text.strip_edges().to_lower().replace("×", "x")
	if clean == "":
		return DEFAULT_LANDSCAPE_SIZE
	if clean == "auto":
		return "auto"
	var parts := clean.split("x")
	if parts.size() != 2:
		return DEFAULT_LANDSCAPE_SIZE
	var width := parts[0].to_int()
	var height := parts[1].to_int()
	if width < 256 or height < 256:
		return DEFAULT_LANDSCAPE_SIZE
	return "%dx%d" % [width, height]


static func _build_size_candidates(settings: Dictionary, requested_size: String) -> Array:
	var model := str(settings.get("model", "")).to_lower()
	var supported := supported_sizes_for_settings(settings)
	var candidates: Array = []
	if supported.has(requested_size):
		candidates.append(requested_size)
	else:
		var nearest := _nearest_supported_size(requested_size, supported)
		if nearest != "":
			candidates.append(nearest)
	if model.contains("dall-e-3") and not candidates.has(FALLBACK_LANDSCAPE_SIZE):
		candidates.append(FALLBACK_LANDSCAPE_SIZE)
	if not candidates.has(SQUARE_FALLBACK_SIZE):
		candidates.append(SQUARE_FALLBACK_SIZE)
	return _dedupe_sizes(candidates)


static func supported_sizes_for_settings(settings: Dictionary) -> Array:
	var model := str(settings.get("model", "")).to_lower()
	if model.contains("dall-e-2"):
		return DALLE2_SIZES.duplicate()
	if model.contains("dall-e-3"):
		return DALLE3_SIZES.duplicate()
	return GPT_IMAGE_SIZES.duplicate()


static func provider_capability_summary(settings: Dictionary) -> Dictionary:
	settings = normalize_image_settings(settings)
	var requested := resolve_requested_size(settings)
	var supported := supported_sizes_for_settings(settings)
	var effective := requested if supported.has(requested) else _nearest_supported_size(requested, supported)
	return {
		"requestedSize": requested,
		"supportedSizes": supported,
		"effectivePreferredSize": effective,
		"usesFallback": effective != requested,
		"reason": "" if effective == requested else "provider_does_not_support_requested_size",
	}


static func _dedupe_sizes(values: Array) -> Array:
	var result: Array = []
	for value in values:
		var size := _normalize_requested_size(str(value))
		if not result.has(size):
			result.append(size)
	return result


static func _final_effective_size(candidates: Array, requested_size: String) -> String:
	for candidate in candidates:
		var size := str(candidate)
		if size != requested_size:
			return size
	return requested_size


static func _size_from_preset(preset: String) -> String:
	match preset:
		"square":
			return "1024x1024"
		"four_three":
			return "1536x1024"
		"sixteen_nine":
			return "1536x1024"
		"postcard_landscape":
			return "1536x1024"
		_:
			return "1536x1024"


static func _nearest_supported_size(requested_size: String, supported: Array) -> String:
	if supported.is_empty():
		return requested_size
	if requested_size == "auto" and supported.has("auto"):
		return "auto"
	var parts := requested_size.split("x")
	if parts.size() != 2:
		return str(supported[0])
	var req_w := float(parts[0].to_int())
	var req_h := float(parts[1].to_int())
	if req_w <= 0 or req_h <= 0:
		return str(supported[0])
	var req_ratio := req_w / req_h
	var best := ""
	var best_score := 999999.0
	for item in supported:
		var size := str(item)
		if size == "auto":
			continue
		var candidate_parts := size.split("x")
		if candidate_parts.size() != 2:
			continue
		var cand_w := float(candidate_parts[0].to_int())
		var cand_h := float(candidate_parts[1].to_int())
		if cand_w <= 0 or cand_h <= 0:
			continue
		var score: float = abs((cand_w / cand_h) - req_ratio) * 1000.0 + abs((cand_w * cand_h) - (req_w * req_h)) / 1000.0
		if score < best_score:
			best_score = score
			best = size
	return best if best != "" else str(supported[0])


static func _infer_size_failure_reason(status_code: int, body_text: String) -> String:
	var lowered := body_text.to_lower()
	if status_code in [400, 422] and (lowered.contains("size") or lowered.contains("dimension") or lowered.contains("aspect")):
		return "provider_rejected_requested_size"
	return "request_failed"
