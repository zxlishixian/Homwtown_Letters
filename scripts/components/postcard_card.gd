class_name PostcardCard
extends Control

signal postcard_pressed(postcard: Dictionary)
signal drag_started(card: Control, postcard: Dictionary)
signal drag_moved(card: Control, postcard: Dictionary, position: Vector2)
signal drag_finished(card: Control, postcard: Dictionary, position: Vector2, rotation_degrees: float)
signal hover_changed(card: Control, hovering: bool)

const MODE_STACK := "stack"
const MODE_GRID := "grid"
const DRAG_THRESHOLD := 14.0
const HOVER_SCALE := Vector2(1.02, 1.02)
const DRAG_SCALE := Vector2(1.05, 1.05)

@onready var shadow: ColorRect = %Shadow
@onready var frame_shell: Control = %FrameShell
@onready var image_container: Control = %ImageContainer
@onready var postcard_image: TextureRect = %PostcardImage
@onready var placeholder: Label = %Placeholder
@onready var title_label: Label = %TitleLabel
@onready var meta_label: Label = %MetaLabel
@onready var summary_label: Label = %SummaryLabel
@onready var interaction: Button = %Interaction

var _postcard: Dictionary = {}
var _mode := MODE_STACK
var _interactive := true
var _pressed := false
var _dragging := false
var _hovered := false
var _press_start_mouse := Vector2.ZERO
var _drag_offset := Vector2.ZERO
var _base_rotation := 0.0


func _ready() -> void:
	pivot_offset = custom_minimum_size * 0.5
	interaction.gui_input.connect(_on_interaction_gui_input)
	interaction.mouse_entered.connect(_on_mouse_entered)
	interaction.mouse_exited.connect(_on_mouse_exited)


func configure(postcard: Dictionary, mode: String = MODE_STACK) -> void:
	_postcard = postcard
	_mode = mode
	_apply_mode()
	_fill_text()
	_load_image()


func set_interactive(enabled: bool) -> void:
	_interactive = enabled
	interaction.disabled = not enabled
	mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE
	interaction.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	if not enabled:
		_hovered = false
		_pressed = false
		_dragging = false
		scale = Vector2.ONE


func get_postcard() -> Dictionary:
	return _postcard


func set_resting_rotation(value: float) -> void:
	_base_rotation = value
	rotation_degrees = value


func get_resting_rotation() -> float:
	return _base_rotation


func animate_entry(target_position: Vector2, target_rotation: float, order_index: int) -> void:
	position = target_position + Vector2(0, -28 - order_index * 4)
	rotation_degrees = target_rotation - 2.5
	modulate.a = 0.0
	scale = Vector2(0.98, 0.98)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "position", target_position, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "rotation_degrees", target_rotation, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func animate_to_rest(target_position: Vector2, target_rotation: float, duration: float = 0.18) -> void:
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "position", target_position, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "rotation_degrees", target_rotation, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_sync_visual_state(duration)


func _apply_mode() -> void:
	if _mode == MODE_GRID:
		custom_minimum_size = Vector2(296, 326)
		frame_shell.custom_minimum_size = Vector2(256, 158)
		image_container.position = Vector2(17, 12)
		image_container.custom_minimum_size = Vector2(200, 98)
		image_container.size = Vector2(200, 98)
		summary_label.visible = true
		summary_label.custom_minimum_size = Vector2(0, 40)
		title_label.add_theme_font_size_override("font_size", 15)
		meta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		shadow.color = Color(0.12, 0.09, 0.06, 0.08)
	else:
		custom_minimum_size = Vector2(324, 332)
		frame_shell.custom_minimum_size = Vector2(256, 158)
		image_container.position = Vector2(17, 12)
		image_container.custom_minimum_size = Vector2(200, 98)
		image_container.size = Vector2(200, 98)
		summary_label.visible = true
		summary_label.custom_minimum_size = Vector2(0, 54)
		title_label.add_theme_font_size_override("font_size", 18)
		meta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		shadow.color = Color(0.12, 0.09, 0.06, 0.1)
	pivot_offset = custom_minimum_size * 0.5


func _fill_text() -> void:
	var location := str(_postcard.get("location", _postcard.get("place", "")))
	var time_of_day := str(_postcard.get("timeOfDay", ""))
	meta_label.text = "%s%s%s" % [
		location,
		" · " if location != "" and time_of_day != "" else "",
		time_of_day,
	]
	title_label.text = str(_postcard.get("title", "无题明信片"))
	var body := str(_postcard.get("text_content", _postcard.get("body", ""))).strip_edges()
	summary_label.text = body if _mode == MODE_STACK else body.left(48) + ("..." if body.length() > 48 else "")


func _load_image() -> void:
	postcard_image.texture = null
	placeholder.visible = true

	var image_path := str(_postcard.get("image_path", _postcard.get("imagePath", "")))
	if image_path != "" and FileAccess.file_exists(image_path):
		var image := Image.new()
		if image.load(image_path) == OK:
			postcard_image.texture = ImageTexture.create_from_image(image)
			placeholder.visible = false
			return

	var image_url := str(_postcard.get("image_url", _postcard.get("imageUrl", "")))
	if image_url.begins_with("data:image/png;base64,"):
		var raw := Marshalls.base64_to_raw(image_url.substr(len("data:image/png;base64,")))
		if raw.size() > 0:
			var img := Image.new()
			if img.load_png_from_buffer(raw) == OK:
				postcard_image.texture = ImageTexture.create_from_image(img)
				placeholder.visible = false
				return

	placeholder.text = "来自过去的画面"


func _on_interaction_gui_input(event: InputEvent) -> void:
	if not _interactive:
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressed = true
			_dragging = false
			_press_start_mouse = get_global_mouse_position()
			_drag_offset = get_global_mouse_position() - global_position
			drag_started.emit(self, _postcard)
			_begin_drag_visual()
			accept_event()
		elif _pressed:
			var should_open := not _dragging
			_pressed = false
			_dragging = false
			_end_drag_visual()
			drag_finished.emit(self, _postcard, position, _base_rotation)
			if should_open:
				postcard_pressed.emit(_postcard)
			accept_event()
	elif event is InputEventMouseMotion and _pressed:
		var current_mouse := get_global_mouse_position()
		if not _dragging and _press_start_mouse.distance_to(current_mouse) >= DRAG_THRESHOLD:
			_dragging = true
		if _dragging:
			global_position = current_mouse - _drag_offset
			drag_moved.emit(self, _postcard, position)
			accept_event()


func _on_mouse_entered() -> void:
	_hovered = true
	hover_changed.emit(self, true)
	if not _dragging and _interactive:
		_sync_visual_state(0.14)


func _on_mouse_exited() -> void:
	_hovered = false
	hover_changed.emit(self, false)
	if not _dragging:
		_sync_visual_state(0.18)


func _begin_drag_visual() -> void:
	var lift_rotation := clampf(_base_rotation * 0.45, -2.2, 2.2)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "scale", DRAG_SCALE, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "rotation_degrees", lift_rotation, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(shadow, "color", Color(0.12, 0.09, 0.06, 0.18), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _end_drag_visual() -> void:
	_sync_visual_state(0.18)


func _sync_visual_state(duration: float) -> void:
	var target_scale := Vector2.ONE
	var target_shadow := Color(0.12, 0.09, 0.06, 0.1 if _mode == MODE_STACK else 0.08)
	if _hovered and _interactive:
		target_scale = HOVER_SCALE
		target_shadow = Color(0.12, 0.09, 0.06, 0.14)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "scale", target_scale, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "rotation_degrees", _base_rotation, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(shadow, "color", target_shadow, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
