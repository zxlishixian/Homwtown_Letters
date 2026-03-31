import { NextResponse } from "next/server";
import { getSettings } from "@/services/settingsService";
import { testTextModel } from "@/services/textModel";
import { TextModelSettings } from "@/types";

export async function POST(request: Request) {
  try {
    const saved = await getSettings();
    const body = (await request.json().catch(() => ({}))) as { settings?: Partial<TextModelSettings> };
    const result = await testTextModel({
      ...saved.textModel,
      ...(body.settings || {}),
    });
    return NextResponse.json({ ok: true, data: result });
  } catch (error) {
    return NextResponse.json(
      { ok: false, error: error instanceof Error ? error.message : "文本模型连接失败。" },
      { status: 400 },
    );
  }
}
