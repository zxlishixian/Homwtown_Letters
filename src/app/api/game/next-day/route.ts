import { NextResponse } from "next/server";
import { simulateNextDay } from "@/services/gameService";

export async function POST(request: Request) {
  try {
    const body = (await request.json()) as { actionId?: string };
    const data = await simulateNextDay(body.actionId);
    return NextResponse.json({ ok: true, data });
  } catch (error) {
    return NextResponse.json(
      { ok: false, error: error instanceof Error ? error.message : "下一天生成失败。" },
      { status: 400 },
    );
  }
}
