## Prompt 模板构建器
## 为 LLM 构造 hometown_profile / daily_scene / postcard 三类 prompt。
## Phase 1 之后：
## - PromptBuilder 主要负责“格式化”；
## - world model / evidence / fusion / generation_context 的主导权在后端；
## - 旧接口保留，用于 backend 不可用时的 fallback。
class_name PromptBuilder


static func _summarize_letters(letters: Array) -> String:
	if letters.is_empty():
		return "无"
	var lines: PackedStringArray = []
	for entry in letters.slice(0, mini(letters.size(), 5)):
		var parts: PackedStringArray = []
		var text := str(entry.get("text", "")).strip_edges()
		if text != "":
			parts.append("信：" + text)
		var place := str(entry.get("recommended_place", "")).strip_edges()
		if place != "":
			parts.append("地点：" + place)
		var mood := str(entry.get("mood", "")).strip_edges()
		if mood != "":
			parts.append("情绪：" + mood)
		var suggestion := str(entry.get("suggestion", "")).strip_edges()
		if suggestion != "":
			parts.append("建议：" + suggestion)
		if not parts.is_empty():
			lines.append("- " + " / ".join(parts))
	return "\n".join(lines)


static func _summarize_past_self_profile(past_self_profile: Dictionary) -> String:
	if past_self_profile.is_empty():
		return "过去的我还没有形成明确的长期底色。"
	return PastSelfProfile.to_prompt_context(past_self_profile)


static func _past_self_voice_prompt_block(past_self_profile: Dictionary, recent_memory_analysis: Array = []) -> String:
	if past_self_profile.is_empty() and recent_memory_analysis.is_empty():
		return (
			"- 画像还很淡：先用朴素、短句、轻微迟疑的第一人称，不要写成标准作文。\n"
			+ "- 口吻像当时的我随手写给未来看的小纸条，而不是旁白或成年人代写。"
		)
	var tones := _profile_names(past_self_profile.get("emotional_tones", []), 4)
	var disposition := _profile_names(past_self_profile.get("narrative_disposition", []), 4)
	var identity := _profile_names(past_self_profile.get("identity_signals", []), 4)
	var attention := _profile_names(past_self_profile.get("scene_attention", []), 5)
	var sensory := _profile_names(past_self_profile.get("sensory_biases", []), 4)
	var recent_bits: Array = []
	for item in recent_memory_analysis.slice(0, mini(recent_memory_analysis.size(), 3)):
		if item is Dictionary:
			var summary := str(item.get("summary", "")).strip_edges()
			if summary != "":
				recent_bits.append(summary)
	var lines: PackedStringArray = []
	lines.append("- 说话的人不是泛用小孩，而是“过去的我”：用下面画像决定口吻、关注点和反应。")
	if not disposition.is_empty():
		lines.append("- 句子气质更接近：%s。" % "、".join(disposition))
	if not tones.is_empty():
		lines.append("- 情绪底色更接近：%s；情绪要压在小动作里，不要直接升华。" % "、".join(tones))
	if not identity.is_empty():
		lines.append("- 身份线索会影响自称和反应：%s；只能变成细小行为，不要解释身份。" % "、".join(identity))
	if not attention.is_empty():
		lines.append("- 过去的我会先注意：%s；正文至少选一个写成亲眼看到的细节。" % "、".join(attention))
	if not sensory.is_empty():
		lines.append("- 感官偏好：%s；可以变成风、热、水汽、声音、手感等一句短反应。" % "、".join(sensory))
	if not recent_bits.is_empty():
		lines.append("- 近期记忆只作为口吻影子：%s；不要复述原事。" % "；".join(_trim_text_list(recent_bits, 3, 24)))
	lines.append("- 正文每一句都要像这个“过去的我”会写的话，允许停顿、笨拙、没说完；不要像 AI 总结出的漂亮日记。")
	return "\n".join(lines)


static func _profile_names(items: Array, limit: int) -> PackedStringArray:
	var names: PackedStringArray = []
	for item in items:
		var text := ""
		if item is Dictionary:
			text = str(item.get("name", "")).strip_edges()
		else:
			text = str(item).strip_edges()
		if text != "" and not names.has(text):
			names.append(text)
		if names.size() >= limit:
			break
	return names


static func _summarize_image_memories(image_memory_refs: Array) -> String:
	if image_memory_refs.is_empty():
		return "无"
	var lines: PackedStringArray = []
	for item in image_memory_refs:
		if not item is Dictionary:
			continue
		var parts: PackedStringArray = []
		var path := str(item.get("path", "")).strip_edges()
		if path != "":
			parts.append("图片路径：" + path)
		var summary := str(item.get("summary", "")).strip_edges()
		if summary != "":
			parts.append("记忆内容：" + summary)
		var clues: Array = item.get("visual_clues", [])
		if clues is Array and not clues.is_empty():
			parts.append("视觉线索：" + "、".join(clues))
		var places: Array = item.get("place_candidates", [])
		if places is Array and not places.is_empty():
			parts.append("地点可能：" + "、".join(places))
		if not parts.is_empty():
			lines.append("- " + " / ".join(parts))
	return "\n".join(lines) if not lines.is_empty() else "无"


static func memory_analysis_prompt(memory: Dictionary, hometown_profile: Dictionary = {}, current_profile: Dictionary = {}) -> String:
	var profile_context := PastSelfProfile.to_prompt_context(current_profile) if not current_profile.is_empty() else "过去的我还没有成形。"
	var scene_names: PackedStringArray = []
	for item in hometown_profile.get("placesForDailyScenes", []):
		scene_names.append(str(item.get("name", "")))
	return (
		"你要为《故乡来信》分析一条玩家记忆，并输出结构化 JSON。不要写散文，不要写解释，只输出 JSON。\n"
		+ "故乡信息：\n"
		+ "- 故乡：%s\n" % str(hometown_profile.get("hometownName", "故乡"))
		+ "- 场景地点候选：%s\n" % "、".join(scene_names)
		+ "\n当前已经形成的过去画像：\n%s\n" % profile_context
		+ "\n原始记忆输入：\n"
		+ "- text: %s\n" % str(memory.get("text", "")).strip_edges()
		+ "- tags: %s\n" % "、".join(memory.get("tags", []))
		+ "- keywords: %s\n" % "、".join(memory.get("keywords", []))
		+ "- location_hint: %s\n" % str(memory.get("location_hint", "")).strip_edges()
		+ "- emotion_hint: %s\n" % str(memory.get("emotion_hint", "")).strip_edges()
		+ "- image: %s\n" % str(memory.get("optional_image", "")).strip_edges()
		+ "- video: %s\n" % str(memory.get("optional_video", "")).strip_edges()
		+ "- audio: %s\n" % str(memory.get("optional_audio", "")).strip_edges()
		+ "\n请输出 JSON：\n"
		+ '{\n'
		+ '  "summary": string,\n'
		+ '  "scene_type": string,\n'
		+ '  "sensory": string[],\n'
		+ '  "emotion": string[],\n'
		+ '  "narrative_tone": string[],\n'
		+ '  "objects": string[],\n'
		+ '  "people": string[],\n'
		+ '  "place_candidates": string[],\n'
		+ '  "identity_signals": string[],\n'
		+ '  "visual_clues": string[],\n'
		+ '  "memory_weight": number,\n'
		+ '  "explicitness": number\n'
		+ '}\n'
		+ "\n要求：\n"
		+ "- 语言为简体中文\n"
		+ "- summary 用 1 句话概括这条记忆真正留下了什么\n"
		+ "- scene_type 例如 lake/street/school/shopfront/home/alley/bridge/daily_scene\n"
		+ "- sensory 填感官线索，例如水汽、热气、风、塑料椅子摩擦声、冰柜嗡嗡声\n"
		+ "- emotion 填真正的情绪底色，例如轻松、安心、想靠近、拘谨、安静\n"
		+ "- narrative_tone 填叙述气质，例如平静、克制、轻快、细小、直接\n"
		+ "- objects / people / place_candidates 要尽量具体\n"
		+ "- identity_signals 填这条记忆对“过去的我”长期画像有帮助的身份线索，例如总爱站在湖边、不爱说话、会先注意小店和校门\n"
		+ "- visual_clues 填未来生成画面时有用的视觉细节\n"
		+ "- memory_weight 取 0.0 到 1.0，表示这条记忆未来可能对人格底色的重要程度\n"
		+ "- explicitness 取 0.0 到 1.0，表示这条记忆是否非常直白；越直白越不应该马上显性复述\n"
		+ "- 不要机械复述原文，要真正读懂后再提炼\n"
	)


