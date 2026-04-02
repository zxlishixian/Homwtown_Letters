## 存档管理器 — JSON 文件持久化
## 以 JSON 格式持久化玩家存档到 user://player_save.json
extends Node

const SAVE_PATH := "user://player_save.json"


func save_game() -> void:
	var data := GameState.to_save_dict()
	var json_str := JSON.stringify(data, "\t")
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(json_str)
		# FileAccess 在 Godot 4.x 中无需 close()，超出作用域自动关闭


func load_game() -> Variant:
	if not FileAccess.file_exists(SAVE_PATH):
		return null
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not file:
		return null
	var text := file.get_as_text()
	# file 超出作用域自动关闭
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK:
		push_warning("SaveManager: Failed to parse save file")
		return null
	return json.data


func delete_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)
