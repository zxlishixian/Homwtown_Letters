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


static func daily_scene_prompt(profile: Dictionary, day_index: int, action: Dictionary, letters: Array, past_self_profile: Dictionary) -> String:
	var places: Array = profile.get("placesForDailyScenes", [])
	var place_names: PackedStringArray = []
	for p in places:
		place_names.append(p.get("name", ""))
	var atmo: Array = profile.get("atmosphereKeywords", [])
	var dialect: Array = profile.get("dialectHints", [])
	var themes: Array = profile.get("postcardThemes", [])
	var letter_context := _summarize_letters(letters)
	var memory_context := _summarize_past_self_profile(past_self_profile)

	return (
		"你在生成《故乡来信》的第 %d 天内容。故乡档案如下：\n" % day_index
		+ "- 故乡：%s\n" % profile.get("hometownName", "")
		+ "- 简述：%s\n" % profile.get("shortDescription", "")
		+ "- 场景地点：%s\n" % "、".join(place_names)
		+ "- 氛围关键词：%s\n" % "、".join(atmo)
		+ "- 方言提示：%s\n" % "、".join(dialect)
		+ "- 明信片主题：%s\n" % "、".join(themes)
		+ "\n玩家写给过去自己的信件：\n%s\n" % letter_context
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
		+ "- 玩家写过的信偏向主动影响今天的行为与方向\n"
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


static func postcard_prompt(profile: Dictionary, current_place: String, mood: String,
		weather: String, time_of_day: String, event_summary: String, image_prompt: String,
		letters: Array = [], past_self_profile: Dictionary = {}, retrieval_bundle: Dictionary = {}, image_memory_refs: Array = []) -> String:
	var atmo: Array = profile.get("atmosphereKeywords", [])
	var letter_context := _summarize_letters(letters)
	var memory_context := _summarize_past_self_profile(past_self_profile)
	var retrieval_context := RetrievalLayer.bundle_to_prompt_context(retrieval_bundle)
	var image_memory_context := _summarize_image_memories(image_memory_refs)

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
		+ "- 带图片的记忆参考：\n%s\n" % image_memory_context
		+ "- 真实地点资料与场景证据：\n%s\n" % retrieval_context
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
		+ "- 使用第一人称“我”，像 10 岁左右的小孩在当天写下的随手记录\n"
		+ "- 不是回忆，不是总结，不是长大后回头看，而是“今天发生了什么”\n"
		+ "- 语气要简单、口语、轻松，允许有点重复，允许表达不完美\n"
		+ "- 必须写出至少一个具体行为，例如去了、买了、看见了、站了一会儿、坐了一下\n"
		+ "- 必须出现至少一个具体细节，例如水很凉、人很多、有点热、风有点大、冰棍掉了\n"
		+ "- 必须出现至少一个具体场景，例如湖边、老街、小学、街口、小店、树下\n"
		+ "- 如果给了图片记忆参考，imagePrompt 必须优先参考图片中的场景、构图、环境元素和色彩氛围，再融合文本补充\n"
		+ "- imagePrompt 必须明确按横向明信片插图来组织画面，优先 16:9 landscape 构图\n"
		+ "- 信件可以较明确地影响今日主题，但长期记忆只能隐约影响关注点、语气和细节选择\n"
		+ "- 不要直接复述玩家原始记忆，不要像立刻触发剧情\n"
		+ "- 正文要像小孩当天随手写下来的，不要像成年人在回忆童年\n"
		+ "- 禁止抽象总结，禁止情绪升华，禁止“让我想起、很有意义、仿佛、像小时候”这类结构\n"
		+ "- 禁止使用抽象文学表达，避免“时光、记忆、流淌、岁月、唤醒、交织”这类词\n"
		+ "- 不要写散文腔，不要像诗句，不要故作深沉\n"
		+ "- 不要重复事件摘要原句"
	)