static func hometown_profile_prompt(input: Dictionary, context: Dictionary) -> String:
	var landmarks: Array = context.get("landmarks", [])
	var culture_kw: Array = context.get("cultureKeywords", [])
	var scenery: Array = context.get("sceneryTraits", [])
	var customs: Array = context.get("customs", [])
	var atmosphere: Array = context.get("atmosphereStyle", [])

	return (
		"你要为一个中文治愈系网页游戏生成结构化故乡档案。\n"
		+ "用户故乡输入：\n"
		+ "- 省份：%s\n" % input.get("province", "")
		+ "- 城市：%s\n" % input.get("city", "")
		+ "- 区县：%s\n" % input.get("county", "")
		+ "\n服务层已解析到的故乡上下文：\n"
		+ "- 地理气质：%s\n" % context.get("geographicIdentity", "")
		+ "- 地标：%s\n" % "、".join(landmarks)
		+ "- 文化关键词：%s\n" % "、".join(culture_kw)
		+ "- 风景特征：%s\n" % "、".join(scenery)
		+ "- 习俗/饮食/方言线索：%s\n" % "、".join(customs)
		+ "- 氛围风格：%s\n" % "、".join(atmosphere)
		+ "\n请直接输出 JSON，不要使用 markdown 代码块。JSON 字段必须包含：\n"
		+ '{\n'
		+ '  "hometownName": string,\n'
		+ '  "province": string,\n'
		+ '  "city": string,\n'
		+ '  "county": string,\n'
		+ '  "shortDescription": string,\n'
		+ '  "atmosphereKeywords": string[],\n'
		+ '  "landmarks": string[],\n'
		+ '  "placesForDailyScenes": [{"name": string, "kind": string, "description": string, "unlockHint": string}],\n'
		+ '  "localCulture": string[],\n'
		+ '  "dialectHints": string[],\n'
		+ '  "postcardThemes": string[],\n'
		+ '  "visualStyleHints": string[],\n'
		+ '  "memoryTags": string[]\n'
		+ '}\n'
		+ "\n要求：\n"
		+ "- 语言为简体中文\n"
		+ "- 风格清爽、自然、像夏天的小城日常\n"
		+ "- placesForDailyScenes 输出 5 到 8 个\n"
		+ "- landmarks 至少 5 个\n"
		+ "- postcardThemes 输出 8 到 12 个\n"
		+ "- visualStyleHints 请偏向 bright summer daytime、small town in southern China、lake side、pixel art 2D RPG、light and fresh atmosphere、daily life scene、soft sunlight、gentle breeze\n"
		+ "- 不要悬浮空话，要像真实故乡日常"
	)


static func daily_scene_prompt(profile: Dictionary, day_index: int, action: Dictionary, letters: Array, past_self_profile: Dictionary, pending_intent: Dictionary = {}) -> String:
	var places: Array = profile.get("placesForDailyScenes", [])
	var place_names: PackedStringArray = []
	for p in places:
		place_names.append(p.get("name", ""))
	var atmo: Array = profile.get("atmosphereKeywords", [])
	var dialect: Array = profile.get("dialectHints", [])
	var themes: Array = profile.get("postcardThemes", [])
	var letter_context := _summarize_letters(letters)
	var memory_context := _summarize_past_self_profile(past_self_profile)
	var pending_intent_context := _pending_intent_prompt_context(pending_intent)

	return (
		"你在生成《故乡来信》的第 %d 天内容。故乡档案如下：\n" % day_index
		+ "- 故乡：%s\n" % profile.get("hometownName", "")
		+ "- 简述：%s\n" % profile.get("shortDescription", "")
		+ "- 场景地点：%s\n" % "、".join(place_names)
		+ "- 氛围关键词：%s\n" % "、".join(atmo)
		+ "- 方言提示：%s\n" % "、".join(dialect)
		+ "- 明信片主题：%s\n" % "、".join(themes)
		+ "\n玩家写给过去自己的信件：\n%s\n" % letter_context
		+ "\n当前待实现的行为意图：\n%s\n" % pending_intent_context
		+ "\n过去的我被长期记忆塑造出的底色：\n%s\n" % memory_context
		+ "\n玩家今天的小动作：\n"
		+ "- 选择：%s\n" % str(action.get("label", "没有特别选择"))
		+ "- 提示：%s\n" % str(action.get("prompt", "让故乡自己慢慢发生"))
		+ "\n请输出 JSON：\n"
		+ '{\n'
		+ '  "weather": string,\n'
		+ '  "season": string,\n'
		+ '  "timeOfDay": string,\n'
		+ '  "currentPlace": string,\n'
		+ '  "mood": string,\n'
		+ '  "eventSummary": string,\n'
		+ '  "culturalSnippet": string,\n'
		+ '  "imagePrompt": string\n'
		+ '}\n'
		+ "\n要求：\n"
		+ "- 语言为简体中文\n"
		+ "- currentPlace 必须来自给定场景地点\n"
		+ "- eventSummary 18 到 45 个汉字\n"
		+ "- 如果存在 pending_intent，今天必须优先把它实现成真实行为，而不是只在文字里提一句想做什么\n"
		+ "- 如果 pending_intent.type = visit_place，则 currentPlace 必须优先使用 pending_intent.target，并让 eventSummary 写成“我真的去了那里”而不是“我想去看看”\n"
		+ "- 玩家写过的信不是气氛材料，而是未来行为约束；不要把它处理成轻微提及\n"
		+ "- 长期记忆只应潜移默化影响语气、关注点、景物偏好与情绪底色，不要直接复述单条记忆\n"
		+ "- 新近记忆不要立刻显性出现，要更像沉在心里的旧影子\n"
		+ "- eventSummary 必须具体，像真实一天里发生的小事，避免抽象抒情\n"
		+ "- imagePrompt 用中文，内容要适合生成明亮夏天白天的小镇像素风 2D RPG 场景，不是单纯风景插画\n"
		+ "- imagePrompt 里要强调 bright summer daytime、small town in southern China、lake side、pixel art 2D RPG、light and fresh atmosphere、daily life scene、soft sunlight、gentle breeze\n"
		+ "- imagePrompt 必须优先上午、中午、下午，不要夜晚、深傍晚、暗色灯光场景\n"
		+ "- imagePrompt 里至少写出两个具体县城元素，例如湖边护栏、小船、湖边台阶、南方绿植、小卖部冰柜、电线杆电线、学校门口横幅、塑料椅子、小摊\n"
		+ "- imagePrompt 里要有人在自然活动，例如小孩在走、有人买东西、有人坐着，但不要摆拍\n"
		+ "- 不要写 oil painting、vintage、sepia、cinematic lighting，也不要写 chibi、cute style、cartoon style、写实人物比例、摄影镜头感、风景画构图、怀旧伤感滤镜\n"
		+ "- 情绪不要夸张，不要浪漫化爱情"
	)


static func _pending_intent_prompt_context(pending_intent: Dictionary) -> String:
	if pending_intent.is_empty():
		return "无"
	return (
		"- type: %s\n" % str(pending_intent.get("type", "")) +
		"- target: %s\n" % str(pending_intent.get("target", "")) +
		"- time_hint: %s\n" % str(pending_intent.get("time_hint", "")) +
		"- status: %s" % str(pending_intent.get("status", ""))
	)


