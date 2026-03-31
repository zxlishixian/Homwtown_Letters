import { DEFAULT_HOMETOWN_INPUT, DEFAULT_RESOLVED_CONTEXT } from "@/data/seed";
import { HometownInput, ResolvedHometownContext } from "@/types";

const quickKnowledge: Record<string, Partial<ResolvedHometownContext>> = {
  "湖南省|郴州市|资兴市": DEFAULT_RESOLVED_CONTEXT,
};

function normalize(value: string) {
  return value.trim();
}

export async function resolveHometownContext(input: HometownInput): Promise<ResolvedHometownContext> {
  const normalized: HometownInput = {
    province: normalize(input.province) || DEFAULT_HOMETOWN_INPUT.province,
    city: normalize(input.city) || DEFAULT_HOMETOWN_INPUT.city,
    county: normalize(input.county) || DEFAULT_HOMETOWN_INPUT.county,
  };

  const key = `${normalized.province}|${normalized.city}|${normalized.county}`;
  const matched = quickKnowledge[key];

  if (matched) {
    return {
      ...DEFAULT_RESOLVED_CONTEXT,
      ...matched,
      input: normalized,
      hometownName: `${normalized.province.replace("省", "")}${normalized.city.replace("市", "")}${normalized.county}`,
      seedMatched: true,
    };
  }

  return {
    input: normalized,
    hometownName: `${normalized.province.replace("省", "")}${normalized.city.replace("市", "")}${normalized.county}`,
    geographicIdentity: `${normalized.county}所在的熟人社会与日常地景`,
    landmarks: [`${normalized.county}老街`, `${normalized.county}学校附近`, `${normalized.city}常见水岸或广场`],
    cultureKeywords: ["家常烟火", "地方口音", "放学路", "晚饭灯光", "熟人问候"],
    sceneryTraits: ["节奏偏慢", "黄昏感明显", "街巷易留下记忆", "天气和气味容易被记住"],
    customs: ["遇见熟人会停下来问一句近况", "常在街边小店留下生活痕迹"],
    atmosphereStyle: ["温软", "内敛", "带一点旧照片感"],
    seedMatched: false,
  };
}
