import { NextResponse } from "next/server";
import { getSettings } from "@/services/settingsService";
import { generateHometownProfile } from "@/services/textModel";
import { HometownInput, ResolvedHometownContext } from "@/types";

export async function POST(request: Request) {
  try {
    const body = (await request.json()) as {
      input: HometownInput;
      context: ResolvedHometownContext;
    };
    const settings = await getSettings();
    const data = await generateHometownProfile({
      settings: settings.textModel,
      input: body.input,
      context: body.context,
    });
    return NextResponse.json({ ok: true, data });
  } catch (error) {
    return NextResponse.json(
      { ok: false, error: error instanceof Error ? error.message : "故乡档案生成失败。" },
      { status: 400 },
    );
  }
}