static func postcard_prompt(profile: Dictionary, current_place: String, mood: String,
		weather: String, time_of_day: String, event_summary: String, image_prompt: String,
		letters: Array = [], past_self_profile: Dictionary = {}, retrieval_bundle: Dictionary = {}, image_memory_refs: Array = [], selected_scene: Dictionary = {}, recent_memory_analysis: Array = []) -> String:
	var atmo: Array = profile.get("atmosphereKeywords", [])
	var letter_context := _summarize_letters(letters)
	var memory_context := _summarize_past_self_profile(past_self_profile)
	var voice_context := _past_self_voice_prompt_block(past_self_profile, recent_memory_analysis)
	var retrieval_context := RetrievalLayer.bundle_to_prompt_context(retrieval_bundle)
	var image_memory_context := _summarize_image_memories(image_memory_refs)
	var scene_context := _selected_scene_text_prompt_block(selected_scene)

	return (
		"请为《故乡来信》生成一张明信片文案。背景：\n"
		+ "- 故乡：%s\n" % profile.get("hometownName", "")
		+ "- 地点：%s\n" % current_place
		+ "- 心情：%s\n" % mood
		+ "- 天气：%s\n" % weather
		+ "- 时段：%s\n" % time_of_day
		+ "- 今日事件：%s\n" % event_summary
		+ "- 图像提示：%s\n" % image_prompt
		+ "- 故乡关键词：%s\n" % "、".join(atmo)
		+ "- 玩家信件：\n%s\n" % letter_context
		+ "- 过去的我长期形成的人格底色：\n%s\n" % memory_context
		+ "- 过去的我口吻锚点：\n%s\n" % voice_context
		+ "- 带图片的记忆参考：\n%s\n" % image_memory_context
		+ "- 真实地点资料与场景证据：\n%s\n" % retrieval_context
		+ "- 今天采样到的生活场景：\n%s\n" % scene_context
		+ "\n请输出 JSON：\n"
		+ '{\n'
		+ '  "title": string,\n'
		+ '  "body": string,\n'
		+ '  "tags": string[],\n'
		+ '  "imagePrompt": string\n'
		+ '}\n'
		+ "\n要求：\n"
		+ "- 标题不超过 14 个字\n"
		+ "- 正文必须是 3 到 5 句话\n"
		+ "- 每句话尽量不超过 15 个字，尽量用短句\n"
		+ "- 使用第一人称“我”，年龄感、说话方式和注意力必须服从“过去的我口吻锚点”；画像不足时才像小学生随手记\n"
		+ "- 正文要像过去的我真的会写出来的短句，不要像通用童年明信片，不要像模型在模仿“小孩口吻”\n"
		+ "- 不是回忆，不是总结，不是长大后回头看，而是“我现在正在这个场景里”\n"
		+ "- 今天抽到的 selected_scene 是正文的第一事实源，正文必须先围绕这个生活场景展开，不能退回成泛化地点日记\n"
		+ "- scene name、scene summary、scene_type、primary_place、secondary_places、visual_elements、sensory 都是正文主骨架；天气、时段、情绪只允许辅助润色，不能取代 scene 成为主事实\n"
		+ "- 正文必须写成“我正在这个生活场景里”，动作、观察和细节都要来自当前 scene，不要写成任何地点都能套用的泛化日记\n"
		+ "- 如果 selected_scene 是小店街，就写小店、招牌、摊位、校门口人流；如果是小潭，就写小路、树影、水边、小潭；如果是大坝边，就写大坝、护栏、路边和水面关系\n"
		+ "- 语气要简单、口语、轻松，允许有点重复，允许表达不完美\n"
		+ "- 必须写出至少一个具体行为，例如去了、买了、看见了、站了一会儿、坐了一下\n"
		+ "- 必须出现至少一个来自当前 scene 的具体细节，例如小店门口、校门边、树影下、小潭边、水很凉、放学人声、招牌、摊位\n"
		+ "- 必须出现至少一个当前 scene 内部的具体场景片段，不要只写大地点名或天气\n"
		+ "- 真实地点资料、场景证据、本地资料、检索摘要只供你理解场景，绝对不能作为正文里的词或句子出现\n"
		+ "- 正文禁止出现“本地事实、本地资料、视觉特征、视觉线索、生活线索、生活气息、检索摘要、资料摘要、证据、地理气质、地点背景来自”等内部标签\n"
		+ "- 正文不能解释资料来源，不能写“属于某地的日常生活场景”这类说明句；只能写孩子亲眼看到、亲手做了什么\n"
		+ "- 如果给了图片记忆参考，imagePrompt 必须优先参考图片中的场景、构图、环境元素和色彩氛围，再融合文本补充\n"
		+ "- imagePrompt 必须明确按横向明信片插图来组织画面，优先 16:9 landscape 构图\n"
		+ "- 信件可以较明确地影响今日主题，但长期记忆只能隐约影响关注点、语气和细节选择\n"
		+ "- 不要直接复述玩家原始记忆，不要像立刻触发剧情\n"
		+ "- 正文要像过去的我当天随手写下来的，不要像成年人回忆童年，也不要像旁白代替过去的我解释自己\n"
		+ "- 每张明信片至少要有一处“只有这个过去的我会注意/会这样说”的细节或反应\n"
		+ "- 禁止抽象总结，禁止情绪升华，禁止“让我想起、很有意义、仿佛、像小时候”这类结构\n"
		+ "- 禁止使用抽象文学表达，避免“时光、记忆、流淌、岁月、唤醒、交织”这类词\n"
		+ "- 不要写散文腔，不要像诗句，不要故作深沉\n"
		+ "- 不要重复事件摘要原句\n"
		+ "- 避免落入固定小日记模板，不要只是“今天在某地，天气很好，我看见了什么”；必须让人一眼看出这是哪一个 selected_scene。"
	)


static func postcard_prompt_from_context(profile: Dictionary, daily: Dictionary, letters: Array,
		generation_context: Dictionary, image_memory_refs: Array = []) -> String:
	# 新主路径：消费后端 generation_context，再兼容映射到现有 postcard prompt 结构。
	var text_context: Dictionary = generation_context.get("text_context", {})
	var retrieval_bundle := _generation_context_to_retrieval_bundle(generation_context)
	var selected_scene := _selected_scene_from_generation_context(generation_context)
	return postcard_prompt(
		profile,
		str(text_context.get("current_place", daily.get("currentPlace", ""))),
		str(daily.get("mood", "")),
		str(daily.get("weather", "")),
		str(daily.get("timeOfDay", "")),
		str(daily.get("eventSummary", "")),
		str(daily.get("imagePrompt", "")),
		letters,
		text_context.get("past_self_profile", {}),
		retrieval_bundle,
		image_memory_refs,
		selected_scene,
		text_context.get("recent_memory_analysis", []),
	)


static func _selected_scene_text_prompt_block(selected_scene: Dictionary) -> String:
	if selected_scene.is_empty():
		return "无明确 scene；只能退回一般地点日常。"
	var lines: PackedStringArray = []
	var scene_name := str(selected_scene.get("name", "")).strip_edges()
	var scene_type := str(selected_scene.get("scene_type", "")).strip_edges()
	var primary_place := str(selected_scene.get("primary_place", "")).strip_edges()
	var secondary_places: Array = selected_scene.get("secondary_places", [])
	var summary := str(selected_scene.get("summary", "")).strip_edges()
	var visual_elements: Array = selected_scene.get("visual_elements", [])
	var sensory: Array = selected_scene.get("sensory", [])
	if scene_name != "":
		lines.append("- scene name: %s" % scene_name)
	if scene_type != "":
		lines.append("- scene type: %s" % scene_type)
	if primary_place != "":
		lines.append("- primary place: %s" % primary_place)
	if not secondary_places.is_empty():
		lines.append("- secondary places: %s" % "、".join(_trim_text_list(secondary_places, 4, 12)))
	if summary != "":
		lines.append("- scene summary: %s" % summary)
	if not visual_elements.is_empty():
		lines.append("- visual elements: %s" % "、".join(_trim_text_list(visual_elements, 6, 10)))
	if not sensory.is_empty():
		lines.append("- sensory: %s" % "、".join(_trim_text_list(sensory, 4, 10)))
	lines.append("- 写正文时，必须把上面的 scene 当成今天正在发生的具体生活瞬间。")
	return "\n".join(lines)


