"use client";

import { useEffect, useState } from "react";
import Image from "next/image";
import { postJson } from "@/lib/api";
import { DailyChoice, DailyState, GeneratedDailyPackage, PlayerProfile } from "@/types";
import { DEFAULT_DAILY_CHOICES } from "@/data/seed";
import { SectionTitle } from "@/components/SectionTitle";
import { StatusPill } from "@/components/StatusPill";

export function GameClient() {
  const [player, setPlayer] = useState<PlayerProfile | null>(null);
  const [selectedChoice, setSelectedChoice] = useState<string>(DEFAULT_DAILY_CHOICES[0].id);
  const [loading, setLoading] = useState(true);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");

  useEffect(() => {
    let active = true;

    async function loadPlayer() {
      setLoading(true);
      const result = await fetch("/api/game/init", { method: "GET" }).then((res) => res.json());
      if (!active) return;
      if (result.ok) {
        setPlayer(result.data);
      } else {
        setError(result.error || "还没有完成启程。");
      }
      setLoading(false);
    }

    loadPlayer();
    return () => {
      active = false;
    };
  }, []);

  async function nextDay() {
    setBusy(true);
    setError("");
    setNotice("");

    const result = await postJson<GeneratedDailyPackage>("/api/game/next-day", {
      actionId: selectedChoice,
    });

    if (!result.ok || !result.data) {
      setError(result.error || "今天的来信没有成功抵达。");
      setBusy(false);
      return;
    }

    const refresh = await fetch("/api/game/init", { method: "GET" }).then((res) => res.json());
    if (refresh.ok) {
      setPlayer(refresh.data);
    }

    setNotice("新的一天已经落在窗上，信箱里也有了新的动静。");
    setBusy(false);
  }

  if (loading) {
    return <div className="paper-panel rounded-[28px] p-8 text-sm text-dusk-600">正在推开窗，把故乡接进来……</div>;
  }

  if (!player) {
    return <div className="paper-panel rounded-[28px] p-8 text-sm text-rose-700">{error || "请先完成启程。"}</div>;
  }

  const latestDaily = player.latestDaily;
  const latestPostcard = player.collectedPostcards[0];

  return (
    <div className="space-y-6">
      <div className="grid gap-6 xl:grid-cols-[1.3fr_0.9fr]">
        <section className="paper-panel rounded-[30px] p-5 sm:p-6">
          <SectionTitle
            eyebrow="Window"
            title="今天的窗景"
            description="你在这边，年少的自己在那边。每天推开窗，都会看到一段仍旧留在故乡里的时间。"
          />
          <div className="window-frame grain relative min-h-[460px] p-7 text-amber-50">
            <div className="absolute inset-0 bg-gradient-to-t from-dusk-900/20 via-transparent to-white/10" />
            <div className="relative z-10 flex flex-wrap gap-2">
              <StatusPill>{`第 ${Math.max(player.currentDay, 1)} 天`}</StatusPill>
              <StatusPill>{latestDaily?.currentPlace || "东江湖晨雾"}</StatusPill>
              <StatusPill>{latestDaily?.weather || "薄雾"}</StatusPill>
              <StatusPill>{latestDaily?.timeOfDay || "清晨"}</StatusPill>
            </div>
            <div className="relative z-10 mt-6 max-w-xl">
              <h3 className="font-serifCn text-3xl text-amber-50">{latestDaily?.currentPlace || "东江湖晨雾"}</h3>
              <p className="mt-3 text-sm leading-7 text-amber-50/85">
                {latestDaily?.eventSummary || "窗里的那个人今天替你去了湖边，雾气轻轻抹开了旧时光。"}
              </p>
              <p className="mt-4 text-sm text-amber-100/85">{latestDaily?.culturalSnippet || "这座小城会用方言和灯光慢慢说话。"}</p>
            </div>
            <div className="absolute bottom-12 left-1/2 h-48 w-24 -translate-x-1/2 rounded-[999px] bg-dusk-900/60 blur-[3px]" />
            <div className="absolute bottom-8 left-12 right-12 h-36 rounded-[50%] bg-lake-100/15 blur-3xl" />
          </div>
        </section>

        <section className="paper-panel rounded-[30px] p-5 sm:p-6">
          <SectionTitle
            eyebrow="Mailbox"
            title="信箱"
            description="如果今天有新信，它会先在这里轻轻敲一下。"
          />
          <div className="grid gap-5">
            <div className="relative rounded-[28px] bg-dusk-700 p-5 text-amber-50 shadow-soft">
              <div className="mail-flag absolute right-6 top-5 h-8 w-8 rounded-md bg-rose-300" />
              <p className="text-xs uppercase tracking-[0.24em] text-amber-100/80">Latest</p>
              <h3 className="mt-3 font-serifCn text-2xl">{latestPostcard?.title || "还没有新信"}</h3>
              <p className="mt-3 text-sm leading-6 text-amber-50/85">
                {latestPostcard?.body || "先让窗里的那个人在故乡里走一走，信很快会到。"}
              </p>
            </div>

            {latestPostcard ? (
              <div className="postcard-float paper-panel relative overflow-hidden rounded-[28px] p-4">
                <div className="absolute inset-x-0 top-0 h-10 bg-gradient-to-b from-white/40 to-transparent" />
                <div className="relative h-60 overflow-hidden rounded-[22px]">
                  <Image src={latestPostcard.imageUrl} alt={latestPostcard.title} fill className="object-cover" unoptimized />
                </div>
                <div className="mt-4 flex items-center justify-between">
                  <div>
                    <p className="text-sm text-dusk-500">{latestPostcard.place}</p>
                    <p className="mt-1 font-serifCn text-xl text-dusk-800">{latestPostcard.title}</p>
                  </div>
                  <StatusPill tone="success">新信已到</StatusPill>
                </div>
              </div>
            ) : null}
          </div>
        </section>
      </div>

      <section className="paper-panel rounded-[30px] p-5 sm:p-6">
        <SectionTitle
          eyebrow="Daily Choice"
          title="你想让 ta 今天替你做什么"
          description="不需要复杂操作，只留一个小小的方向。它会轻轻影响下一天的场景和来信。"
        />

        <div className="grid gap-3 md:grid-cols-2 xl:grid-cols-4">
          {DEFAULT_DAILY_CHOICES.map((choice) => {
            const active = selectedChoice === choice.id;
            return (
              <button
                key={choice.id}
                type="button"
                onClick={() => setSelectedChoice(choice.id)}
                className={`rounded-[22px] border px-4 py-4 text-left transition ${
                  active
                    ? "border-dusk-700 bg-dusk-700 text-amber-50"
                    : "border-dusk-200 bg-white/65 text-dusk-700 hover:bg-white/90"
                }`}
              >
                <p className="font-serifCn text-lg">{choice.label}</p>
                <p className={`mt-2 text-sm leading-6 ${active ? "text-amber-50/85" : "text-dusk-600"}`}>{choice.prompt}</p>
              </button>
            );
          })}
        </div>

        <div className="mt-6 flex flex-col gap-3 sm:flex-row sm:items-center">
          <button
            type="button"
            onClick={nextDay}
            disabled={busy}
            className="rounded-full bg-dusk-700 px-6 py-3 text-sm text-amber-50 transition hover:bg-dusk-800 disabled:cursor-not-allowed disabled:opacity-60"
          >
            {busy ? "正在把下一天写出来…" : "模拟下一天"}
          </button>
          <p className="text-sm text-dusk-600">
            已收集 {player.collectedPostcards.length} 张明信片，已解锁 {player.unlockedPlaces.length} 个地点。
          </p>
        </div>

        {notice ? <p className="mt-4 text-sm text-emerald-700">{notice}</p> : null}
        {error ? <p className="mt-4 text-sm text-rose-700">{error}</p> : null}
      </section>
    </div>
  );
}
