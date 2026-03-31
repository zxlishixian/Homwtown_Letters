import { NextResponse } from "next/server";
import { getSettings } from "@/services/settingsService";
import { generatePostcardText } from "@/services/textModel";

export async function POST(request: Request) {
  try {
    const body = (await request.json()) as Parameters<typeof generatePostcardText>[0];
    const settings = await getSettings();
    const data = await generatePostcardText({ ...body, settings: settings.textModel });
    return NextResponse.json({ ok: true, data });
  } catch (error) {
    return NextResponse.json(
      { ok: false, error: error instanceof Error ? error.message : "明信片文本生成失败。" },
      { status: 400 },
    );
  }
}