static func image_generation_prompt(profile: Dictionary, daily: Dictionary, postcard_text: Dictionary,
		past_self_profile: Dictionary = {}, retrieval_bundle: Dictionary = {}, image_memory_refs: Array = []) -> String:
	var visual_hints: Array = profile.get("visualStyleHints", [])
	var place_name := str(daily.get("currentPlace", postcard_text.get("location", "故乡")))
	var title := str(postcard_text.get("title", ""))
	var profile_context := _summarize_past_self_profile(past_self_profile)
	var retrieval_context := RetrievalLayer.bundle_to_prompt_context(retrieval_bundle)
	var image_memory_context := _summarize_image_memories(image_memory_refs)
	return (
		"请生成一段用于图像模型的中文场景提示词，用来画《故乡来信》的明信片插图。\n"
		+ "- 地点：%s\n" % place_name
		+ "- 标题：%s\n" % title
		+ "- 今日天气：%s\n" % str(daily.get("weather", ""))
		+ "- 今日时段：%s\n" % str(daily.get("timeOfDay", ""))
		+ "- 今日心情：%s\n" % str(daily.get("mood", ""))
		+ "- 长期人物底色：\n%s\n" % profile_context
		+ "- 图片记忆参考：\n%s\n" % image_memory_context
		+ "- 真实场景资料：\n%s\n" % retrieval_context
		+ "- 视觉风格提示：%s\n" % "、".join(visual_hints)
		+ "要求：\n"
		+ "- 以今天采样到的生活场景为主，不要让地点名或旧模板反客为主\n"
		+ "- 画面必须是 pixel art 2D RPG 场景，不是单张风景插画，不是旅游海报\n"
		+ "- 构图必须适合横向明信片：wide horizontal postcard composition，不要正方形主体构图\n"
		+ "- 使用 low resolution 的低分辨率像素风，像 16-bit / 32-bit 时代的清晰像素块，不要高精细纹理\n"
		+ "- 时间必须优先是上午、中午、下午，保持 bright summer daytime；不要夜晚、不要深傍晚、不要暗色灯光场景\n"
		+ "- 这是一张横向明信片插图，必须使用 16:9 landscape 构图，让主体尽量处于中景或画面中部，避免关键对象贴边\n"
		+ "- 人物只能是画面里的小比例点缀，轮廓简单、存在感低，禁止 chibi、禁止大头娃娃、禁止明显可爱化设计\n"
		+ "- 场景必须像可进入的游戏世界，要有可行走路径、建筑入口或可互动空间，并有前景、中景、背景层次\n"
		+ "- 画面重点是环境，不是人物；优先表现今天这个 scene 自己的路面结构、门口、街道、岸边、树影、台阶或店铺，不要自动回到固定题材\n"
		+ "- 主要景物要横向铺开，不要只把重点堆在画面中间一小块，避免进入明信片时看不完整\n"
		+ "- 如果提供了图片记忆参考，请优先参考该图片里的场景构图、环境元素、物体关系和色彩氛围；先服从图片，再用文本与外部资料补充时间、动作和地点细节\n"
		+ "- 图片记忆不是普通附件，不能忽略；要让最终画面和图片里的环境证据明显相关\n"
		+ "- 画面里要有自然的人物行为：小孩在走或玩、有人买东西、有人坐着，人物要融入日常，不要摆拍\n"
		+ "- 优先还原局部空间的地貌、植被、建筑、街道尺度、空气感和生活痕迹，而不是固定的风景母题\n"
		+ "- 长期记忆只应轻微影响取景偏好和氛围，不要变成超现实拼贴\n"
		+ "- 画面风格必须是 clean pixel art，像 2D RPG style 游戏场景，像素块清楚，不要模糊，不要油画笔触，不要照片纹理\n"
		+ "- 色彩要明亮但不过饱和，使用柔和蓝天、淡绿树叶、软阳光和清爽空气，保持 light and fresh atmosphere，避免鲜艳卡通色\n"
		+ "- 氛围是轻松、清爽、无忧无虑的 daily life scene，要像当时正在发生的普通夏天白天，不要怀旧伤感\n"
		+ "- 可以参考 Stardew Valley 和 To The Moon 的游戏场景组织方式，但整体情绪必须更明亮、更小清新、更像童年夏天\n"
		+ "- 不要使用 chibi、cute style、cartoon style、oil painting、vintage、sepia、cinematic lighting、film grain、old postcard stain、摄影镜头语言、广角风景构图、夜晚怀旧灯光\n"
	)


static func image_generation_prompt_from_context(profile: Dictionary, daily: Dictionary, postcard_text: Dictionary,
		generation_context: Dictionary, image_memory_refs: Array = []) -> String:
	# 新主路径：消费后端 generation_context。
	# Phase 2.3.3 让 selected_scene 成为图像生成的第一语义：
	# 先确定“今天是哪一个生活瞬间”，再让 evidence 去补真实性细节。
	var text_context: Dictionary = generation_context.get("text_context", {})
	var retrieval_bundle := _generation_context_to_retrieval_bundle(generation_context)
	var base_prompt := image_generation_prompt(
		profile,
		daily,
		postcard_text,
		text_context.get("past_self_profile", {}),
		retrieval_bundle,
		image_memory_refs,
	)
	var scene_block := _scene_context_prompt_block(generation_context)
	var visual_block := _visual_evidence_prompt_block(generation_context)
	if scene_block == "" and visual_block == "":
		return base_prompt
	var blocks: PackedStringArray = []
	if scene_block != "":
		blocks.append(scene_block)
	if visual_block != "":
		blocks.append(visual_block)
	return "\n".join(blocks) + "\n" + base_prompt


static func _generation_context_to_retrieval_bundle(generation_context: Dictionary) -> Dictionary:
	# 兼容桥接函数：
	# 在 Phase 1 里让 generation_context 能喂给旧 prompt 结构；
	# 这里不是新的主业务模型，只是为了保持现有前端生成链稳定。
	var text_context: Dictionary = generation_context.get("text_context", {})
	var image_context: Dictionary = generation_context.get("image_context", {})
	var prompt_context: Dictionary = generation_context.get("prompt_context", {})
	var base_profile: Dictionary = text_context.get("base_profile", {})
	var current_scene: Array = text_context.get("current_scene_evidence", [])
	var nearby_scene: Array = text_context.get("nearby_scene_evidence", [])
	var remote_text_snippets: Array = []
	var evidence_sources: Array = []
	for item in current_scene:
		if item is Dictionary:
			var snippet := str(item.get("snippet", item.get("title", ""))).strip_edges()
			if snippet != "":
				remote_text_snippets.append(snippet)
			var source := str(item.get("source_hint", item.get("source", ""))).strip_edges()
			if source != "" and not evidence_sources.has(source):
				evidence_sources.append(source)
	for item in nearby_scene:
		if item is Dictionary:
			var snippet := str(item.get("snippet", item.get("title", ""))).strip_edges()
			if snippet != "":
				remote_text_snippets.append(snippet)
	var local_facts: Array = []
	var hometown_name := str(base_profile.get("hometown_name", "")).strip_edges()
	var current_place := str(text_context.get("current_place", "")).strip_edges()
	if hometown_name != "" and current_place != "":
		local_facts.append("%s在%s的日常里" % [current_place, hometown_name])
	var geo := " ".join([
		str(base_profile.get("province", "")).strip_edges(),
		str(base_profile.get("city", "")).strip_edges(),
		str(base_profile.get("county", "")).strip_edges(),
	]).strip_edges()
	if geo != "":
		local_facts.append("位置在%s" % geo)
	return {
		"place_name": current_place,
		"local_facts": local_facts,
		"local_visual_cues": [],
		"life_cues": [],
		"memory_resonance": prompt_context.get("memory_decides_what", []),
		"remote_text_snippets": remote_text_snippets,
		"remote_photo_refs": image_context.get("image_evidence", []),
		"evidence_sources": evidence_sources,
		"scene_summary": "场景可参考%s；近期记忆留下%s；语气更接近%s。" % [
			"、".join(remote_text_snippets.slice(0, mini(remote_text_snippets.size(), 2))),
			"、".join(prompt_context.get("memory_decides_what", [])),
			str(prompt_context.get("profile_decides_how", "")),
		],
	}


static func _visual_evidence_prompt_block(generation_context: Dictionary) -> String:
	var text_context: Dictionary = generation_context.get("text_context", {})
	var image_context: Dictionary = generation_context.get("image_context", {})
	var prompt_context: Dictionary = generation_context.get("prompt_context", {})
	var selected_scene := _selected_scene_from_generation_context(generation_context)
	var boundary := _scene_boundary_rules(selected_scene)
	var current_scene: Array = text_context.get("current_scene_evidence", [])
	var nearby_scene: Array = text_context.get("nearby_scene_evidence", [])
	var image_evidence: Array = image_context.get("image_evidence", [])
	var image_refs: Array = image_context.get("image_memory_refs", [])
	var scene_elements := _filter_evidence_terms_for_scene(_collect_visual_terms(current_scene + nearby_scene, [
		"护栏", "栏杆", "台阶", "小店", "店铺", "招牌", "电线杆", "电线", "桥", "桥头",
		"步道", "堤岸", "湖面", "小船", "校门", "横幅", "塑料椅子", "冰柜", "路口", "吊桥",
		"树影", "绿植", "台阶口", "码头", "坡道", "石阶",
	]), selected_scene, boundary)
	var foreground_elements := _filter_evidence_terms_for_scene(_collect_visual_terms(current_scene + nearby_scene + image_evidence, [
		"护栏", "栏杆", "台阶", "电线杆", "电线", "招牌", "小店", "店铺", "冰柜", "塑料椅子",
		"路边", "路口", "桥栏", "树影", "坡道", "石阶",
	]), selected_scene, boundary)
	var light_cues := _filter_evidence_terms_for_scene(_collect_visual_terms(current_scene + image_evidence, [
		"阳光", "日光", "反光", "发亮", "亮", "雾气", "水汽", "阴影", "树影", "光线",
		"清亮", "潮湿", "雾", "柔光", "晒", "照在水面",
	]), selected_scene, boundary)
	var memory_visuals := _filter_evidence_terms_for_scene(_collect_image_memory_terms(image_refs), selected_scene, boundary)
	var evidence_realism: Array = prompt_context.get("evidence_decides_realism", [])
	var lines: PackedStringArray = []
	var scene_anchor := str(selected_scene.get("scene_anchor", "")).strip_edges()
	if scene_anchor != "":
		lines.append("- 当前只允许使用属于“%s”这个局部空间片段的元素，其他 scene 的高频元素不要混入。" % scene_anchor)
	if not scene_elements.is_empty():
		lines.append("- 用这些真实场景元素补足主场景里的局部细节：%s。" % "、".join(scene_elements.slice(0, mini(scene_elements.size(), 6))))
	if not foreground_elements.is_empty():
		lines.append("- 这些元素可以作为前景边缘、门口细节、栏杆切边或路边物件出现：%s。" % "、".join(foreground_elements.slice(0, mini(foreground_elements.size(), 5))))
	if not light_cues.is_empty():
		lines.append("- 光线和空气感请优先用这些具体线索补强：%s。" % "、".join(light_cues.slice(0, mini(light_cues.size(), 5))))
	if not memory_visuals.is_empty():
		lines.append("- 如果玩家图片记忆存在，请把这些视觉证据作为局部真实性参考，而不是改写主场景：%s。" % "、".join(memory_visuals.slice(0, mini(memory_visuals.size(), 8))))
	if not evidence_realism.is_empty():
		lines.append("- 不要只写“像某地”，要把这些真实线索落实成局部可见物和环境痕迹：%s。" % "；".join(_trim_text_list(evidence_realism, 2, 44)))
	var forbidden_landmarks_line := _forbidden_landmark_line(selected_scene)
	if forbidden_landmarks_line != "":
		lines.append(forbidden_landmarks_line)
	lines.append("- 这些证据只负责增强今天这个 scene 的真实性，不要把画面重新拉回固定的湖边、桥边或景区模板。")
	if lines.is_empty():
		return ""
	return "用于增强真实性的场景细节：\n" + "\n".join(lines) + "\n- 输出时让这些细节服从主场景骨架，不要让细节反过来决定今天画什么。"


