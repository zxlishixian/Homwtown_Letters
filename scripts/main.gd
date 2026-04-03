## Main 场景控制器
## 管理顶部导航栏与内容区域切换
extends Control

@onready var header_panel: Control = %HeaderPanel
@onready var content_area: Control = %ContentArea
@onready var btn_mailbox: TextureButton = %BtnMailbox
@onready var btn_write_letter: Button = %BtnWriteLetter
@onready var btn_postcards: Button = %BtnPostcards
@onready var btn_memory: Button = %BtnMemory
@onready var btn_settings: Button = %BtnSettings
@onready var mailbox_button_container: MarginContainer = %MailboxButtonContainer


func _ready() -> void:
	# 注册内容区域到路由器
	SceneRouter.register_content_area(content_area)
	SceneRouter.scene_changed.connect(_on_scene_changed)

	# 按钮信号
	btn_mailbox.pressed.connect(func(): SceneRouter.goto("game"))
	btn_write_letter.pressed.connect(func(): SceneRouter.goto("write_letter"))
	btn_postcards.pressed.connect(func(): SceneRouter.goto("postcards"))
	btn_memory.pressed.connect(func(): SceneRouter.goto("memory"))
	btn_settings.pressed.connect(func(): SceneRouter.goto("settings"))
	btn_mailbox.mouse_entered.connect(func(): _set_mailbox_hover(true))
	btn_mailbox.mouse_exited.connect(func(): _set_mailbox_hover(false))

	# 初始状态：隐藏导航栏，显示标题页
	header_panel.visible = false

	# 根据存档状态决定初始场景
	if GameState.is_initialized:
		header_panel.visible = true
		SceneRouter.goto("game")
	else:
		SceneRouter.goto("title")


func _on_scene_changed(scene_name: String) -> void:
	# 标题页和 onboarding 隐藏导航栏
	var show_nav := scene_name not in ["title", "onboarding"]
	header_panel.visible = show_nav

	# 高亮当前按钮
	_update_nav_highlight(scene_name)


func _update_nav_highlight(scene_name: String) -> void:
	var effective_scene := scene_name
	if scene_name in ["past_self_debug", "memory_write"]:
		effective_scene = "memory"
	if scene_name == "agent_debug":
		effective_scene = "settings"

	var buttons := {
		"write_letter": btn_write_letter,
		"postcards": btn_postcards,
		"memory": btn_memory,
		"settings": btn_settings,
	}
	for key in buttons:
		var btn: Button = buttons[key]
		if key == effective_scene:
			btn.modulate = Color(1.02, 1.0, 0.95, 1)
			btn.add_theme_color_override("font_color", Color("#5E8E73"))
			btn.add_theme_color_override("font_hover_color", Color("#5E8E73"))
			btn.add_theme_color_override("font_pressed_color", Color("#5E8E73"))
		else:
			btn.modulate = Color(1, 1, 1, 0.98)
			btn.add_theme_color_override("font_color", Color("#35515C"))
			btn.add_theme_color_override("font_hover_color", Color("#35515C"))
			btn.add_theme_color_override("font_pressed_color", Color("#35515C"))


func show_nav() -> void:
	header_panel.visible = true


func hide_nav() -> void:
	header_panel.visible = false


func _set_mailbox_hover(hovered: bool) -> void:
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(mailbox_button_container, "scale", Vector2(1.06, 1.06) if hovered else Vector2.ONE, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(btn_mailbox, "modulate", Color(1.0, 1.0, 1.0, 1.0) if hovered else Color(1.0, 1.0, 1.0, 0.96), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
