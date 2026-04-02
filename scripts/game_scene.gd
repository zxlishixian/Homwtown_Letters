extends Control

@onready var postcard_stack: Control = %PostcardStack
@onready var detail_view: Control = %PostcardDetailView
@onready var btn_next_day: Button = %BtnNextDay
@onready var status_line: Label = %StatusLine
@onready var stack_meta: Label = %StackMeta

var _busy := false


func _ready() -> void:
	btn_next_day.pressed.connect(_on_next_day)
	postcard_stack.postcard_selected.connect(_on_postcard_selected)
	detail_view.next_requested.connect(_on_detail_next_requested)
	detail_view.closed.connect(_refresh)
	GameState.state_changed.connect(_refresh)
	detail_view.set_next_enabled(true)
	_refresh()


func _refresh() -> void:
	postcard_stack.set_postcards(GameState.today_postcards)

	var today_count := GameState.today_postcards.size()
	if today_count == 0:
		status_line.text = "桌上还没有新的明信片。"
		stack_meta.text = "推进新一天后，过去的你会把新的画面寄来。"
	else:
		status_line.text = "今天的桌面上有 %d 张明信片。" % today_count
		stack_meta.text = "累计收藏 %d 张，最近一天是第 %d 天。" % [
			GameState.collected_postcards.size(),
			maxi(GameState.current_day, 1),
		]


func _on_postcard_selected(postcard: Dictionary) -> void:
	detail_view.show_postcard(postcard)
	GameState.mark_postcard_viewed(str(postcard.get("id", "")))


func _on_detail_next_requested() -> void:
	if GameState.today_postcards.is_empty():
		detail_view.hide_view()
		return

	var next_postcard: Dictionary = GameState.today_postcards[0]
	detail_view.show_postcard(next_postcard)
	GameState.mark_postcard_viewed(str(next_postcard.get("id", "")))


func _on_next_day() -> void:
	if _busy:
		return
	_busy = true
	btn_next_day.text = "收信中…"
	var result := await ApiClient.next_day()
	btn_next_day.text = "NEXT DAY"
	_busy = false

	if not result.get("ok", false):
		status_line.text = result.get("error", "今天的明信片没有顺利送到。")
	else:
		status_line.text = "新的明信片已经落到桌上。"