static func _selected_scene_from_generation_context(generation_context: Dictionary) -> Dictionary:
	var selected_scene: Dictionary = generation_context.get("selected_scene", {})
	if not selected_scene.is_empty():
		return selected_scene
	var text_context: Dictionary = generation_context.get("text_context", {})
	var image_context: Dictionary = generation_context.get("image_context", {})
	var text_scene: Dictionary = text_context.get("scene_context", {})
	if not text_scene.is_empty():
		return text_scene
	var image_scene: Dictionary = image_context.get("scene_context", {})
	if not image_scene.is_empty():
		return image_scene
	return {}


static func _scene_context_prompt_block(generation_context: Dictionary) -> String:
	var selected_scene := _selected_scene_from_generation_context(generation_context)
	if selected_scene.is_empty():
		return ""
	var boundary := _scene_boundary_rules(selected_scene)
	var summary := str(selected_scene.get("summary", "")).strip_edges()
	var scene_name := str(selected_scene.get("name", "")).strip_edges()
	var scene_anchor := str(selected_scene.get("scene_anchor", "")).strip_edges()
	var scene_type := str(selected_scene.get("scene_type", "")).strip_edges()
	var primary_place := str(selected_scene.get("primary_place", "")).strip_edges()
	var secondary_places: Array = selected_scene.get("secondary_places", [])
	var visual_elements: Array = _filter_scene_visual_elements(selected_scene.get("visual_elements", []), boundary)
	var sensory: Array = selected_scene.get("sensory", [])
	var time_hint: Dictionary = selected_scene.get("time_hint", {})
	var maturity := float(selected_scene.get("maturity", 0.0))
	var camera_plan := _camera_mode_plan(selected_scene)
	var lines: PackedStringArray = []
	lines.append("今天这张图必须先画成一个具体的生活场景，而不是先画地点风景。")
	if summary != "":
		lines.append("- 主场景骨架：%s" % summary)
	if scene_name != "":
		lines.append("- 这个生活瞬间的名字是：%s。" % scene_name)
	if scene_anchor != "":
		lines.append("- 当前局部空间锚点：%s。" % scene_anchor)
	if scene_type != "":
		lines.append("- 场景类型：%s。" % scene_type)
	if primary_place != "":
		var places_text := primary_place
		var trimmed_secondary := _trim_text_list(secondary_places, 3, 12)
		if not trimmed_secondary.is_empty():
			places_text += "；相关地点还有%s" % "、".join(trimmed_secondary)
		lines.append("- 主场景地点：%s。" % places_text)
	lines.append("- 相机视角：%s。" % str(camera_plan.get("camera_mode", "街边平视")))
	lines.append("- 镜头说明：%s。" % str(camera_plan.get("camera_line", "从场景内部平视看出去，避免固定俯视和标准横向展开。")))
	lines.append("- 构图约束：不要总是使用俯视或标准横向展开构图，优先服从这个场景自己的局部观看方式。")
	var composition_lines := _scene_visual_composition_lines(selected_scene)
	for line in composition_lines:
		lines.append(line)
	var trimmed_sensory := _trim_text_list(sensory, 4, 12)
	if not trimmed_sensory.is_empty():
		lines.append("- 氛围从这个瞬间自然长出来：%s。" % "、".join(trimmed_sensory))
	var time_bits: PackedStringArray = []
	var time_of_day := str(time_hint.get("time_of_day", "")).strip_edges()
	var season := str(time_hint.get("season", "")).strip_edges()
	var weather := str(time_hint.get("weather", "")).strip_edges()
	if time_of_day != "":
		time_bits.append(time_of_day)
	if season != "":
		time_bits.append(season)
	if weather != "":
		time_bits.append(weather)
	if not time_bits.is_empty():
		lines.append("- 时间线索优先服从这个场景：%s。" % "、".join(time_bits))
	lines.append("- 所有画面元素必须来自当前 scene 的空间片段，不要跨场景拼接不同地点元素。")
	var forbidden_landmarks_line := _forbidden_landmark_line(selected_scene)
	if forbidden_landmarks_line != "":
		lines.append(forbidden_landmarks_line)
	if not boundary.get("blocked_visuals", []).is_empty():
		lines.append("- 这些不属于当前场景的元素不得出现：%s。" % "、".join(_trim_text_list(boundary.get("blocked_visuals", []), 8, 12)))
	lines.append("- 真实世界增强接口：real_world_hint = {street_width: '', sign_density: '', building_type: '', crowd_density: ''}。当前可为空，但应保留这个结构。")
	lines.append("- 先把它画成一个正在发生的生活瞬间，再用地点证据补足真实性；evidence 只能增强细节，不能改写这个主场景。")
	lines.append("- 成熟度参考：%.2f。成熟度越高，越要把这个场景当作今天画面的主骨架。" % maturity)
	return "今天采样到的场景：\n" + "\n".join(lines)


static func _scene_visual_composition_lines(selected_scene: Dictionary) -> PackedStringArray:
	var lines: PackedStringArray = []
	var scene_type := str(selected_scene.get("scene_type", "")).strip_edges()
	var visual_elements: Array = _filter_scene_visual_elements(selected_scene.get("visual_elements", []), _scene_boundary_rules(selected_scene))
	var trimmed_visuals := _trim_text_list(visual_elements, 6, 10)
	if trimmed_visuals.is_empty():
		return lines
	lines.append("- 画面主结构优先由这些场景元素组成：%s。" % "、".join(trimmed_visuals))
	match scene_type:
		"street_after_school":
			lines.append("- 构图上先出现沿街的小店、招牌或摊位，再让校门和放学出来的孩子进入中景，不要先画远景风景。")
			lines.append("- 镜头应更像站在校门外街边看到的一瞬间：路边摊、小店门口、人流和街道关系要先成立。")
		"street_food":
			lines.append("- 构图上先让小店、摊位、招牌、路边物件占住前景或边缘，中景再展开街道和人。")
			lines.append("- 不要把画面组织成空旷风景，应该像站在摊位旁或小店门口看到的街边生活。")
		"school_gate":
			lines.append("- 构图上先明确校门、门口路边和孩子出入的流线，再补周围街道，不要退回普通景点照。")
		"lakeside_dam":
			lines.append("- 先把大坝、护栏、近处路面和风吹起的水面关系搭起来，再让远处湖景出现。")
		"lakeside":
			lines.append("- 先画湖边可进入的生活边缘：护栏、台阶、岸边步道或小路，再补水面，不要直接铺成全景湖。")
		"bridge_roadside":
			lines.append("- 先让桥边护栏、路边结构、电线杆或街道切进画面，再让桥本身作为局部空间核心，不要自动补成大坝或整片湖景。")
		"path_to_pond":
			lines.append("- 先让小路、树影、坡道或草边构成前景，再把小潭放在中景，像走过去时顺手看到的局部。")
		"market":
			lines.append("- 构图上先出现摊位、人群和遮挡关系，再让街道延伸出去，不要空出大块风景背景。")
		_:
			lines.append("- 构图要先让街道、路边物件、门口或转角成立，再补地点背景。")
	return lines


