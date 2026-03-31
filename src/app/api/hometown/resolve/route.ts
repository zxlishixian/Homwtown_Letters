import { NextResponse } from "next/server";
import { resolveHometownContext } from "@/services/hometownResolver";
import { HometownInput } from "@/types";

export async function POST(request: Request) {
  try {
    const body = (await request.json()) as HometownInput;
    const data = await resolveHometownContext(body);
    return NextResponse.json({ ok: true, data });
  } catch (error) {
    return NextResponse.json(
      { ok: false, error: error instanceof Error ? error.message : "故乡解析失败。" },
      { status: 400 },
    );
  }
}
