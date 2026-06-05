extends Control

signal closed
signal next_requested

@onready var title_label: Label = %DetailTitle
@onready var date_label: Label = %DetailDate
@onready var location_label: Label = %DetailLocation
@onready var body_label: Label = %DetailBody
@onready var tags_label: Label = %DetailTags
@onready var debug_image_meta: Label = %DebugImageMeta
@onready var image_rect: TextureRect = %DetailImage
@onready var placeholder: Label = %DetailPlaceholder
@onready var next_button: Button = %BtnNext
@onready var close_button: Button = %BtnClose
@onready var dim_bg: ColorRect = %DimBg
@onready var panel: PanelContainer = $Center/Panel

var _closing := false


func _ready() -> void:
	visible = false
	next_button.pressed.connect(func(): next_requested.emit())
	close_button.pressed.connect(hide_view)
	dim_bg.gui_input.connect(_on_dim_bg_input)


func show_postcard(postcard: Dictionary) -> void:
	title_label.text = PostcardTextSanitizer.clean_title(str(postcard.get("title", "无题明信片")))
	date_label.text = str(postcard.get("date", postcard.get("createdAt", "")))
	location_label.text = str(postcard.get("location", postcard.get("place", "")))
	body_label.text = PostcardTextSanitizer.clean_body(str(postcard.get("text_content", postcard.get("body", ""))))
	tags_label.text = " · ".join(PostcardTextSanitizer.clean_tags(postcard.get("tags", [])))
	_fill_debug_image_meta(postcard)
	_load_image(postcard)
	_closing = false
	modulate.a = 1.0
	visible = true
	dim_bg.color = Color(0.08, 0.06, 0.05, 0.0)
	panel.scale = Vector2(0.96, 0.96)
	panel.modulate.a = 0.0
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(dim_bg, "color", Color(0.08, 0.06, 0.05, 0.56), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(panel, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func hide_view() -> void:
	if not visible or _closing:
		return
	_closing = true
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(dim_bg, "color", Color(0.08, 0.06, 0.05, 0.0), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(panel, "scale", Vector2(0.97, 0.97), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(panel, "modulate:a", 0.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tween.finished
	visible = false
	panel.scale = Vector2.ONE
	panel.modulate.a = 1.0
	_closing = false
	closed.emit()


func set_next_enabled(enabled: bool) -> void:
	next_button.visible = enabled


func _load_image(postcard: Dictionary) -> void:
	image_rect.texture = null
	placeholder.visible = true

	var image_path := str(postcard.get("image_path", postcard.get("imagePath", "")))
	if image_path != "" and FileAccess.file_exists(image_path):
		var image := Image.new()
		if image.load(image_path) == OK:
			image_rect.texture = ImageTexture.create_from_image(image)
			placeholder.visible = false
			return

	var image_url := str(postcard.get("image_url", postcard.get("imageUrl", "")))
	if image_url.begins_with("data:image/png;base64,"):
		var raw := Marshalls.base64_to_raw(image_url.substr(len("data:image/png;base64,")))
		if raw.size() > 0:
			var img := Image.new()
			if img.load_png_from_buffer(raw) == OK:
				image_rect.texture = ImageTexture.create_from_image(img)
				placeholder.visible = false
				return

	placeholder.text = "图像还在显影"


func _on_dim_bg_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		hide_view()


func _fill_debug_image_meta(postcard: Dictionary) -> void:
	if not OS.is_debug_build():
		debug_image_meta.visible = false
		return
	var requested := str(postcard.get("requested_image_size", "")).strip_edges()
	var effective := str(postcard.get("effective_image_size", "")).strip_edges()
	var used_fallback := bool(postcard.get("used_size_fallback", false))
	if requested == "" and effective == "":
		debug_image_meta.visible = false
		return
	debug_image_meta.visible = true
	debug_image_meta.text = "调试：请求 %s / 实际 %s%s" % [
		requested if requested != "" else "未知",
		effective if effective != "" else "未知",
		" / 已降级" if used_fallback else "",
	]
