import { NextResponse } from "next/server";
import { getSettings } from "@/services/settingsService";
import { generateDailyScene } from "@/services/textModel";

export async function POST(request: Request) {
  try {
    const body = (await request.json()) as Parameters<typeof generateDailyScene>[0];
    const settings = await getSettings();
    const data = await generateDailyScene({ ...body, settings: settings.textModel });
    return NextResponse.json({ ok: true, data });
  } catch (error) {
    return NextResponse.json(
      { ok: false, error: error instanceof Error ? error.message : "每日文本生成失败。" },
      { status: 400 },
    );
  }
}
