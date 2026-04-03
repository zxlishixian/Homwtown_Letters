extends Control


func _ready() -> void:
	var start_button := %StartButton as Button
	start_button.modulate = Color(1, 1, 1, 1)
	start_button.focus_mode = Control.FOCUS_NONE
	start_button.mouse_filter = Control.MOUSE_FILTER_STOP
	start_button.pressed.connect(_on_start_pressed)


func _on_start_pressed() -> void:
	var main_node := get_tree().root.get_node_or_null("Main")
	if main_node != null:
		if main_node.has_method("hide_nav"):
			main_node.hide_nav()
		SceneRouter.goto("onboarding")
		return
	get_tree().change_scene_to_file("res://scenes/Main.tscn")
