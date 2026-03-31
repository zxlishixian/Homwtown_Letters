"use client";

import { useEffect, useMemo, useState } from "react";
import Image from "next/image";
import { PlayerProfile, Postcard } from "@/types";
import { SectionTitle } from "@/components/SectionTitle";

export function PostcardsClient() {
  const [player, setPlayer] = useState<PlayerProfile | null>(null);
  const [filter, setFilter] = useState("");
  const [active, setActive] = useState<Postcard | null>(null);

  useEffect(() => {
    fetch("/api/game/init", { method: "GET" })
      .then((res) => res.json())
      .then((json) => {
        if (json.ok) setPlayer(json.data);
      });
  }, []);

  const postcards = useMemo(() => {
    const all = player?.collectedPostcards || [];
    if (!filter) return all;
    return all.filter((card) => [card.place, card.mood, card.timeOfDay, ...card.tags].some((item) => item.includes(filter)));
  }, [filter, player]);

  return (
    <div className="space-y-6">
      <section className="paper-panel rounded-[30px] p-6">
        <SectionTitle
          eyebrow="Collection"
          title="明信片收藏"
          description="每一封信都带着一个地点、一点天气和一段还留在故乡里的时间。"
        />
        <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
          <input
            value={filter}
            onChange={(event) => setFilter(event.target.value)}
            placeholder="按地点、心情、时段筛选"
            className="w-full rounded-full border border-dusk-200 bg-white/70 px-4 py-3 text-sm outline-none placeholder:text-dusk-400 sm:max-w-xs"
          />
          <p className="text-sm text-dusk-600">{postcards.length} 张可见明信片</p>
        </div>
      </section>

      <section className="grid gap-5 md:grid-cols-2 xl:grid-cols-3">
        {postcards.map((card) => (
          <button
            type="button"
            key={card.id}
            onClick={() => setActive(card)}
            className="paper-panel overflow-hidden rounded-[26px] p-4 text-left transition hover:-translate-y-1"
          >
            <div className="relative h-56 overflow-hidden rounded-[20px]">
              <Image src={card.imageUrl} alt={card.title} fill className="object-cover" unoptimized />
            </div>
            <div className="mt-4">
              <p className="text-sm text-dusk-500">{card.place} / {card.timeOfDay}</p>
              <h3 className="mt-1 font-serifCn text-2xl text-dusk-800">{card.title}</h3>
              <p className="mt-2 line-clamp-3 text-sm leading-6 text-dusk-600">{card.body}</p>
            </div>
          </button>
        ))}
        {!postcards.length ? (
          <div className="paper-panel rounded-[26px] p-8 text-sm leading-7 text-dusk-600">
            这里暂时还没有符合筛选条件的来信。去“窗与信箱”里模拟几天，小城就会慢慢把信寄来。
          </div>
        ) : null}
      </section>

      {active ? (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-dusk-900/45 p-4" onClick={() => setActive(null)}>
          <div
            className="paper-panel relative max-h-[90vh] w-full max-w-3xl overflow-auto rounded-[30px] p-5 sm:p-6"
            onClick={(event) => event.stopPropagation()}
          >
            <button
              type="button"
              onClick={() => setActive(null)}
              className="absolute right-5 top-5 rounded-full bg-dusk-100 px-3 py-1 text-sm text-dusk-700"
            >
              关闭
            </button>
            <div className="grid gap-5 lg:grid-cols-[1.05fr_0.95fr]">
              <div className="relative h-[420px] overflow-hidden rounded-[26px]">
                <Image src={active.imageUrl} alt={active.title} fill className="object-cover" unoptimized />
              </div>
              <div>
                <p className="text-sm text-dusk-500">{active.place} / {active.weather} / {active.timeOfDay}</p>
                <h3 className="mt-2 font-serifCn text-3xl text-dusk-800">{active.title}</h3>
                <p className="mt-4 whitespace-pre-wrap text-base leading-8 text-dusk-700">{active.body}</p>
                <div className="mt-5 flex flex-wrap gap-2">
                  {active.tags.map((tag) => (
                    <span key={tag} className="rounded-full bg-dusk-100 px-3 py-1 text-sm text-dusk-700">
                      {tag}
                    </span>
                  ))}
                </div>
                <p className="mt-5 text-sm leading-6 text-dusk-500">图像提示词：{active.imagePrompt}</p>
              </div>
            </div>
          </div>
        </div>
      ) : null}
    </div>
  );
}