static func postcard_prompt_from_context(profile: Dictionary, daily: Dictionary, letters: Array,
		generation_context: Dictionary, image_memory_refs: Array = []) -> String:
	# 新主路径：消费后端 generation_context，再兼容映射到现有 postcard prompt 结构。
	var text_context: Dictionary = generation_context.get("text_context", {})
	var retrieval_bundle := _generation_context_to_retrieval_bundle(generation_context)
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
	)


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
		+ "- 以真实地点资料为主，不要只根据地点名空想\n"
		+ "- 画面必须是 pixel art 2D RPG 场景，不是单张风景插画，不是旅游海报\n"
		+ "- 构图必须适合横向明信片：wide horizontal postcard composition，不要正方形主体构图\n"
		+ "- 统一使用轻微俯视角：top-down view，类似 2D RPG 地图\n"
		+ "- 使用 low resolution 的低分辨率像素风，像 16-bit / 32-bit 时代的清晰像素块，不要高精细纹理\n"
		+ "- 时间必须优先是上午、中午、下午，必须是 bright summer daytime；不要夜晚、不要深傍晚、不要暗色灯光场景\n"
		+ "- 这是一张横向明信片插图，必须使用 16:9 landscape 构图，让主体尽量处于中景或画面中部，避免关键对象贴边\n"
		+ "- 人物只能是画面里的小比例点缀，轮廓简单、存在感低，禁止 chibi、禁止大头娃娃、禁止明显可爱化设计\n"
		+ "- 场景必须像可进入的游戏世界，要有可行走路径、建筑入口或可互动空间，并有前景、中景、背景层次\n"
		+ "- 画面重点是环境，不是人物；优先表现建筑、路面结构、树、栏杆、店铺、校门、湖边护栏、小船、湖边台阶、小卖部冰柜、电线杆和电线这些场景元素\n"
		+ "- 主要景物要横向铺开，不要只把重点堆在画面中间一小块，避免进入明信片时看不完整\n"
		+ "- 如果提供了图片记忆参考，请优先参考该图片里的场景构图、环境元素、物体关系和色彩氛围；先服从图片，再用文本与外部资料补充时间、动作和地点细节\n"
		+ "- 图片记忆不是普通附件，不能忽略；要让最终画面和图片里的环境证据明显相关\n"
		+ "- 画面里至少出现两个真实县城元素：湖边（东江湖风格）、小船、护栏、南方绿植、小卖部冰柜、电线杆电线、学校门口横幅、塑料椅子、小摊\n"
		+ "- 画面里要有自然的人物行为：小孩在走或玩、有人买东西、有人坐着，人物要融入日常，不要摆拍\n"
		+ "- 优先还原地貌、植被、水气、建筑、街道尺度、灯光和生活痕迹\n"
		+ "- 长期记忆只应轻微影响取景偏好和氛围，不要变成超现实拼贴\n"
		+ "- 画面风格必须是 clean pixel art，像 2D RPG style 游戏场景，像素块清楚，不要模糊，不要油画笔触，不要照片纹理\n"
		+ "- 色彩要明亮但不过饱和，使用柔和蓝天、淡绿树叶、软阳光、清爽水面，保持 light and fresh atmosphere，避免鲜艳卡通色\n"
		+ "- 氛围是轻松、清爽、无忧无虑的 daily life scene，要像当时正在发生的普通夏天白天，不要怀旧伤感\n"
		+ "- 可以参考 Stardew Valley 和 To The Moon 的游戏场景组织方式，但整体情绪必须更明亮、更小清新、更像童年夏天\n"
		+ "- 不要使用 chibi、cute style、cartoon style、oil painting、vintage、sepia、cinematic lighting、film grain、old postcard stain、摄影镜头语言、广角风景构图、夜晚怀旧灯光\n"
	)


static func image_generation_prompt_from_context(profile: Dictionary, daily: Dictionary, postcard_text: Dictionary,
		generation_context: Dictionary, image_memory_refs: Array = []) -> String:
	# 新主路径：消费后端 generation_context，并把证据进一步翻译成可画的细节约束。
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
	var visual_block := _visual_evidence_prompt_block(generation_context)
	if visual_block == "":
		return base_prompt
	return base_prompt + "\n" + visual_block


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
		local_facts.append("%s属于%s的日常生活场景" % [current_place, hometown_name])
	var geo := " ".join([
		str(base_profile.get("province", "")).strip_edges(),
		str(base_profile.get("city", "")).strip_edges(),
		str(base_profile.get("county", "")).strip_edges(),
	]).strip_edges()
	if geo != "":
		local_facts.append("地点背景来自%s" % geo)
	return {
		"place_name": current_place,
		"local_facts": local_facts,
		"local_visual_cues": [],
		"life_cues": [],
		"memory_resonance": prompt_context.get("memory_decides_what", []),
		"remote_text_snippets": remote_text_snippets,
		"remote_photo_refs": image_context.get("image_evidence", []),
		"evidence_sources": evidence_sources,
		"scene_summary": "证据更像%s；最近记忆在写%s；长期画像决定语气是%s。" % [
			"、".join(remote_text_snippets.slice(0, mini(remote_text_snippets.size(), 2))),
			"、".join(prompt_context.get("memory_decides_what", [])),
			str(prompt_context.get("profile_decides_how", "")),
		],
	}


