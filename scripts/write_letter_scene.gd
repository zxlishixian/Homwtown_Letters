extends Control

@onready var letter_input: TextEdit = %LetterInput
@onready var place_input: LineEdit = %PlaceInput
@onready var mood_input: LineEdit = %MoodInput
@onready var suggestion_input: LineEdit = %SuggestionInput
@onready var btn_send: Button = %BtnSend
@onready var status_label: Label = %StatusLabel
@onready var recent_letters: VBoxContainer = %RecentLetters


func _ready() -> void:
	btn_send.pressed.connect(_on_send)
	GameState.state_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	for child in recent_letters.get_children():
		child.queue_free()

	for letter in GameState.letters.slice(0, mini(GameState.letters.size(), 6)):
		var panel := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#F7F5EF")
		sb.border_color = Color("#A8D5BA")
		sb.border_width_left = 1
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
		sb.corner_radius_top_left = 12
		sb.corner_radius_top_right = 12
		sb.corner_radius_bottom_left = 12
		sb.corner_radius_bottom_right = 12
		sb.content_margin_left = 12
		sb.content_margin_top = 10
		sb.content_margin_right = 12
		sb.content_margin_bottom = 10
		panel.add_theme_stylebox_override("panel", sb)

		var label := Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_color_override("font_color", Color("#35291F"))
		label.text = "%s\n%s" % [
			letter.get("text", ""),
			letter.get("timestamp", ""),
		]
		panel.add_child(label)
		recent_letters.add_child(panel)


func _on_send() -> void:
	var text := letter_input.text.strip_edges()
	if text == "":
		status_label.text = "先写下一些话，再寄给过去的自己。"
		return

	btn_send.disabled = true
	status_label.text = "寄信中……"
	var result := await ApiClient.save_letter({
		"text": text,
		"recommended_place": place_input.text,
		"mood": mood_input.text,
		"suggestion": suggestion_input.text,
	})
	btn_send.disabled = false

	if result.get("ok", false):
		letter_input.text = ""
		place_input.text = ""
		mood_input.text = ""
		suggestion_input.text = ""
		status_label.text = "已经替你把信收好，之后的明信片会慢慢回应。"
	else:
		status_label.text = result.get("error", "这封信没能寄出去。")
