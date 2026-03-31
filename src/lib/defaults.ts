import { ModelSettings } from "@/types";

export function getDefaultSettings(): ModelSettings {
  return {
    textModel: {
      provider: process.env.DEFAULT_TEXT_MODEL_PROVIDER || "OpenAI Compatible",
      baseUrl: process.env.DEFAULT_TEXT_MODEL_BASE_URL || "https://api.openai.com/v1",
      apiKey: process.env.DEFAULT_TEXT_MODEL_API_KEY || "",
      model: process.env.DEFAULT_TEXT_MODEL_NAME || "gpt-4.1-mini",
      temperature: Number(process.env.DEFAULT_TEXT_MODEL_TEMPERATURE || 0.8),
      maxTokens: Number(process.env.DEFAULT_TEXT_MODEL_MAX_TOKENS || 900),
      extraHeaders: "",
    },
    imageModel: {
      provider: process.env.DEFAULT_IMAGE_MODEL_PROVIDER || "OpenAI Compatible",
      baseUrl: process.env.DEFAULT_IMAGE_MODEL_BASE_URL || "https://api.openai.com/v1",
      apiKey: process.env.DEFAULT_IMAGE_MODEL_API_KEY || "",
      model: process.env.DEFAULT_IMAGE_MODEL_NAME || "gpt-image-1",
      imageSize: process.env.DEFAULT_IMAGE_MODEL_IMAGE_SIZE || "1024x1024",
      quality: process.env.DEFAULT_IMAGE_MODEL_QUALITY || "standard",
      style: "",
    },
    updatedAt: new Date().toISOString(),
  };
}