static func _visual_evidence_prompt_block(generation_context: Dictionary) -> String:
	var text_context: Dictionary = generation_context.get("text_context", {})
	var image_context: Dictionary = generation_context.get("image_context", {})
	var prompt_context: Dictionary = generation_context.get("prompt_context", {})
	var current_scene: Array = text_context.get("current_scene_evidence", [])
	var nearby_scene: Array = text_context.get("nearby_scene_evidence", [])
	var image_evidence: Array = image_context.get("image_evidence", [])
	var image_refs: Array = image_context.get("image_memory_refs", [])
	var scene_elements := _collect_visual_terms(current_scene + nearby_scene, [
		"护栏", "栏杆", "台阶", "小店", "店铺", "招牌", "电线杆", "电线", "桥", "桥头",
		"步道", "堤岸", "湖面", "小船", "校门", "横幅", "塑料椅子", "冰柜", "路口", "吊桥",
		"树影", "绿植", "台阶口", "码头", "坡道", "石阶",
	])
	var foreground_elements := _collect_visual_terms(current_scene + nearby_scene + image_evidence, [
		"护栏", "栏杆", "台阶", "电线杆", "电线", "招牌", "小店", "店铺", "冰柜", "塑料椅子",
		"路边", "路口", "桥栏", "树影", "坡道", "石阶",
	])
	var light_cues := _collect_visual_terms(current_scene + image_evidence, [
		"阳光", "日光", "反光", "发亮", "亮", "雾气", "水汽", "阴影", "树影", "光线",
		"清亮", "潮湿", "雾", "柔光", "晒", "照在水面",
	])
	var spatial_cues := _collect_visual_terms(current_scene + nearby_scene, [
		"湖边", "路口", "桥边", "堤岸", "步道", "校门口", "街口", "吊桥", "岸边", "水边",
		"台阶", "桥头", "小店旁", "路边",
	])
	var memory_visuals := _collect_image_memory_terms(image_refs)
	var viewpoint_line := _build_viewpoint_line(spatial_cues, foreground_elements, memory_visuals)
	var composition_line := _build_composition_line(foreground_elements, spatial_cues)
	var evidence_realism: Array = prompt_context.get("evidence_decides_realism", [])
	var lines: PackedStringArray = []
	if viewpoint_line != "":
		lines.append("- 拍摄视角必须是日常随手拍：%s。" % viewpoint_line)
	if composition_line != "":
		lines.append("- 构图必须打破景区模板：%s。" % composition_line)
	else:
		lines.append("- 构图必须像随手拍的一瞬间：不要完美居中，不要对称，不要标准景区风景照，略微随意，允许近景遮挡。")
	if not scene_elements.is_empty():
		lines.append("- 画面里必须明确出现这些真实场景元素：%s。" % "、".join(scene_elements))
	if not foreground_elements.is_empty():
		lines.append("- 这些元素要优先放进前景或边缘遮挡：%s。" % "、".join(foreground_elements.slice(0, mini(foreground_elements.size(), 5))))
	if not spatial_cues.is_empty():
		lines.append("- 空间结构必须成立：把%s组织成能行走的真实县城空间，至少形成前景、中景、背景三层。" % "、".join(spatial_cues))
	if not light_cues.is_empty():
		lines.append("- 光线和空气感要具体表现为：%s。" % "、".join(light_cues))
	if not memory_visuals.is_empty():
		lines.append("- 如果玩家图片记忆存在，请优先把这些视觉证据放进画面：%s。" % "、".join(memory_visuals))
	if not evidence_realism.is_empty():
		lines.append("- 不要只写“像某地”，要把这些真实线索真正画出来：%s。" % "；".join(_trim_text_list(evidence_realism, 3, 44)))
	lines.append("- 画面要像过去的我站着、走着、顺手拍下的一张生活照片，不是旅游宣传图，不是摆拍，不是远景全景海报。")
	if lines.is_empty():
		return ""
	return "必须落实的真实画面细节：\n" + "\n".join(lines) + "\n- 输出时优先把这些元素落实成具体可见物、近景遮挡和空间关系，而不是抽象氛围词。"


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


static func _build_viewpoint_line(spatial_cues: PackedStringArray, foreground_elements: PackedStringArray, memory_visuals: PackedStringArray) -> String:
	if spatial_cues.has("小店旁") or foreground_elements.has("小店") or foreground_elements.has("店铺"):
		return "从小店门口或店外路边看出去，镜头贴近日常行走位置"
	if spatial_cues.has("校门口"):
		return "站在校门口附近或放学路边，像刚停下来往前看"
	if spatial_cues.has("桥边") or spatial_cues.has("桥头"):
		return "站在桥边或桥头，镜头离护栏很近，不是远远拍整座桥"
	if spatial_cues.has("湖边") or spatial_cues.has("水边"):
		return "刚走到湖边或站在路边护栏旁，近距离看出去"
	if memory_visuals.has("路口") or spatial_cues.has("路口"):
		return "站在路口边上，像经过时顺手拍下一眼"
	return "站在路边或刚走到场景边缘，像随手举起相机看出去"


static func _build_composition_line(foreground_elements: PackedStringArray, spatial_cues: PackedStringArray) -> String:
	var foreground_bits: PackedStringArray = []
	for item in foreground_elements.slice(0, mini(foreground_elements.size(), 3)):
		foreground_bits.append(str(item))
	var base := "不要让湖和桥占满画面，不要中心对称，不要标准风景照"
	if not foreground_bits.is_empty():
		base += "，前景先用%s形成遮挡或切边" % "、".join(foreground_bits)
	if spatial_cues.has("路口") or spatial_cues.has("路边"):
		base += "，主体从路边斜着看出去"
	elif spatial_cues.has("小店旁"):
		base += "，主体从店门口斜着看向外面"
	elif spatial_cues.has("湖边"):
		base += "，主体从护栏或台阶附近看向湖边局部"
	return base
