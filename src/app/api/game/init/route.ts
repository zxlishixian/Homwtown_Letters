import { NextResponse } from "next/server";
import { getPlayerProfile, initializeGame } from "@/services/gameService";
import { HometownInput, HometownProfile } from "@/types";

export async function GET() {
  const player = await getPlayerProfile();
  return NextResponse.json({ ok: true, data: player });
}

export async function POST(request: Request) {
  try {
    const body = (await request.json()) as {
      hometownInput: HometownInput;
      hometownProfile: HometownProfile;
    };
    const data = await initializeGame(body);
    return NextResponse.json({ ok: true, data });
  } catch (error) {
    return NextResponse.json(
      { ok: false, error: error instanceof Error ? error.message : "初始化游戏失败。" },
      { status: 400 },
    );
  }
}
