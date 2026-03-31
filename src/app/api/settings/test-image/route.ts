import { NextResponse } from "next/server";
import { getSettings } from "@/services/settingsService";
import { testImageModel } from "@/services/imageModel";
import { ImageModelSettings } from "@/types";

export async function POST(request: Request) {
  try {
    const saved = await getSettings();
    const body = (await request.json().catch(() => ({}))) as { settings?: Partial<ImageModelSettings> };
    const result = await testImageModel({
      ...saved.imageModel,
      ...(body.settings || {}),
    });
    return NextResponse.json({ ok: true, data: result });
  } catch (error) {
    return NextResponse.json(
      { ok: false, error: error instanceof Error ? error.message : "图像模型连接失败。" },
      { status: 400 },
    );
  }
}