static func _camera_mode_plan(selected_scene: Dictionary) -> Dictionary:
	var scene_type := str(selected_scene.get("scene_type", "")).strip_edges()
	var options := [
		{
			"mode": "街边平视",
			"line": "用人眼高度从街边或场景内部平视看出去，让门口、路边、栏杆或小店自然切进画面。",
		},
		{
			"mode": "低角度",
			"line": "镜头接近地面或坐着的高度，前景更贴近脚边、小路、台阶或摊位边缘，不要标准俯视。",
		},
		{
			"mode": "室内向外看",
			"line": "像从门内、店内或遮蔽物后往外看，前景允许门框、招牌、树影或屋檐形成半遮挡。",
		},
		{
			"mode": "路上行走视角",
			"line": "像正在路上经过时顺手看见的一瞬间，画面带一点前景遮挡和轻微斜角，不要正对展开。",
		},
		{
			"mode": "斜角构图",
			"line": "主空间从斜角展开，不要标准横向摊平，不要默认远景居中。",
		},
	]
	match scene_type:
		"street_after_school", "street_food", "school_gate", "market":
			options = [
				options[0],
				options[2],
				options[3],
				options[4],
			]
		"path_to_pond":
			options = [
				options[1],
				options[3],
				options[4],
			]
		"bridge_roadside", "lakeside", "lakeside_dam":
			options = [
				options[0],
				options[1],
				options[3],
				options[4],
			]
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var picked: Dictionary = options[rng.randi_range(0, options.size() - 1)]
	return {
		"camera_mode": str(picked.get("mode", "街边平视")),
		"camera_line": str(picked.get("line", "从场景内部平视看出去，避免固定俯视和标准横向展开。")),
	}


static func _scene_is_water_related(selected_scene: Dictionary) -> bool:
	var scene_type := str(selected_scene.get("scene_type", "")).strip_edges()
	return scene_type in ["lakeside", "lakeside_dam", "bridge_roadside"]


static func _forbidden_landmark_line(selected_scene: Dictionary) -> String:
	if selected_scene.is_empty():
		return ""
	var boundary := _scene_boundary_rules(selected_scene)
	var scene_type := str(selected_scene.get("scene_type", "")).strip_edges()
	var blocked_visuals: Array = boundary.get("blocked_visuals", [])
	if not blocked_visuals.is_empty():
		return "- 画面不得引入不属于当前场景锚点的元素，例如%s。" % "、".join(_trim_text_list(blocked_visuals, 6, 12))
	match scene_type:
		"street_after_school", "street_food", "school_gate", "market", "residential_alley":
			return "- 画面不得引入不属于当前场景的远景地标，例如大坝、湖面、水面反光、吊桥、堤岸。"
		"path_to_pond":
			return "- 画面不得引入不属于当前场景的远景地标，例如大坝、吊桥、堤岸或整片湖面；这里只允许小潭、水边和去路上的局部空间。"
		"bridge_roadside":
			return "- 画面不得自动拼入大坝、校门、小潭或整片景区湖面；桥边 scene 只保留桥边这一个局部空间片段。"
		"lakeside_dam":
			return "- 画面不得自动拼入吊桥、校门、小潭或街巷 scene 的元素；大坝 scene 只保留大坝周边的局部空间。"
		"lakeside":
			return "- 画面不得自动拼入大坝、吊桥、校门或小潭；湖边 scene 只保留当前湖边片段。"
	return ""


static func _filter_evidence_terms_for_scene(values: PackedStringArray, selected_scene: Dictionary, boundary: Dictionary = {}) -> PackedStringArray:
	if selected_scene.is_empty():
		return values
	var filtered: PackedStringArray = []
	if boundary.is_empty():
		boundary = _scene_boundary_rules(selected_scene)
	var banned: PackedStringArray = PackedStringArray(boundary.get("blocked_visuals", []))
	var allowed: PackedStringArray = PackedStringArray(boundary.get("allowed_visuals", []))
	for value in values:
		var text := str(value).strip_edges()
		if text == "":
			continue
		if banned.has(text):
			continue
		if not allowed.is_empty() and not allowed.has(text):
			continue
		if not filtered.has(text):
			filtered.append(text)
	return filtered


static func _scene_boundary_rules(selected_scene: Dictionary) -> Dictionary:
	if selected_scene.is_empty():
		return {"allowed_visuals": [], "blocked_visuals": []}
	var scene_anchor := str(selected_scene.get("scene_anchor", "")).strip_edges()
	var scene_type := str(selected_scene.get("scene_type", "")).strip_edges()
	if scene_anchor.find("东江湖大坝") != -1:
		return {
			"allowed_visuals": ["大坝", "护栏", "水面", "水面反光", "堤岸道路", "摩托车", "湖边", "路边"],
			"blocked_visuals": ["吊桥", "桥索", "校门", "放学孩子", "小潭", "兴隆街小店", "小店", "零食摊", "招牌"],
		}
	if scene_anchor.find("东江吊桥") != -1:
		return {
			"allowed_visuals": ["吊桥", "桥索", "桥边栏杆", "护栏", "水面", "风", "吊桥步道", "桥", "桥头", "路边"],
			"blocked_visuals": ["大坝", "校门", "小潭", "放学孩子", "兴隆街小店", "小店", "零食摊", "招牌"],
		}
	if scene_anchor.find("兴宁完小校门口") != -1:
		return {
			"allowed_visuals": ["校门", "小店", "招牌", "放学孩子", "街道", "小卖部", "门口等待的家长", "围墙", "零食摊"],
			"blocked_visuals": ["湖水", "水面反光", "大坝", "吊桥", "桥索", "小潭", "护栏", "堤岸", "水面", "湖边"],
		}
	if scene_anchor.find("兴隆街小店段") != -1:
		return {
			"allowed_visuals": ["小店", "零食摊", "招牌", "街道", "行人", "孩子", "路边摊", "摊位", "放学孩子"],
			"blocked_visuals": ["大坝", "吊桥", "桥索", "湖水", "小潭", "护栏", "堤岸", "水面", "校门"],
		}
	if scene_anchor.find("寒溪小潭") != -1:
		return {
			"allowed_visuals": ["小潭", "树影", "小路", "水边石头", "草边", "玩水的人", "水边"],
			"blocked_visuals": ["大坝", "吊桥", "校门", "小店街", "护栏大堤", "湖面远景", "护栏", "堤岸", "校门", "小店"],
		}
	match scene_type:
		"lakeside_dam":
			return {"allowed_visuals": ["大坝", "护栏", "水面", "水面反光", "堤岸道路", "摩托车", "湖边", "路边"], "blocked_visuals": ["吊桥", "桥索", "校门", "放学孩子", "小潭"]}
		"bridge_roadside":
			return {"allowed_visuals": ["吊桥", "桥索", "桥边栏杆", "护栏", "水面", "风", "吊桥步道", "桥", "路边"], "blocked_visuals": ["大坝", "校门", "小潭", "放学孩子", "小店", "招牌"]}
		"school_gate":
			return {"allowed_visuals": ["校门", "小店", "招牌", "放学孩子", "街道", "小卖部", "围墙"], "blocked_visuals": ["湖水", "水面反光", "大坝", "吊桥", "桥索", "小潭", "护栏", "堤岸", "水面"]}
		"street_food":
			return {"allowed_visuals": ["小店", "零食摊", "招牌", "街道", "行人", "孩子", "路边摊", "摊位"], "blocked_visuals": ["大坝", "吊桥", "桥索", "湖水", "小潭", "护栏", "堤岸", "水面"]}
		"path_to_pond":
			return {"allowed_visuals": ["小潭", "树影", "小路", "水边石头", "草边", "玩水的人", "水边"], "blocked_visuals": ["大坝", "吊桥", "校门", "小店街", "护栏大堤", "湖面远景", "护栏", "堤岸", "校门", "小店"]}
	return {"allowed_visuals": [], "blocked_visuals": []}


static func _filter_scene_visual_elements(values: Array, boundary: Dictionary) -> Array:
	var allowed: Array = boundary.get("allowed_visuals", [])
	var blocked: Array = boundary.get("blocked_visuals", [])
	var filtered: Array = []
	for value in values:
		var text := str(value).strip_edges()
		if text == "":
			continue
		if blocked.has(text):
			continue
		if not allowed.is_empty() and not allowed.has(text):
			continue
		if not filtered.has(text):
			filtered.append(text)
	return filtered


static func _collect_visual_terms(items: Array, keywords: Array) -> PackedStringArray:
	var found: PackedStringArray = []
	for item in items:
		var text := ""
		if item is Dictionary:
			text = "%s %s %s" % [
				str(item.get("title", "")),
				str(item.get("snippet", "")),
				str(item.get("summary", "")),
			]
		else:
			text = str(item)
		for keyword in keywords:
			if text.findn(str(keyword)) != -1 and not found.has(str(keyword)):
				found.append(str(keyword))
	return found


