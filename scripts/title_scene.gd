extends Control


func _ready() -> void:
	var start_button := %StartButton as Button
	start_button.modulate = Color(1, 1, 1, 1)
	start_button.focus_mode = Control.FOCUS_NONE
	start_button.mouse_filter = Control.MOUSE_FILTER_STOP
	start_button.pressed.connect(_on_start_pressed)


func _on_start_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/OnboardingScene.tscn")
