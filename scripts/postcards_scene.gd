extends Control

@onready var filter_input: LineEdit = %FilterInput
@onready var count_label: Label = %CountLabel
@onready var card_grid: GridContainer = %CardGrid
@onready var empty_hint: Label = %EmptyHint
@onready var detail_view: Control = %PostcardDetailView

var _card_scene := preload("res://scenes/components/PostcardCard.tscn")
var _all_postcards: Array = []


func _ready() -> void:
	filter_input.text_changed.connect(_apply_filter)
	GameState.state_changed.connect(_refresh)
	detail_view.set_next_enabled(false)
	_refresh()


func _refresh() -> void:
	_all_postcards = GameState.collected_postcards.duplicate()
	_apply_filter(filter_input.text)


func _apply_filter(text: String) -> void:
	for child in card_grid.get_children():
		child.queue_free()

	var filtered: Array = []
	for card in _all_postcards:
		if text.strip_edges() == "":
			filtered.append(card)
			continue

		var searchable := "%s %s %s %s %s" % [
			card.get("location", card.get("place", "")),
			card.get("timeOfDay", ""),
			card.get("mood", ""),
			" ".join(card.get("tags", [])),
			card.get("text_content", card.get("body", "")),
		]
		if searchable.containsn(text):
			filtered.append(card)

	count_label.text = "%d 张明信片" % filtered.size()
	empty_hint.visible = filtered.is_empty()

	for card in filtered:
		var card_view := _card_scene.instantiate()
		card_grid.add_child(card_view)
		card_view.configure(card, "grid")
		card_view.set_interactive(true)
		card_view.postcard_pressed.connect(func(postcard: Dictionary): detail_view.show_postcard(postcard))