static func _collect_image_memory_terms(image_refs: Array) -> PackedStringArray:
	var found: PackedStringArray = []
	for item in image_refs:
		if not item is Dictionary:
			continue
		var clues: Array = item.get("visual_clues", [])
		for clue in clues:
			var text := str(clue).strip_edges()
			if text != "" and not found.has(text):
				found.append(text)
		var places: Array = item.get("place_candidates", [])
		for place in places:
			var place_text := str(place).strip_edges()
			if place_text != "" and not found.has(place_text):
				found.append(place_text)
	return found


static func _trim_text_list(values: Array, max_items: int, max_length: int) -> PackedStringArray:
	var lines: PackedStringArray = []
	for value in values.slice(0, mini(values.size(), max_items)):
		var text := str(value).strip_edges()
		if text == "":
			continue
		if text.length() > max_length:
			text = text.substr(0, max_length) + "..."
		lines.append(text)
	return lines


static func generate_composition_plan(spatial_cues: PackedStringArray, foreground_elements: PackedStringArray, scene_elements: PackedStringArray, memory_visuals: PackedStringArray) -> Dictionary:
	var view_types := [
		"从桥上向湖面看",
		"站在湖边护栏旁看远处",
		"从小店门口往外看湖",
		"从湖边台阶往上看街道",
		"从船上看岸边",
		"在路口远望桥",
		"站在人群中看湖",
		"从孩子的低视角看水面",
	]
	var camera_heights := [
		"低机位（接近地面）",
		"正常视角（人眼高度）",
		"略微俯视",
		"明显俯视",
		"仰视远处桥",
	]
	var subject_positions := [
		"主体偏左，湖面退到中景",
		"主体偏右，桥或岸线只占远景一角",
		"主体在前景边缘，不要放在画面正中心",
		"主体落在中景偏侧，前景必须有遮挡",
		"主体不要正对镜头，要像经过时顺手拍到",
	]
	var layouts := [
		"左侧是小店，前景是护栏，中间是湖水，远处是桥",
		"前景是台阶，中间是行人，右侧是湖水，远处是山",
		"右侧是小船，左侧是道路，湖在画面后方",
		"前景是人群，湖在中景，桥在远景",
		"画面中央是湖，两侧是街道和建筑",
		"从街道看出去，湖在尽头",
	]
	var movements := [
		"刚买完东西站在小店门口",
		"正在往桥上走",
		"坐在湖边台阶上休息",
		"从学校走向湖边",
		"站在护栏旁看水",
		"在码头附近停下",
	]
	var focuses := [
		"桥和水面",
		"护栏和湖边",
		"小店和街道",
		"船和码头",
		"人群和日常生活",
		"台阶和坡道",
	]
	var preferred_view := ""
	if spatial_cues.has("桥边") or spatial_cues.has("桥头") or scene_elements.has("桥") or scene_elements.has("桥头"):
		preferred_view = "从桥上向湖面看"
	elif (foreground_elements.has("小店") or foreground_elements.has("店铺") or scene_elements.has("小店")) and (spatial_cues.has("湖边") or scene_elements.has("湖面")):
		preferred_view = "从小店门口往外看湖"
	elif foreground_elements.has("台阶") or scene_elements.has("台阶") or spatial_cues.has("台阶"):
		preferred_view = "从湖边台阶往上看街道"
	elif scene_elements.has("小船") or memory_visuals.has("小船"):
		preferred_view = "从船上看岸边"
	elif spatial_cues.has("路口") or foreground_elements.has("电线杆"):
		preferred_view = "在路口远望桥"
	elif scene_elements.has("湖面") or memory_visuals.has("湖面"):
		preferred_view = "从孩子的低视角看水面"
	elif spatial_cues.has("湖边") or spatial_cues.has("水边"):
		preferred_view = "站在湖边护栏旁看远处"
	var preferred_layout := ""
	if preferred_view == "从小店门口往外看湖":
		preferred_layout = "左侧是小店，前景是护栏，中间是湖水，远处是桥"
	elif preferred_view == "从湖边台阶往上看街道":
		preferred_layout = "前景是台阶，中间是行人，右侧是湖水，远处是山"
	elif preferred_view == "从船上看岸边":
		preferred_layout = "右侧是小船，左侧是道路，湖在画面后方"
	elif preferred_view == "在路口远望桥":
		preferred_layout = "从街道看出去，湖在尽头"
	elif preferred_view == "站在人群中看湖":
		preferred_layout = "前景是人群，湖在中景，桥在远景"
	var preferred_movement := ""
	if preferred_view == "从小店门口往外看湖":
		preferred_movement = "刚买完东西站在小店门口"
	elif preferred_view == "从桥上向湖面看":
		preferred_movement = "正在往桥上走"
	elif preferred_view == "从湖边台阶往上看街道":
		preferred_movement = "坐在湖边台阶上休息"
	elif preferred_view == "从船上看岸边":
		preferred_movement = "在码头附近停下"
	elif preferred_view == "站在湖边护栏旁看远处":
		preferred_movement = "站在护栏旁看水"
	var preferred_focus := ""
	if preferred_view == "从桥上向湖面看":
		preferred_focus = "桥和水面"
	elif preferred_view == "从小店门口往外看湖":
		preferred_focus = "小店和街道"
	elif preferred_view == "从船上看岸边":
		preferred_focus = "船和码头"
	elif preferred_view == "从湖边台阶往上看街道":
		preferred_focus = "台阶和坡道"
	elif preferred_view == "站在人群中看湖":
		preferred_focus = "人群和日常生活"
	else:
		preferred_focus = "护栏和湖边"
	var recent_keys := _recent_view_type_keys()
	var view_type := _pick_non_repeating_string(view_types, recent_keys, preferred_view)
	var layout := _pick_non_repeating_layout(layouts, preferred_layout, recent_keys)
	var movement := _pick_non_repeating_string(movements, PackedStringArray(), preferred_movement)
	var focus := _pick_non_repeating_string(focuses, PackedStringArray(), preferred_focus)
	var camera_height := _camera_height_for_view(view_type)
	var subject_position := _subject_position_for_view(view_type)
	var viewpoint_line := _viewpoint_line_for_view(view_type)
	var composition_rule := _composition_rule_for_view(view_type, foreground_elements)
	return {
		"view_type": view_type,
		"view_type_label": view_type,
		"camera_height": camera_height,
		"main_subject_position": subject_position,
		"scene_layout": layout,
		"movement_context": movement,
		"focus_structure": focus,
		"viewpoint_line": viewpoint_line,
		"composition_rule": composition_rule,
	}


static func _pick_non_repeating_string(options: Array, recent_keys: PackedStringArray, preferred: String = "") -> String:
	var pool: Array = options.duplicate()
	if preferred != "" and pool.has(preferred) and not recent_keys.has(_view_type_key_from_label(preferred)):
		return preferred
	for option in options:
		if recent_keys.has(_view_type_key_from_label(str(option))):
			pool.erase(option)
	if pool.is_empty():
		pool = options.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return str(pool[rng.randi_range(0, pool.size() - 1)])


static func _pick_non_repeating_layout(layouts: Array, preferred: String, recent_keys: PackedStringArray) -> String:
	var recent_layouts := _recent_layout_signatures()
	var pool: Array = []
	for layout in layouts:
		var signature := _layout_signature(str(layout))
		if not recent_layouts.has(signature):
			pool.append(layout)
	if preferred != "" and pool.has(preferred):
		return preferred
	if pool.is_empty():
		pool = layouts.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return str(pool[rng.randi_range(0, pool.size() - 1)])


