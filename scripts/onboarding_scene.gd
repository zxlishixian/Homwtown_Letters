## Onboarding 页面 — 输入家乡信息并初始化
extends Control

@onready var input_province: LineEdit = %InputProvince
@onready var input_city: LineEdit = %InputCity
@onready var input_county: LineEdit = %InputCounty
@onready var btn_generate: Button = %BtnGenerate
@onready var btn_enter: Button = %BtnEnter
@onready var status_label: Label = %StatusLabel
@onready var preview_panel: VBoxContainer = %PreviewPanel
@onready var preview_name: Label = %PreviewName
@onready var preview_desc: Label = %PreviewDesc
@onready var preview_places: Label = %PreviewPlaces
@onready var preview_culture: Label = %PreviewCulture

var _profile: Dictionary = {}
var _generating := false


func _ready() -> void:
	_apply_field_styles([input_province, input_city, input_county])
	btn_generate.pressed.connect(_on_generate)
	btn_enter.pressed.connect(_on_enter_game)
	btn_enter.disabled = true
	preview_panel.visible = false

	# 填入默认值
	var default_input = SeedData.DEFAULT_HOMETOWN_INPUT
	input_province.text = default_input.province
	input_city.text = default_input.city
	input_county.text = default_input.county


func _apply_field_styles(fields: Array[LineEdit]) -> void:
	for field in fields:
		var normal := StyleBoxFlat.new()
		normal.bg_color = Color("#F7F5EF")
		normal.border_color = Color("#AFCBFF")
		normal.border_width_left = 2
		normal.border_width_top = 2
		normal.border_width_right = 2
		normal.border_width_bottom = 2
		normal.corner_radius_top_left = 12
		normal.corner_radius_top_right = 12
		normal.corner_radius_bottom_left = 12
		normal.corner_radius_bottom_right = 12
		normal.content_margin_left = 12
		normal.content_margin_top = 9
		normal.content_margin_right = 12
		normal.content_margin_bottom = 9

		var focus := normal.duplicate() as StyleBoxFlat
		focus.border_color = Color("#A8D5BA")

		field.add_theme_stylebox_override("normal", normal)
		field.add_theme_stylebox_override("focus", focus)
		field.add_theme_color_override("font_color", Color("#35291F"))
		field.add_theme_color_override("font_placeholder_color", Color("#7A90A8"))
		field.add_theme_color_override("caret_color", Color("#35291F"))


func _on_generate() -> void:
	if _generating:
		return
	_generating = true
	btn_generate.disabled = true
	status_label.text = "正在解析故乡线索……"

	var input := {
		"province": input_province.text.strip_edges(),
		"city": input_city.text.strip_edges(),
		"county": input_county.text.strip_edges(),
	}

	# 调用 API 适配层
	var resolve_result := await ApiClient.resolve_hometown(input)
	if not resolve_result.get("ok", false):
		status_label.text = "故乡解析失败：%s" % resolve_result.get("error", "未知错误")
		_generating = false
		btn_generate.disabled = false
		return

	status_label.text = "正在生成故乡档案……"
	var context: Dictionary = resolve_result.get("data", {})
	var profile_result := await ApiClient.generate_profile(input, context)

	if not profile_result.get("ok", false):
		status_label.text = "档案生成失败：%s" % profile_result.get("error", "未知错误")
		_generating = false
		btn_generate.disabled = false
		return

	_profile = profile_result.get("data", {})
	_show_preview()
	status_label.text = "档案已生成，确认后进入游戏。"
	btn_enter.disabled = false
	_generating = false
	btn_generate.disabled = false


func _show_preview() -> void:
	preview_panel.visible = true
	preview_name.text = _profile.get("hometownName", "未知")
	preview_desc.text = _profile.get("shortDescription", "")

	# 地点列表
	var places: Array = _profile.get("placesForDailyScenes", [])
	var place_names: PackedStringArray = []
	for p in places:
		place_names.append(p.get("name", ""))
	preview_places.text = "日常场景：" + " · ".join(place_names)

	# 文化
	var culture: Array = _profile.get("localCulture", [])
	var culture_text := ""
	for item in culture:
		culture_text += "· " + str(item) + "\n"
	preview_culture.text = culture_text.strip_edges()


func _on_enter_game() -> void:
	if _profile.is_empty():
		return

	var input := {
		"province": input_province.text.strip_edges(),
		"city": input_city.text.strip_edges(),
		"county": input_county.text.strip_edges(),
	}

	status_label.text = "正在进入故乡……"
	btn_enter.disabled = true

	var result := await ApiClient.init_game(input, _profile)
	if not result.get("ok", false):
		status_label.text = "进入失败：%s" % result.get("error", "未知错误")
		btn_enter.disabled = false
		return

	# 兼容两种入口：
	# 1. 作为 Main 的子场景运行时，直接通过 SceneRouter 进入主游戏
	# 2. 作为独立场景运行时，切回 Main，由 Main 根据初始化状态自动进入游戏
	var main_node = get_tree().root.get_node_or_null("Main")
	if main_node != null:
		if main_node.has_method("show_nav"):
			main_node.show_nav()
		SceneRouter.goto("game")
	else:
		get_tree().change_scene_to_file("res://scenes/Main.tscn")
