import { NextResponse } from "next/server";
import { getSettings, resetSettings, saveSettings } from "@/services/settingsService";
import { ModelSettings } from "@/types";

export async function GET() {
  const settings = await getSettings();
  return NextResponse.json({ ok: true, data: settings });
}

export async function POST(request: Request) {
  try {
    const body = (await request.json()) as Partial<ModelSettings> & { reset?: boolean };
    if (body.reset) {
      const defaults = await resetSettings();
      return NextResponse.json({ ok: true, data: defaults });
    }
    const saved = await saveSettings(body as ModelSettings);
    return NextResponse.json({ ok: true, data: saved });
  } catch (error) {
    return NextResponse.json(
      { ok: false, error: error instanceof Error ? error.message : "设置保存失败。" },
      { status: 400 },
    );
  }
}
