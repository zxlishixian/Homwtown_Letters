extends Control

signal postcard_selected(postcard: Dictionary)

@onready var cards_layer: Control = %CardsLayer
@onready var empty_label: Label = %EmptyLabel

var _card_scene: PackedScene = preload("res://scenes/components/PostcardCard.tscn")
var _postcards: Array = []
var _card_states: Dictionary = {}
var _z_counter: int = 0


func set_postcards(postcards: Array) -> void:
	var previous_ids: Dictionary = {}
	for postcard in _postcards:
		previous_ids[str(postcard.get("id", ""))] = true

	_postcards = postcards.duplicate(true)
	for child in cards_layer.get_children():
		child.queue_free()

	var current_ids: Dictionary = {}
	for postcard in _postcards:
		current_ids[str(postcard.get("id", ""))] = true
	for card_id in _card_states.keys():
		if not current_ids.has(card_id):
			_card_states.erase(card_id)

	empty_label.visible = _postcards.is_empty()
	if _postcards.is_empty():
		return

	var layout_cards: Array = _postcards.duplicate()
	layout_cards.reverse()
	for index in range(layout_cards.size()):
		var postcard: Dictionary = layout_cards[index]
		var card: PostcardCard = _card_scene.instantiate()
		var card_id := str(postcard.get("id", ""))
		var state: Dictionary = _card_states.get(card_id, {})
		var is_new: bool = not previous_ids.has(card_id)
		cards_layer.add_child(card)
		card.configure(postcard, "stack")
		card.set_interactive(true)
		card.postcard_pressed.connect(func(p: Dictionary): postcard_selected.emit(p))
		card.drag_started.connect(_on_card_drag_started)
		card.drag_moved.connect(_on_card_drag_moved)
		card.drag_finished.connect(_on_card_drag_finished)

		var target_position: Vector2 = state.get("position", _default_position(index, layout_cards.size(), card.custom_minimum_size))
		var target_rotation := float(state.get("rotation", _default_rotation(index, card_id)))
		_z_counter += 1
		var target_z: int = int(state.get("z", _z_counter))
		card.z_index = target_z
		card.set_resting_rotation(target_rotation)

		if is_new:
			card.animate_entry(target_position, target_rotation, index)
		else:
			card.position = target_position
			card.rotation_degrees = target_rotation

		_card_states[card_id] = {
			"position": target_position,
			"rotation": target_rotation,
			"z": target_z,
		}


func _ready() -> void:
	resized.connect(_on_stack_resized)


func _on_stack_resized() -> void:
	if _postcards.is_empty():
		return
	set_postcards(_postcards)


func _default_position(index: int, total: int, card_size: Vector2) -> Vector2:
	var center: Vector2 = Vector2(size.x * 0.5, size.y * 0.56) - card_size * 0.5
	var layer: float = float(index)
	var spread: float = maxf(1.0, float(total - 1))
	var fan: float = layer - spread * 0.5
	var offset_x: float = fan * 34.0
	var offset_y: float = absf(fan) * 6.0 + layer * 10.0
	return center + Vector2(offset_x, offset_y)


func _default_rotation(index: int, card_id: String) -> float:
	var hash_value: int = abs(card_id.hash())
	var noise: float = float(hash_value % 7) - 3.0
	return clampf((-4.0 + index * 1.4) + noise * 0.55, -5.0, 5.0)


func _on_card_drag_started(card: PostcardCard, postcard: Dictionary) -> void:
	_z_counter += 1
	card.z_index = _z_counter
	cards_layer.move_child(card, cards_layer.get_child_count() - 1)
	var card_id := str(postcard.get("id", ""))
	var state: Dictionary = _card_states.get(card_id, {})
	state["z"] = _z_counter
	_card_states[card_id] = state


func _on_card_drag_moved(card: PostcardCard, postcard: Dictionary, card_position: Vector2) -> void:
	var card_size: Vector2 = card.custom_minimum_size
	var clamped_position: Vector2 = Vector2(
		clampf(card_position.x, 8.0, maxf(8.0, size.x - card_size.x - 8.0)),
		clampf(card_position.y, 8.0, maxf(8.0, size.y - card_size.y - 8.0))
	)
	card.position = clamped_position
	var card_id := str(postcard.get("id", ""))
	var state: Dictionary = _card_states.get(card_id, {})
	state["position"] = clamped_position
	_card_states[card_id] = state


func _on_card_drag_finished(card: PostcardCard, postcard: Dictionary, card_position: Vector2, rotation_degrees: float) -> void:
	var card_size: Vector2 = card.custom_minimum_size
	var settled_position: Vector2 = Vector2(
		clampf(card_position.x, 8.0, maxf(8.0, size.x - card_size.x - 8.0)),
		clampf(card_position.y, 8.0, maxf(8.0, size.y - card_size.y - 8.0))
	)
	card.animate_to_rest(settled_position, rotation_degrees, 0.14)
	var card_id := str(postcard.get("id", ""))
	var state: Dictionary = _card_states.get(card_id, {})
	state["position"] = settled_position
	state["rotation"] = rotation_degrees
	state["z"] = card.z_index
	_card_states[card_id] = state