static func _select_view_plan(spatial_cues: PackedStringArray, foreground_elements: PackedStringArray, scene_elements: PackedStringArray, memory_visuals: PackedStringArray) -> Dictionary:
	var candidates: Array = []
	if spatial_cues.has("桥边") or spatial_cues.has("桥头") or scene_elements.has("桥") or scene_elements.has("桥头"):
		candidates.append({
			"key": "bridge_overlook",
			"view_type_label": "从桥上看湖",
			"movement_context": "我正在往桥上走，刚到桥边就停下来往下看",
			"spatial_sentence": "前景是桥边护栏或桥栏，左侧或右侧带一点路面，中景是湖边步道和水面，远处才是桥或岸边建筑",
		})
	if (foreground_elements.has("小店") or foreground_elements.has("店铺") or scene_elements.has("小店")) and (spatial_cues.has("湖边") or scene_elements.has("湖面")):
		candidates.append({
			"key": "shopfront_lakeside",
			"view_type_label": "从湖边小店门口看水面",
			"movement_context": "我刚买完冰棍站在小店门口，还没有走远就顺手拍了一张",
			"spatial_sentence": "左侧或右侧先出现店门、招牌或冰柜，前景带一点路边物件，中景才是护栏和湖水，远处只留少量桥或岸线",
		})
	if scene_elements.has("小船") or memory_visuals.has("小船"):
		candidates.append({
			"key": "boat_to_shore",
			"view_type_label": "从船上看岸边",
			"movement_context": "我坐在小船里或船边，水面轻轻晃，正在往岸边看",
			"spatial_sentence": "前景先出现船边或水面反光，中景是岸边护栏、台阶或小店，远景只留岸线和树",
		})
	if spatial_cues.has("路口") or foreground_elements.has("电线杆") or foreground_elements.has("路边"):
		candidates.append({
			"key": "road_to_bridge",
			"view_type_label": "从路口远看桥",
			"movement_context": "我正从路口往桥边走，走到一半时回头或侧身看过去",
			"spatial_sentence": "前景是路边、电线杆或小摊边缘，左侧或右侧留出路口，中景才出现桥边结构，远景只带一点湖",
		})
	if foreground_elements.has("台阶") or scene_elements.has("台阶") or spatial_cues.has("台阶"):
		candidates.append({
			"key": "stair_overlook",
			"view_type_label": "从台阶上俯视湖面",
			"movement_context": "我坐在或站在湖边台阶上，低头能先看见脚边的台阶和护栏",
			"spatial_sentence": "前景必须是台阶或栏杆切边，中景是湖边局部和反光水面，远景只保留少量岸线或桥头",
		})
	if scene_elements.has("湖面") or memory_visuals.has("湖面"):
		candidates.append({
			"key": "child_low_angle_water",
			"view_type_label": "从孩子视角低机位看水",
			"movement_context": "我站得很近，像小孩低一点的视线在看水和护栏",
			"spatial_sentence": "前景先出现护栏、台阶或路边物件，水面在中景发亮，远处的桥和山只能占很小一部分",
		})
	if candidates.is_empty():
		candidates.append({
			"key": "roadside_snapshot",
			"view_type_label": "从路边随手看出去",
			"movement_context": "我走到场景边缘时顺手拍下一眼，没有停下来摆拍",
			"spatial_sentence": "前景要有路边遮挡物，中景才是主要场景，远景只做补充，不要全景展开",
		})
	var recent_keys := _recent_view_type_keys()
	for candidate in candidates:
		var key := str(candidate.get("key", ""))
		if not recent_keys.has(key):
			return candidate
	return candidates[0]


static func _recent_view_type_keys() -> PackedStringArray:
	var keys: PackedStringArray = []
	if typeof(GameState) == TYPE_NIL:
		return keys
	var cards: Array = GameState.collected_postcards if GameState != null else []
	for card in cards.slice(0, mini(cards.size(), 6)):
		if not card is Dictionary:
			continue
		var prompt := str(card.get("imagePrompt", ""))
		var marker := _extract_view_type_key(prompt)
		if marker != "" and not keys.has(marker):
			keys.append(marker)
	return keys


static func _recent_layout_signatures() -> PackedStringArray:
	var signatures: PackedStringArray = []
	if typeof(GameState) == TYPE_NIL:
		return signatures
	var cards: Array = GameState.collected_postcards if GameState != null else []
	for card in cards.slice(0, mini(cards.size(), 6)):
		if not card is Dictionary:
			continue
		var prompt := str(card.get("imagePrompt", ""))
		var signature := _extract_layout_signature(prompt)
		if signature != "" and not signatures.has(signature):
			signatures.append(signature)
	return signatures


static func _extract_view_type_key(prompt_text: String) -> String:
	var patterns := {
		"bridge_overlook": "视角类型：从桥上看湖",
		"shopfront_lakeside": "视角类型：从湖边小店门口看水面",
		"boat_to_shore": "视角类型：从船上看岸边",
		"road_to_bridge": "视角类型：从路口远看桥",
		"stair_overlook": "视角类型：从台阶上俯视湖面",
		"child_low_angle_water": "视角类型：从孩子视角低机位看水",
		"roadside_snapshot": "视角类型：从路边随手看出去",
	}
	for key in patterns.keys():
		if prompt_text.findn(str(patterns[key])) != -1:
			return str(key)
	return ""


static func _view_type_key_from_label(label: String) -> String:
	var mapping := {
		"从桥上向湖面看": "bridge_overlook",
		"站在湖边护栏旁看远处": "rail_lakeside",
		"从小店门口往外看湖": "shopfront_lakeside",
		"从湖边台阶往上看街道": "stair_street",
		"从船上看岸边": "boat_to_shore",
		"在路口远望桥": "road_to_bridge",
		"站在人群中看湖": "crowd_lakeside",
		"从孩子的低视角看水面": "child_low_angle_water",
		"从路边随手看出去": "roadside_snapshot",
	}
	return str(mapping.get(label, ""))


static func _layout_signature(layout: String) -> String:
	var signature := layout
	signature = signature.replace("左侧", "")
	signature = signature.replace("右侧", "")
	signature = signature.replace("前景", "")
	signature = signature.replace("中间", "")
	signature = signature.replace("中景", "")
	signature = signature.replace("远处", "")
	signature = signature.replace("画面中央", "")
	signature = signature.replace("是", "")
	signature = signature.replace("，", "|")
	return signature.strip_edges()


static func _extract_layout_signature(prompt_text: String) -> String:
	var marker := "空间关系要明确写成画面结构："
	var start := prompt_text.find(marker)
	if start == -1:
		return ""
	start += marker.length()
	var end := prompt_text.find("。", start)
	if end == -1:
		end = mini(prompt_text.length(), start + 80)
	return _layout_signature(prompt_text.substr(start, end - start))


static func _camera_height_for_view(view_type: String) -> String:
	match view_type:
		"从孩子的低视角看水面":
			return "低机位（接近地面）"
		"从湖边台阶往上看街道":
			return "明显俯视"
		"从桥上向湖面看", "站在湖边护栏旁看远处":
			return "略微俯视"
		"在路口远望桥":
			return "仰视远处桥"
		_:
			return "正常视角（人眼高度）"


static func _subject_position_for_view(view_type: String) -> String:
	match view_type:
		"从小店门口往外看湖":
			return "主体偏左或偏右，店门和护栏切进画面边缘"
		"从湖边台阶往上看街道":
			return "主体落在中景偏侧，台阶先压住前景"
		"在路口远望桥":
			return "主体偏向远处，但不要居中，前景必须留路边遮挡"
		"从船上看岸边":
			return "主体偏向岸边一侧，船边只作为前景切角"
		_:
			return "主体偏离中心，落在画面一侧或中景"


static func _viewpoint_line_for_view(view_type: String) -> String:
	match view_type:
		"从桥上向湖面看":
			return "从桥上或桥边往下看，镜头离护栏很近，不是远远拍整片湖"
		"站在湖边护栏旁看远处":
			return "站在护栏旁，像刚停住脚步就看向远处水面"
		"从小店门口往外看湖":
			return "从小店门口或店外路边看出去，镜头贴近日常行走位置"
		"从湖边台阶往上看街道":
			return "人在台阶边，先看见脚边台阶，再看到街道和湖边"
		"从船上看岸边":
			return "视角贴近船边或水面，先看到船边和水，再看岸边"
		"在路口远望桥":
			return "从路口边上侧着看过去，不是站正了拍桥"
		"站在人群中看湖":
			return "站在人群里，从人的肩膀和间隙之间看向湖边"
		"从孩子的低视角看水面":
			return "视线更低，像小孩站在护栏边往水面看"
		_:
			return "站在路边或刚走到场景边缘，像随手举起相机看出去"


static func _composition_rule_for_view(view_type: String, foreground_elements: PackedStringArray) -> String:
	var foreground_bits: PackedStringArray = []
	for item in foreground_elements.slice(0, mini(foreground_elements.size(), 3)):
		foreground_bits.append(str(item))
	var base := "不要完美居中，不要对称，不要标准景区风景照"
	if not foreground_bits.is_empty():
		base += "，前景先用%s形成遮挡或切边" % "、".join(foreground_bits)
	match view_type:
		"从桥上向湖面看":
			base += "，桥栏压前景，湖水退到中景，远景桥体不能占主体"
		"站在湖边护栏旁看远处":
			base += "，护栏必须切进前景，湖和桥只能作为中远景的一部分"
		"从小店门口往外看湖":
			base += "，店门、招牌或冰柜先切边，湖面退到中景，不要湖景海报式展开"
		"从湖边台阶往上看街道":
			base += "，台阶先压前景，街道和行人进入中景，湖只保留局部"
		"从船上看岸边":
			base += "，船边或水面反光先入镜，岸边结构作为主体，不要全景湖面"
		"在路口远望桥":
			base += "，路边和电线杆先入镜，桥只能偏在远处一侧"
		"站在人群中看湖":
			base += "，前景必须有人群遮挡，湖面和桥只能透过间隙出现"
		"从孩子的低视角看水面":
			base += "，前景必须低机位遮挡，远景桥和山只能占很小一部分"
	return base
