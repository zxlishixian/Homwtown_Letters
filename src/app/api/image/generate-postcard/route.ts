import { NextResponse } from "next/server";
import { getSettings } from "@/services/settingsService";
import { generatePostcardImage } from "@/services/imageModel";

export async function POST(request: Request) {
  try {
    const body = (await request.json()) as { prompt: string };
    const settings = await getSettings();
    const data = await generatePostcardImage(settings.imageModel, body.prompt);
    return NextResponse.json({ ok: true, data });
  } catch (error) {
    return NextResponse.json(
      { ok: false, error: error instanceof Error ? error.message : "明信片图像生成失败。" },
      { status: 400 },
    );
  }
}
