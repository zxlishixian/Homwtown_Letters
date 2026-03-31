import { DailyChoice, HometownInput, HometownProfile, ResolvedHometownContext } from "@/types";

export function hometownProfilePrompt(input: HometownInput, context: ResolvedHometownContext) {
  return `
你要为一个中文治愈系网页游戏生成结构化故乡档案。
用户故乡输入：
- 省份：${input.province}
- 城市：${input.city}
- 区县：${input.county}

服务层已解析到的故乡上下文：
- 地理气质：${context.geographicIdentity}
- 地标：${context.landmarks.join("、")}
- 文化关键词：${context.cultureKeywords.join("、")}
- 风景特征：${context.sceneryTraits.join("、")}
- 习俗/饮食/方言线索：${context.customs.join("、")}
- 氛围风格：${context.atmosphereStyle.join("、")}

请直接输出 JSON，不要使用 markdown 代码块。JSON 字段必须包含：
{
  "hometownName": string,
  "province": string,
  "city": string,
  "county": string,
  "shortDescription": string,
  "atmosphereKeywords": string[],
  "landmarks": string[],
  "placesForDailyScenes": [{"name": string, "kind": string, "description": string, "unlockHint": string}],
  "localCulture": string[],
  "dialectHints": string[],
  "postcardThemes": string[],
  "visualStyleHints": string[],
  "memoryTags": string[]
}

要求：
- 语言为简体中文
- 风格克制、温柔、略带诗意
- placesForDailyScenes 输出 5 到 8 个
- landmarks 至少 5 个
- postcardThemes 输出 8 到 12 个
- 不要悬浮空话，要像真实故乡日常
`.trim();
}

export function dailyScenePrompt(params: {
  profile: HometownProfile;
  dayIndex: number;
  action?: DailyChoice;
  lastMessage?: string;
}) {
  const { profile, dayIndex, action, lastMessage } = params;
  return `
你在生成《故乡来信》的第 ${dayIndex} 天内容。故乡档案如下：
- 故乡：${profile.hometownName}
- 简述：${profile.shortDescription}
- 场景地点：${profile.placesForDailyScenes.map((place) => place.name).join("、")}
- 氛围关键词：${profile.atmosphereKeywords.join("、")}
- 方言提示：${profile.dialectHints.join("、")}
- 明信片主题：${profile.postcardThemes.join("、")}

玩家今天的小动作：
- 选择：${action?.label || "没有特别选择"}
- 提示：${action?.prompt || "让故乡自己慢慢发生"}
- 上一次留的话：${lastMessage || "无"}

请输出 JSON：
{
  "weather": string,
  "season": string,
  "timeOfDay": string,
  "currentPlace": string,
  "mood": string,
  "eventSummary": string,
  "culturalSnippet": string,
  "imagePrompt": string
}

要求：
- 语言为简体中文
- currentPlace 必须来自给定场景地点
- eventSummary 18 到 45 个汉字
- imagePrompt 用中文，描写适合生成柔和怀旧明信片插图的画面
- 情绪不要夸张，不要浪漫化爱情
`.trim();
}

export function postcardPrompt(params: {
  profile: HometownProfile;
  currentPlace: string;
  mood: string;
  weather: string;
  timeOfDay: string;
  eventSummary: string;
  imagePrompt: string;
}) {
  const { profile, currentPlace, mood, weather, timeOfDay, eventSummary, imagePrompt } = params;
  return `
请为《故乡来信》生成一张明信片文案。背景：
- 故乡：${profile.hometownName}
- 地点：${currentPlace}
- 心情：${mood}
- 天气：${weather}
- 时段：${timeOfDay}
- 今日事件：${eventSummary}
- 图像提示：${imagePrompt}
- 故乡关键词：${profile.atmosphereKeywords.join("、")}

请输出 JSON：
{
  "title": string,
  "body": string,
  "tags": string[],
  "imagePrompt": string
}

要求：
- 标题不超过 14 个字
- 正文 40 到 90 个汉字
- 像故乡里的“年少自己”写给长大后的你
- 温柔但克制
- 不要重复事件摘要原句
`.trim();
}
