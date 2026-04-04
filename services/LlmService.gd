## LLM 文本模型服务
## 直接调用 OpenAI 兼容的 chat/completions 端点
class_name LlmService

const SYSTEM_PROMPT := "你是一个擅长中文治愈叙事和结构化 JSON 输出的模型。只输出合法 JSON，不要输出 markdown。"


## 通用：向 chat/completions 发起请求，返回 content 字符串
static func chat_completion(settings: Dictionary, prompt: String, max_tokens: int = 0) -> Dictionary:
	var api_key: String = settings.get("apiKey", "")
	var base_url: String = settings.get("baseUrl", "").trim_suffix("/")
	var model: String = settings.get("model", "")

	if api_key == "" or base_url == "" or model == "":
		return {"ok": false, "error": "文本模型缺少 baseUrl、apiKey 或 model。"}

	var url := base_url + "/chat/completions"
	var temperature: float = settings.get("temperature", 0.8)
	var tokens: int = max_tokens if max_tokens > 0 else int(settings.get("maxTokens", 900))

	var body := {
		"model": model,
		"temperature": temperature,
		"max_tokens": tokens,
		"response_format": {"type": "json_object"},
		"messages": [
			{"role": "system", "content": SYSTEM_PROMPT},
			{"role": "user", "content": prompt},
		],
	}

	var headers: PackedStringArray = [
		"Content-Type: application/json",
		"Authorization: Bearer %s" % api_key,
	]

	# 解析 extraHeaders
	var extra_raw: String = settings.get("extraHeaders", "")
	if extra_raw.strip_edges() != "":
		var json := JSON.new()
		if json.parse(extra_raw) == OK and json.data is Dictionary:
			var extra: Dictionary = json.data
			for key in extra:
				headers.append("%s: %s" % [key, str(extra[key])])

	# 创建临时 HTTP 节点需要 SceneTree，使用顶层
	var tree := Engine.get_main_loop() as SceneTree
	if not tree:
		return {"ok": false, "error": "无法获取 SceneTree。"}

	var http := HTTPRequest.new()
	http.timeout = 60
	tree.root.add_child(http)

	var json_body := JSON.stringify(body)
	var err := http.request(url, headers, HTTPClient.METHOD_POST, json_body)
	if err != OK:
		http.queue_free()
		return {"ok": false, "error": "文本模型请求失败：%s" % _http_request_error_label(err)}

	var response: Array = await http.request_completed
	http.queue_free()

	var request_result: int = int(response[0])
	var status_code: int = response[1]
	var resp_body: PackedByteArray = response[3]
	var resp_text := resp_body.get_string_from_utf8()

	if request_result != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "error": "文本模型请求失败：%s" % _http_result_label(request_result)}

	if status_code < 200 or status_code >= 300:
		var provider_error := _extract_provider_error(resp_text)
		return {"ok": false, "error": _build_http_error_message("文本模型请求失败", status_code, provider_error, resp_text)}

	var json := JSON.new()
	if json.parse(resp_text) != OK:
		var parse_message := "invalid JSON response"
		if json.get_error_message() != "":
			parse_message = "%s (line %d)" % [json.get_error_message(), json.get_error_line()]
		return {"ok": false, "error": "文本模型请求失败：%s" % parse_message}

	var data: Dictionary = json.data if json.data is Dictionary else {}
	var choices: Array = data.get("choices", [])
	if choices.size() == 0:
		return {"ok": false, "error": "文本模型返回为空。"}

	var content: String = ""
	var first_choice: Dictionary = choices[0] if choices[0] is Dictionary else {}
	var message: Dictionary = first_choice.get("message", {})
	content = str(message.get("content", ""))

	if content == "":
		return {"ok": false, "error": "文本模型返回内容为空。"}

	return {"ok": true, "content": content}


## 解析 JSON content 为 Dictionary
static func parse_json_content(content: String) -> Dictionary:
	# 清理可能的 markdown 代码块包裹
	var cleaned := content.strip_edges()
	if cleaned.begins_with("```"):
		var first_newline := cleaned.find("\n")
		if first_newline >= 0:
			cleaned = cleaned.substr(first_newline + 1)
		if cleaned.ends_with("```"):
			cleaned = cleaned.left(cleaned.length() - 3).strip_edges()

	var json := JSON.new()
	if json.parse(cleaned) != OK:
		return {}
	return json.data if json.data is Dictionary else {}


## 测试文本模型连通性
static func test_connection(settings: Dictionary) -> Dictionary:
	var result := await chat_completion(settings, '请输出 JSON：{"status":"ok","message":"text model connected"}', 120)
	if not result.get("ok", false):
		return result
	var parsed := parse_json_content(result.get("content", ""))
	if parsed.get("status", "") == "ok":
		return {"ok": true, "message": parsed.get("message", "连接成功")}
	return {"ok": false, "error": "模型返回格式不正确。"}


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
