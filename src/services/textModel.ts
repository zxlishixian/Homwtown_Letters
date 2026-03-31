import {
  DEFAULT_HOMETOWN_PROFILE,
  DAILY_EVENT_SEEDS,
  POSTCARD_THEME_SEEDS,
} from "@/data/seed";
import {
  DailyChoice,
  HometownInput,
  HometownProfile,
  ResolvedHometownContext,
  TextModelSettings,
} from "@/types";
import { dailyScenePrompt, hometownProfilePrompt, postcardPrompt } from "@/services/promptBuilders";

function parseExtraHeaders(raw?: string) {
  if (!raw?.trim()) return {};

  try {
    return JSON.parse(raw) as Record<string, string>;
  } catch {
    return {};
  }
}

async function requestChatCompletion(
  settings: TextModelSettings,
  prompt: string,
  maxTokens?: number,
) {
  if (!settings.apiKey || !settings.baseUrl || !settings.model) {
    throw new Error("文本模型缺少 base URL、API Key 或模型名。");
  }

  const response = await fetch(`${settings.baseUrl.replace(/\/$/, "")}/chat/completions`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${settings.apiKey}`,
      ...parseExtraHeaders(settings.extraHeaders),
    },
    body: JSON.stringify({
      model: settings.model,
      temperature: settings.temperature ?? 0.8,
      max_tokens: maxTokens ?? settings.maxTokens ?? 900,
      response_format: { type: "json_object" },
      messages: [
        {
          role: "system",
          content:
            "你是一个擅长中文治愈叙事和结构化 JSON 输出的模型。只输出合法 JSON，不要输出 markdown。",
        },
        {
          role: "user",
          content: prompt,
        },
      ],
    }),
  });

  if (!response.ok) {
    const detail = await response.text();
    throw new Error(`文本模型请求失败：${response.status} ${detail}`);
  }

  const json = (await response.json()) as {
    choices?: Array<{ message?: { content?: string } }>;
  };
  const content = json.choices?.[0]?.message?.content;

  if (!content) {
    throw new Error("文本模型返回为空。");
  }

  return content;
}

function pick<T>(items: T[], index: number) {
  return items[index % items.length];
}

export async function testTextModel(settings: TextModelSettings) {
  const content = await requestChatCompletion(
    settings,
    '请输出 JSON：{"status":"ok","message":"text model connected"}',
    120,
  );
  return JSON.parse(content) as { status: string; message: string };
}

export async function generateHometownProfile(params: {
  settings: TextModelSettings;
  input: HometownInput;
  context: ResolvedHometownContext;
}) {
  const { settings, input, context } = params;

  try {
    const content = await requestChatCompletion(settings, hometownProfilePrompt(input, context));
    const parsed = JSON.parse(content) as HometownProfile;
    return parsed;
  } catch {
    return {
      ...DEFAULT_HOMETOWN_PROFILE,
      province: input.province,
      city: input.city,
      county: input.county,
      hometownName: `${input.province.replace("省", "")}${input.city.replace("市", "")}${input.county}`,
      shortDescription: context.seedMatched
        ? DEFAULT_HOMETOWN_PROFILE.shortDescription
        : `${input.county}像一封慢慢写着的旧信，街巷、学校和晚灯把熟悉的日常留在原地，等你隔着时间回望。`,
      atmosphereKeywords: context.atmosphereStyle.concat(context.cultureKeywords).slice(0, 6),
      landmarks: context.landmarks,
      localCulture: context.customs,
      memoryTags: Array.from(new Set([...context.cultureKeywords, ...context.landmarks])).slice(0, 8),
    };
  }
}

export async function generateDailyScene(params: {
  settings: TextModelSettings;
  profile: HometownProfile;
  dayIndex: number;
  action?: DailyChoice;
  lastMessage?: string;
}) {
  const { settings, profile, dayIndex, action, lastMessage } = params;

  try {
    const content = await requestChatCompletion(settings, dailyScenePrompt({ profile, dayIndex, action, lastMessage }));
    const parsed = JSON.parse(content) as {
      weather: string;
      season: string;
      timeOfDay: string;
      currentPlace: string;
      mood: string;
      eventSummary: string;
      culturalSnippet: string;
      imagePrompt: string;
    };

    return parsed;
  } catch {
    const place = pick(profile.placesForDailyScenes, dayIndex - 1);
    return {
      weather: pick(["薄雾", "微雨", "晴暖", "多云", "风轻"], dayIndex + 1),
      season: pick(["春末", "初夏", "秋初", "冬日"], dayIndex + 2),
      timeOfDay: pick(["清晨", "傍晚", "午后", "入夜前"], dayIndex + 3),
      currentPlace: place.name,
      mood: pick(["安静", "轻亮", "想念", "松弛", "温温的"], dayIndex + 4),
      eventSummary: pick(DAILY_EVENT_SEEDS, dayIndex + 1),
      culturalSnippet: `${pick(profile.dialectHints, dayIndex)} 这句口音从街边掠过，像一阵熟人之间的风。`,
      imagePrompt: `${place.name}，${pick(["柔和手绘", "旧明信片质感", "暖棕与湖青", "朦胧颗粒感"], dayIndex)}，${pick(DAILY_EVENT_SEEDS, dayIndex + 3)}`,
    };
  }
}

export async function generatePostcardText(params: {
  settings: TextModelSettings;
  profile: HometownProfile;
  currentPlace: string;
  mood: string;
  weather: string;
  timeOfDay: string;
  eventSummary: string;
  imagePrompt: string;
}) {
  const { settings, ...rest } = params;

  try {
    const content = await requestChatCompletion(settings, postcardPrompt(rest));
    const parsed = JSON.parse(content) as {
      title: string;
      body: string;
      tags: string[];
      imagePrompt: string;
    };
    return parsed;
  } catch {
    return {
      title: pick(POSTCARD_THEME_SEEDS, rest.eventSummary.length),
      body: `今天我替你去了${rest.currentPlace}。${rest.eventSummary} 这里的${rest.weather}和${rest.timeOfDay}都还认得你，所以我把这一点点${rest.mood}装进信里，慢慢寄回来。`,
      tags: [rest.currentPlace, rest.mood, rest.timeOfDay],
      imagePrompt: rest.imagePrompt,
    };
  }
}
