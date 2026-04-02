## 过去的我画像
## 负责定义长期画像结构，并提供 prompt 上下文与摘要生成
class_name PastSelfProfile


static func empty_profile(current_day: int = 0) -> Dictionary:
	return {
		"generated_day": current_day,
		"memory_count": 0,
		"mature_memory_count": 0,
		"latent_place_affinities": [],
		"sensory_biases": [],
		"emotional_tones": [],
		"time_biases": [],
		"recurring_motifs": [],
		"scene_attention": [],
		"narrative_disposition": [],
		"identity_signals": [],
		"recent_memory_signals": [],
		"scene_type_biases": [],
		"recurring_objects": [],
		"emerging_themes": [],
		"summary": "过去的我还没有明显成形，更多只是一些松散但温柔的故乡印象。",
		"profile_version": "profile_v1",
	}


static func to_prompt_context(past_self_profile: Dictionary) -> String:
	if past_self_profile.is_empty():
		return "过去的我还没有形成明显的人格底色。"
	return (
		"- 长期人物底色：%s\n" % str(past_self_profile.get("summary", ""))
		+ "- 潜在偏爱地点：%s\n" % "、".join(_names_only(past_self_profile.get("latent_place_affinities", [])))
		+ "- 更容易被触动的感官细节：%s\n" % "、".join(_names_only(past_self_profile.get("sensory_biases", [])))
		+ "- 常见情绪底色：%s\n" % "、".join(_names_only(past_self_profile.get("emotional_tones", [])))
		+ "- 容易注意的景物：%s\n" % "、".join(_names_only(past_self_profile.get("scene_attention", [])))
		+ "- 叙述气质：%s\n" % "、".join(_names_only(past_self_profile.get("narrative_disposition", [])))
		+ "- 身份线索：%s\n" % "、".join(_names_only(past_self_profile.get("identity_signals", [])))
		+ "- 最近还在沉淀的新线索：%s" % "、".join(_names_only(past_self_profile.get("recent_memory_signals", [])))
	)


static func build_summary(profile: Dictionary, hometown_profile: Dictionary) -> String:
	var place_names := _names_only(profile.get("latent_place_affinities", []))
	var tones := _names_only(profile.get("emotional_tones", []))
	var senses := _names_only(profile.get("sensory_biases", []))
	var attention := _names_only(profile.get("scene_attention", []))
	var identity := _names_only(profile.get("identity_signals", []))
	var hometown_name := str(hometown_profile.get("hometownName", "故乡"))
	return "%s里的过去的我，慢慢被%s这些地方、%s这些情绪、%s这些感官，以及%s这些身份线索塑形；写到日常时，更容易先注意%s。不要直接复述单条记忆，而要把它们当作长期底色。" % [
		hometown_name,
		"、".join(place_names) if not place_names.is_empty() else "熟悉的日常角落",
		"、".join(tones) if not tones.is_empty() else "轻松安静的情绪",
		"、".join(senses) if not senses.is_empty() else "缓慢的生活气息",
		"、".join(identity) if not identity.is_empty() else "关于家与成长的微小信号",
		"、".join(attention) if not attention.is_empty() else "小地方里的真实细节",
	]


static func _names_only(items: Array) -> PackedStringArray:
	var names: PackedStringArray = []
	for item in items:
		if item is Dictionary:
			names.append(str(item.get("name", "")))
		else:
			names.append(str(item))
	return names
