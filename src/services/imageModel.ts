import { ImageModelSettings } from "@/types";

function generateFallbackDataUrl(prompt: string) {
  const svg = `
    <svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
      <defs>
        <linearGradient id="bg" x1="0%" y1="0%" x2="100%" y2="100%">
          <stop offset="0%" stop-color="#f5ead9" />
          <stop offset="50%" stop-color="#d8b18c" />
          <stop offset="100%" stop-color="#486f73" />
        </linearGradient>
      </defs>
      <rect width="1024" height="1024" fill="url(#bg)" rx="48"/>
      <rect x="82" y="72" width="860" height="880" rx="34" fill="rgba(255,248,238,0.76)" stroke="rgba(92,62,46,0.45)" stroke-width="6"/>
      <circle cx="768" cy="240" r="102" fill="rgba(255,236,194,0.6)"/>
      <path d="M160 628 C290 450 430 474 548 566 C620 622 720 646 866 586 L866 860 L160 860 Z" fill="rgba(83,122,121,0.54)"/>
      <path d="M220 574 C322 460 438 440 520 520 C620 610 698 622 804 562" fill="none" stroke="rgba(255,255,255,0.42)" stroke-width="18" stroke-linecap="round"/>
      <rect x="212" y="178" width="290" height="18" rx="9" fill="rgba(102,70,56,0.5)"/>
      <text x="210" y="902" font-size="36" font-family="Songti SC, STSong, serif" fill="#583d35">故乡来信</text>
      <foreignObject x="208" y="746" width="620" height="120">
        <div xmlns="http://www.w3.org/1999/xhtml" style="font-size:26px;line-height:1.5;color:#583d35;font-family:'Songti SC','STSong',serif;">
          ${prompt.slice(0, 56)}
        </div>
      </foreignObject>
    </svg>
  `.trim();

  return `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`;
}

export async function testImageModel(settings: ImageModelSettings) {
  if (!settings.apiKey || !settings.baseUrl || !settings.model) {
    throw new Error("图像模型缺少 base URL、API Key 或模型名。");
  }

  const response = await fetch(`${settings.baseUrl.replace(/\/$/, "")}/images/generations`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${settings.apiKey}`,
    },
    body: JSON.stringify({
      model: settings.model,
      prompt: "一张暖色旧明信片风格的测试图片，简单留白",
      size: settings.imageSize || "1024x1024",
      quality: settings.quality || "standard",
      n: 1,
    }),
  });

  if (!response.ok) {
    const detail = await response.text();
    throw new Error(`图像模型请求失败：${response.status} ${detail}`);
  }

  const json = (await response.json()) as { data?: Array<{ url?: string; b64_json?: string }> };
  const first = json.data?.[0];

  if (!first?.url && !first?.b64_json) {
    throw new Error("图像模型返回为空。");
  }

  return { status: "ok" };
}

export async function generatePostcardImage(settings: ImageModelSettings, prompt: string) {
  if (!settings.apiKey || !settings.baseUrl || !settings.model) {
    return {
      imageUrl: generateFallbackDataUrl(prompt),
      usedFallback: true,
      error: "图像模型配置不完整，已使用内置明信片插图。",
    };
  }

  try {
    const response = await fetch(`${settings.baseUrl.replace(/\/$/, "")}/images/generations`, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${settings.apiKey}`,
      },
      body: JSON.stringify({
        model: settings.model,
        prompt,
        size: settings.imageSize || "1024x1024",
        quality: settings.quality || "standard",
        style: settings.style || undefined,
        n: 1,
      }),
    });

    if (!response.ok) {
      const detail = await response.text();
      throw new Error(detail || "图像模型生成失败。");
    }

    const json = (await response.json()) as { data?: Array<{ url?: string; b64_json?: string }> };
    const first = json.data?.[0];

    if (first?.url) {
      return { imageUrl: first.url, usedFallback: false };
    }

    if (first?.b64_json) {
      return {
        imageUrl: `data:image/png;base64,${first.b64_json}`,
        usedFallback: false,
      };
    }

    throw new Error("图像模型返回无法识别。");
  } catch (error) {
    return {
      imageUrl: generateFallbackDataUrl(prompt),
      usedFallback: true,
      error: error instanceof Error ? error.message : "图像生成失败，已使用内置图。",
    };
  }
}
