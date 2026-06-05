## 明信片玩家可见文本清洗器
## 防止 prompt 里的证据标签、调试字段或资料摘要泄漏到正文。
class_name PostcardTextSanitizer


const INTERNAL_MARKERS := [
	"本地事实",
	"本地资料",
	"视觉特征",
	"视觉线索",
	"生活线索",
	"生活气息",
	"检索摘要",
	"检索到的文字资料摘要",
	"检索到的真实照片线索",
	"证据整合后的场景摘要",
	"真实地点资料",
	"场景证据",
	"资料摘录",
	"资料摘要",
	"地理气质",
	"地点背景来自",
	"与过去的我产生共振",
	"local_facts",
	"local facts",
	"remote_text_snippets",
	"evidence",
	"real_web_evidence",
]


static func clean_body(raw_text: String) -> String:
	var text := str(raw_text).strip_edges()
	if text == "":
		return ""
	text = text.replace("\r\n", "\n").replace("\r", "\n")
	text = _drop_internal_lines(text)
	text = _truncate_at_internal_marker(text)
	text = _normalize_spacing(text)
	return text.strip_edges()


static func clean_title(raw_text: String) -> String:
	var text := clean_body(raw_text)
	var newline_index := text.find("\n")
	if newline_index >= 0:
		text = text.substr(0, newline_index)
	return text.strip_edges()


static func clean_tags(tags) -> Array:
	var result: Array = []
	var source: Array = tags if tags is Array else [tags]
	for tag in source:
		var clean := _strip_internal_label(str(tag).strip_edges())
		if clean != "" and not result.has(clean):
			result.append(clean)
	return result


static func _drop_internal_lines(text: String) -> String:
	var kept: PackedStringArray = []
	for line in text.split("\n"):
		var clean_line := str(line).strip_edges()
		if clean_line == "":
			continue
		if _starts_with_internal_marker(clean_line):
			continue
		kept.append(clean_line)
	return "\n".join(kept)


static func _truncate_at_internal_marker(text: String) -> String:
	var cut_index := -1
	for marker in INTERNAL_MARKERS:
		var marker_text := str(marker)
		for candidate in [
			marker_text + "：",
			marker_text + ":",
			marker_text + " =",
			marker_text + "=",
		]:
			var index := text.find(candidate)
			if index >= 0 and (cut_index == -1 or index < cut_index):
				cut_index = index
	if cut_index >= 0:
		text = text.substr(0, cut_index)
	return text


static func _starts_with_internal_marker(text: String) -> bool:
	var clean := text.strip_edges()
	for marker in INTERNAL_MARKERS:
		var marker_text := str(marker)
		if clean.begins_with(marker_text + "：") or clean.begins_with(marker_text + ":"):
			return true
	return false


static func _strip_internal_label(text: String) -> String:
	var clean := text.strip_edges()
	for marker in INTERNAL_MARKERS:
		var marker_text := str(marker)
		for prefix in [marker_text + "：", marker_text + ":"]:
			if clean.begins_with(prefix):
				return clean.substr(prefix.length()).strip_edges()
	return clean


static func _normalize_spacing(text: String) -> String:
	var result := text
	while result.find("  ") >= 0:
		result = result.replace("  ", " ")
	while result.find("\n\n") >= 0:
		result = result.replace("\n\n", "\n")
	return result
