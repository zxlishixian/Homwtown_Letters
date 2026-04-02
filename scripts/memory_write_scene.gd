extends Control

@onready var page_root: Control = %PageRoot
@onready var memory_input: TextEdit = %MemoryInput
@onready var tags_input: LineEdit = %TagsInput
@onready var image_input: LineEdit = %ImageInput
@onready var btn_pick_image: Button = %BtnPickImage
@onready var btn_back: Button = %BtnBack
@onready var btn_save_memory: Button = %BtnSaveMemory
@onready var status_label: Label = %StatusLabel
@onready var image_dialog: FileDialog = %ImageDialog

var _is_submitting: bool = false


func _ready() -> void:
	btn_back.pressed.connect(_on_back)
	btn_pick_image.pressed.connect(_on_pick_image)
	btn_save_memory.pressed.connect(_on_save_memory)
	image_dialog.file_selected.connect(_on_file_selected)
	page_root.modulate.a = 0.0
	page_root.scale = Vector2(0.985, 0.985)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(page_root, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(page_root, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_pick_image() -> void:
	image_dialog.popup_centered_ratio(0.72)


func _on_file_selected(path: String) -> void:
	image_input.text = path


func _on_back() -> void:
	_leave_to_memory()


func _on_save_memory() -> void:
	if _is_submitting:
		return

	var text := memory_input.text.strip_edges()
	if text == "":
		status_label.text = "先写下一段今天真的想留下来的小事。"
		return

	var tags: Array = []
	for part in tags_input.text.split(","):
		var clean := part.strip_edges()
		if clean != "":
			tags.append(clean)

	_is_submitting = true
	btn_save_memory.disabled = true
	btn_back.disabled = true
	btn_save_memory.text = "收下这段记忆…"
	status_label.text = "先把这段记忆收进记忆册。"

	var result := ApiClient.save_memory({
		"text": text,
		"tags": tags,
		"optional_image": image_input.text.strip_edges(),
		"text_memory": text,
		"image_memory": image_input.text.strip_edges(),
	})

	if result.get("ok", false):
		_leave_to_memory()
		return

	_is_submitting = false
	btn_save_memory.disabled = false
	btn_back.disabled = false
	btn_save_memory.text = "收下这段记忆"
	status_label.text = result.get("error", "这段记忆暂时没收进去。")


func _leave_to_memory() -> void:
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(page_root, "modulate:a", 0.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(page_root, "scale", Vector2(0.985, 0.985), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tween.finished
	SceneRouter.goto("memory")
