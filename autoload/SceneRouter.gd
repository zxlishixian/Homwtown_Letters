## 场景路由管理器
## 负责在 Main 场景的 ContentArea 中切换子场景
extends Node

signal scene_changed(scene_name: String)

# 场景注册表
const SCENES := {
	"title": "res://scenes/TitleScene.tscn",
	"onboarding": "res://scenes/OnboardingScene.tscn",
	"game": "res://scenes/GameScene.tscn",
	"write_letter": "res://scenes/WriteLetterScene.tscn",
	"postcards": "res://scenes/PostcardsScene.tscn",
	"memory": "res://scenes/MemoryScene.tscn",
	"memory_write": "res://scenes/MemoryWriteScene.tscn",
	"past_self_debug": "res://scenes/PastSelfDebugScene.tscn",
	"agent_debug": "res://scenes/AgentDebugScene.tscn",
	"settings": "res://scenes/SettingsScene.tscn",
}

var current_scene_name: String = ""
var _content_area: Control = null


func register_content_area(node: Control) -> void:
	_content_area = node


func goto(scene_name: String) -> void:
	if not SCENES.has(scene_name):
		push_error("SceneRouter: Unknown scene '%s'" % scene_name)
		return
	if _content_area == null:
		push_error("SceneRouter: ContentArea not registered")
		return

	# 清除旧场景
	for child in _content_area.get_children():
		child.queue_free()

	# 加载新场景
	var packed: PackedScene = load(SCENES[scene_name])
	if packed == null:
		push_error("SceneRouter: Failed to load scene '%s'" % scene_name)
		return

	var instance := packed.instantiate()
	_content_area.add_child(instance)
	current_scene_name = scene_name
	scene_changed.emit(scene_name)
